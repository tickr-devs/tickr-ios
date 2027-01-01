"""The tests of a branch on a GitHub Mac or in Xcode Cloud (.github/scripts/branch_mac.py)."""

import importlib.util
import json
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / ".github/scripts"))  # it imports first_mac from its own folder
SPEC = importlib.util.spec_from_file_location("branch_mac", ROOT / ".github/scripts/branch_mac.py")
branch_mac = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(branch_mac)
first_mac = branch_mac.first_mac

BOTH = ["macos", "ios"]
PASSED = {"macos": "success", "ios": "success"}
QUEUED = ("queued", None, {})
RUNS = ("in_progress", None, {})
GITHUB_PASSED = ("completed", "success", PASSED)
NO_MACHINE = ("completed", "cancelled", {})


def cloud(macos, ios, number=2, text=None):
    names = {"Build - macOS": macos, "Test - iOS": ios}
    return [{"id": number, "name": f"Tickr | Default | {name}", "app": {"slug": "xcode-cloud"},
             "conclusion": end, "status": "completed" if end else "in_progress", "output": {"text": text}}
            for name, end in names.items()]


class World:
    """GitHub and Xcode Cloud on a clock that only the script's own waits move."""

    def __init__(self, github, answers=None, before=(), used=0, misses=0):
        self.now = 0
        self.github, self.answers, self.before = github, answers or {0: []}, list(before)
        self.used, self.misses = used, misses
        self.machines, self.branches, self.commands = [], [], []

    def at(self, script, since):
        return script[max(t for t in script if t <= since)]

    def gh(self, *command):
        self.commands.append(command)
        if "--paginate" in command:
            assert "repos/gh_repo/actions/artifacts?per_page=100" in command
            return "macos-screens\nxcode-cloud-2026-11-1-1\n" + "xcode-cloud-2026-12-1-1\n" * self.used
        if any(part.endswith("/dispatches") for part in command):
            self.machines.append(self.now)
            return json.dumps({"workflow_run_id": len(self.machines), "html_url": "address"})
        self.branches.append(self.now)
        return ""

    def read(self, path):
        seen = len(self.branches) > self.misses
        if "/jobs" in path:
            number = int(path.split("/")[2])
            status, conclusion, results = self.at(self.github, self.now - self.machines[number - 1])
            steps = [{"name": first_mac.STEPS[app], "conclusion": end} for app, end in results.items()]
            return {"jobs": [{"name": "answer", "status": "completed", "conclusion": "skipped", "steps": []},
                             {"name": "apps", "status": status, "conclusion": conclusion, "steps": steps}]}
        if "/statuses" in path:
            old = [{"id": 1, "context": "Tickr | Default"}] if self.before else []
            return old + ([{"id": 2, "context": "Tickr | Default"}] if seen else [])
        return {"check_runs": self.before + (self.at(self.answers, self.now - self.branches[-1]) if seen else [])}


@pytest.fixture
def play(monkeypatch, tmp_path):
    def begin(*script, **options):
        world = World(*script, **options)
        for name in ("GH_REPO", "REF", "QUEUE_HEAD", "CLOUD_BRANCH"):
            monkeypatch.setenv(name, name.lower())
        monkeypatch.setenv("ASKED_MONTH", "xcode-cloud-2026-12-")
        monkeypatch.setenv("APPS", "both")
        monkeypatch.setenv("ASKED_FILE", str(tmp_path / "asked"))
        monkeypatch.setenv("MACHINES_FILE", str(tmp_path / "machines"))
        monkeypatch.setattr(first_mac, "gh", world.gh)
        monkeypatch.setattr(first_mac, "read", world.read)
        monkeypatch.setattr(first_mac.time, "monotonic", lambda: world.now)
        monkeypatch.setattr(first_mac.time, "sleep", lambda seconds: setattr(world, "now", world.now + seconds))
        return world, branch_mac.first_answer(BOTH)

    return begin


