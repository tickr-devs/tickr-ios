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


def field(text: str, name: str) -> str:
    found = re.search(rf"\b{name} = \"?([^\";/]+?)\"?(?: /\*.*?\*/)?;", text)
    return found[1] if found else ""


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
        parts, group = [field(files[file], "path")], parent.get(file)
        while group:
            parts.insert(0, field(groups[group], "path"))
            group = parent.get(group)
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
