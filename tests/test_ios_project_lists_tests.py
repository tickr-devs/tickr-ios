"""The iOS project names every test file by itself, unlike the app's folders, which Xcode follows:
a test file it leaves out never compiles or runs, and the merge queue finds that only on a Mac."""

from __future__ import annotations

import re
from pathlib import Path

IOS = Path(__file__).resolve().parents[1] / "apps" / "ios"


def test_the_project_compiles_exactly_the_test_files_on_disk():
    on_disk = sorted(path.name for path in (IOS / "Tests").rglob("*.swift"))
    project = (IOS / "Tickr.xcodeproj" / "project.pbxproj").read_text(encoding="utf-8")
    compiled = sorted(re.findall(r"/\* (\S+\.swift) in Sources \*/ = \{isa = PBXBuildFile;", project))
    assert on_disk
    assert compiled == on_disk, "run xcodegen in apps/ios and commit Tickr.xcodeproj"