def test_a_free_github_mac_needs_no_xcode_cloud(play, tmp_path):
    world, results = play({0: QUEUED, 300: RUNS, 1200: GITHUB_PASSED})
    assert (world.branches, results) == ([], PASSED)
    assert not (tmp_path / "asked").exists()
    assert (tmp_path / "machines").read_text() == "1\n"
    assert "inputs[commit]=queue_head" in world.commands[0]


def test_xcode_cloud_answers_when_no_mac_comes(play, tmp_path):
    world, results = play({0: QUEUED}, {0: [], 60: cloud(None, None), 240: cloud("success", "success")})
    assert (world.branches, world.now, results) == ([330], 570, PASSED)
    assert (tmp_path / "asked").exists()


def test_an_earlier_answer_about_the_same_commit_does_not_count(play):
    _, results = play({0: QUEUED}, {0: [], 240: cloud("success", "success")},
                      before=cloud("failure", "failure", number=1))
    assert results == PASSED


def test_an_earlier_mark_does_not_hide_a_missed_branch(play):
    world, results = play({0: QUEUED}, {0: cloud("success", "success")},
                          before=cloud("failure", "failure", number=1), misses=1)
    assert (world.branches, results) == ([330, 450], PASSED)


def test_a_failure_in_xcode_cloud_is_final_and_told(play, capsys):
    text = ("<dl><dd>RowTests.fits() | Row.swift:25<br>      <code>width &lt;= 26</code></dd>"
            "<dd>TileTests.fits() | Tile.swift:7<br><code>false</code></dd></dl>")
    _, results = play({0: QUEUED, 900: GITHUB_PASSED}, {0: cloud("success", "action_required", text=text)})
    assert results == {"macos": "success", "ios": "failure"}
    told = capsys.readouterr().out
    assert ("Tickr | Default | Test - iOS:\nRowTests.fits() | Row.swift:25\nwidth <= 26\n"
            "TileTests.fits() | Tile.swift:7\nfalse\n") in told
    assert "Build - macOS:" not in told


def test_without_hours_left_only_github_is_asked(play):
    world, results = play({0: QUEUED, 900: NO_MACHINE}, used=branch_mac.MOST_A_MONTH)
    assert (world.branches, len(world.machines), results) == ([], branch_mac.MOST_MACHINES, {})


def test_the_last_build_of_the_month_is_still_asked_for(play):
    world, results = play({0: QUEUED}, {0: cloud("success", "success")}, used=branch_mac.MOST_A_MONTH - 1)
    assert (world.branches, results) == ([330], PASSED)


def test_a_silent_xcode_cloud_leads_back_to_github(play):
    world, results = play({0: QUEUED, 900: NO_MACHINE}, {0: []})
    assert (len(world.machines), results) == (branch_mac.MOST_MACHINES, {})


def test_no_second_github_mac_while_xcode_cloud_builds(play):
    world, results = play({0: QUEUED, 900: NO_MACHINE},
                          {0: cloud(None, None), 1000: cloud("success", "success")})
    assert (len(world.machines), results) == (1, PASSED)


@pytest.mark.parametrize(("results", "passes"), [
    (PASSED, True), ({"macos": "failure", "ios": "success"}, False), ({}, False),
])
def test_only_a_full_pass_ends_well(monkeypatch, results, passes):
    monkeypatch.setenv("APPS", "both")
    monkeypatch.setattr(branch_mac, "first_answer", lambda apps: results)
    if passes:
        branch_mac.main()
    else:
        with pytest.raises(SystemExit) as end:
            branch_mac.main()
        assert end.value.code not in (0, None)


def test_the_workflow_has_the_names_the_scripts_read():
    workflow = (ROOT / ".github/workflows" / branch_mac.WORKFLOW).read_text()
    assert "\n  apps:\n" in workflow
    for step in first_mac.STEPS.values():
        assert f"- name: {step}\n" in workflow


def test_an_unread_answer_is_read_again(play, monkeypatch):
    unread = [2]
    real = World.read

    def read(world, path):
        if "/jobs" in path and unread[0]:
            unread[0] -= 1
            raise subprocess.CalledProcessError(1, "gh", stderr="no answer")
        return real(world, path)

    monkeypatch.setattr(World, "read", read)
    _, results = play({0: GITHUB_PASSED})
    assert results == PASSED
