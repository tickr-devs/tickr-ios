"""The iOS project names every test file by itself, unlike the app's folders, which Xcode follows:
a test file it leaves out never compiles or runs, and the merge queue finds that only on a Mac."""

from __future__ import annotations

import re
import shutil
from pathlib import Path, PurePosixPath

import pytest

IOS = Path(__file__).resolve().parents[1] / "apps" / "ios"
PROJECT = Path("Tickr.xcodeproj") / "project.pbxproj"
# Each test target compiles the folder of its own name under Tests (project.yml).
TARGETS = ("TickrTests", "TickrUITests")
REGENERATE = "run xcodegen in apps/ios and commit Tickr.xcodeproj"


def objects(project: str, kind: str) -> dict[str, str]:
    """The project's objects of one kind: their text by id."""
    pattern = rf"^\t\t(\w{{24}})(?: /\*[^\n]*?\*/)? = \{{\s*isa = {kind};(.*?)\}};$"
    return dict(re.findall(pattern, project, re.M | re.S))


def field(text: str, name: str, *, missing: str | None = None) -> str:
    """A field's value, its quotes and comment left out. A field the project does not name reads as
    `missing`; with none given that is refused."""
    found = re.search(rf"\b{name} = (?:\"([^\"\n]*)\"|([^\s\";]+))(?: /\*[^\n]*?\*/)?;", text)
    if found:
        return found[1] if found[1] is not None else found[2]
    if missing is None or re.search(rf"\b{name} = ", text):
        raise ValueError(f"cannot read {name} in project.pbxproj: {' '.join(text.split())}")
    return missing


def ids(text: str, name: str) -> list[str]:
    found = re.search(rf"\b{name} = \((.*?)\);", text, re.S)
    return re.findall(r"\b\w{24}\b", found[1]) if found else []


def compiled(ios: Path) -> dict[str, set[str]]:
    """The Swift files each test target compiles, by path from the iOS folder."""
    project = (ios / PROJECT).read_text(encoding="utf-8")
    groups, files = objects(project, "PBXGroup"), objects(project, "PBXFileReference")
    builds, phases = objects(project, "PBXBuildFile"), objects(project, "PBXSourcesBuildPhase")
    parent = {child: group for group, text in groups.items() for child in ids(text, "children")}

    def path(file: str) -> str:
        parts, item, text = [field(files[file], "path")], file, files[file]
        while field(text, "sourceTree") == "<group>" and item in parent:
            item, text = parent[item], groups[parent[item]]
            parts.insert(0, field(text, "path", missing=""))
        # Only the project's own group, which has no path, stands in no other.
        if field(text, "sourceTree") != "<group>" or item == file:
            raise ValueError(f"no known folder for {parts[-1]} in project.pbxproj")
        return str(PurePosixPath(*parts))

    return {
        field(target, "name"): {
            path(field(builds[build], "fileRef"))
            for phase in ids(target, "buildPhases") if phase in phases
            for build in ids(phases[phase], "files")
        }
        for target in objects(project, "PBXNativeTarget").values() if field(target, "name") in TARGETS
    }


def on_disk(ios: Path, folder: str = "") -> set[str]:
    return {path.relative_to(ios).as_posix() for path in (ios / "Tests" / folder).rglob("*.swift")}


def problems(ios: Path) -> list[str]:
    """What keeps a test file from its target, each with its fix."""
    wanted = {target: on_disk(ios, target) for target in TARGETS}
    found = [f"{path}: no test target compiles its folder (project.yml)"
             for path in sorted(on_disk(ios) - set().union(*wanted.values()))]
    listed = compiled(ios)
    for target in TARGETS:
        found += [f"{path}: {target} and the disk differ, {REGENERATE}"
                  for path in sorted(wanted[target] ^ listed.get(target, set()))]
    return found


def test_each_target_compiles_exactly_its_test_files():
    assert all(on_disk(IOS, target) for target in TARGETS)
    assert problems(IOS) == []


@pytest.fixture
def copy(tmp_path: Path) -> Path:
    (tmp_path / PROJECT).parent.mkdir()
    shutil.copy(IOS / PROJECT, tmp_path / PROJECT)
    shutil.copytree(IOS / "Tests", tmp_path / "Tests")
    return tmp_path


def test_finds_a_new_a_moved_and_a_deleted_file(copy: Path):
    tests = copy / "Tests"
    (tests / "TickrTests" / "NewTests.swift").touch()
    (tests / "TickrTests" / "KeychainTests.swift").rename(tests / "TickrUITests" / "KeychainTests.swift")
    (tests / "TickrTests" / "DemoDayTests.swift").unlink()
    assert [found.split(":")[0] for found in problems(copy)] == [
        "Tests/TickrTests/DemoDayTests.swift", "Tests/TickrTests/KeychainTests.swift",
        "Tests/TickrTests/NewTests.swift", "Tests/TickrUITests/KeychainTests.swift",
    ]


def test_names_the_fix_for_a_file_outside_the_targets_folders(copy: Path):
    (copy / "Tests" / "Helpers.swift").touch()
    assert problems(copy) == ["Tests/Helpers.swift: no test target compiles its folder (project.yml)"]


@pytest.mark.parametrize(("old", "new", "said"), [
    ('path = KeychainTests.swift; sourceTree = "<group>"', 'path = KeychainTests.swift; sourceTree = SOURCE_ROOT',
      "no known folder for KeychainTests.swift"),
    ("\t\t\t\tA8C246950A083E7740FFC9B3 /* KeychainTests.swift */,\n", "", "no known folder for KeychainTests.swift"),
    ("path = KeychainTests.swift; ", "", "cannot read path"),
])
def test_refuses_a_file_whose_place_it_cannot_tell(copy: Path, old: str, new: str, said: str):
    project = (copy / PROJECT).read_text(encoding="utf-8")
    assert project.count(old) == 1
    (copy / PROJECT).write_text(project.replace(old, new), encoding="utf-8")
    with pytest.raises(ValueError, match=said):
        problems(copy)


def test_reads_a_path_with_folders(copy: Path):
    project = (copy / PROJECT).read_text(encoding="utf-8")
    old = "path = KeychainTests.swift;"
    assert project.count(old) == 1
    (copy / PROJECT).write_text(project.replace(old, "path = Sub/KeychainTests.swift;"), encoding="utf-8")
    assert "Tests/TickrTests/Sub/KeychainTests.swift" in compiled(copy)["TickrTests"]
