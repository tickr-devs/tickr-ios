"""The first answer of a GitHub Mac or Xcode Cloud (.github/scripts/first_mac.py)."""

import importlib.util
import re
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("first_mac", ROOT / ".github/scripts/first_mac.py")
first_mac = importlib.util.module_from_spec(SPEC)
sys.path.insert(0, str(ROOT / ".github/scripts"))  # it imports queue_group from its own folder
SPEC.loader.exec_module(first_mac)

BOTH = ["macos", "ios"]
PASSED = {"macos": "success", "ios": "success"}


def github(status, conclusion=None, macos=None, ios=None):
    results = {"macos": macos, "ios": ios}
    steps = [{"name": first_mac.STEPS[app], "conclusion": end} for app, end in results.items() if end]
    return [{"name": "apps", "status": status, "conclusion": conclusion, "steps": steps}]


def cloud(macos, ios, slug="xcode-cloud", number=1):
    names = {"Tickr | Default | Build - macOS": macos, "Tickr | Default | Test - iOS": ios}
    return [{"id": number, "name": name, "app": {"slug": slug}, "conclusion": end,
             "status": "completed" if end else "in_progress", "output": {"text": None}}
            for name, end in names.items()]


def script_ended(checks, name, code):
    """The checks, with the words of Xcode Cloud about a script of ci_scripts that failed."""
    for check in checks:
        if check["name"].endswith(name):
            text = f"<code>Running ci_post_clone.sh script failed (exited with code {code})</code>"
            check["output"]["text"] = text
    return checks


@pytest.mark.parametrize(
    ("jobs", "answer"),
    [
        ([], ("waiting", {})),
        (github("queued"), ("waiting", {})),
        (github("in_progress"), ("running", {})),
        (github("completed", "success", "success", "success"), ("ended", PASSED)),
        (github("completed", "failure", "success", "failure"),
         ("ended", {"macos": "success", "ios": "failure"})),
        # A build that failed before its first app, or was cut off by its own limit, passes nothing.
        (github("completed", "failure"), ("ended", {"macos": "failure", "ios": "failure"})),
        (github("completed", "timed_out", "success", "cancelled"),
         ("ended", {"macos": "success", "ios": "failure"})),
        (github("completed", "cancelled"), ("nothing", {})),
    ],
)
def test_answer_of_github(jobs, answer):
    assert first_mac.github_answer(jobs, BOTH) == answer


@pytest.mark.parametrize(
    ("checks", "answer"),
    [
        ([], ("waiting", {})),
        (cloud("success", "success", slug="github-actions"), ("waiting", {})),
        (cloud("success", "success")[:1], ("waiting", {})),
        (cloud("success", None), ("running", {})),
        (cloud("success", "success"), ("ended", PASSED)),
        (cloud("success", "action_required"), ("ended", {"macos": "success", "ios": "failure"})),
        (cloud("cancelled", "success"), ("nothing", {})),
        # Xcode Cloud is not set up as the scripts need: no answer, unless the other app failed.
        (script_ended(cloud("success", "action_required"), "iOS", 40), ("nothing", {})),
        (script_ended(cloud("failure", "action_required"), "iOS", 40),
         ("ended", {"macos": "failure"})),
        (script_ended(cloud("action_required", "success"), "macOS", 1),
         ("ended", {"macos": "failure", "ios": "success"})),
        # A second build of the same commit replaces the first.
        (cloud("success", "success", number=2) + cloud("failure", "failure"), ("ended", PASSED)),
    ],
)
def test_answer_of_xcode_cloud(checks, answer):
    assert first_mac.cloud_answer(checks, BOTH) == answer


def test_only_the_apps_that_the_entry_touches_count():
    assert first_mac.cloud_answer(cloud("failure", "success"), ["ios"]) == (
        "ended", {"ios": "success"})


class Machines:
    """GitHub and Xcode Cloud on a clock that only the script's own waits move."""

    def __init__(self, github_at, cloud_at=()):
        self.now = 0
        self.github_at, self.cloud_at = dict(github_at), dict(cloud_at)
        self.asked = None
        self.refuses = False
        self.unread = 0
        # The build of the one entry behind, by time; None: this entry has left the queue.
        self.behind = {0: "building"}
        self.queue_error = None

    def later(self):
        if self.queue_error:
            raise self.queue_error
        build = self.at(self.behind, self.now)
        return build and [first_mac.queue_group.Entry("behind", build)]

    def at(self, script, since):
        return script[max(t for t in script if t <= since)] if script else []

    def gh(self, *command):
        self.asked = self.now
        if self.refuses:
            raise subprocess.CalledProcessError(1, "gh", stderr="refused")
        return ""

    def read(self, path):
        if self.unread:
            self.unread -= 1
            raise subprocess.CalledProcessError(1, "gh", stderr="no answer")
        if "/jobs" in path:
            return {"jobs": self.at(self.github_at, self.now)}
        return {"check_runs": self.at(self.cloud_at, self.now - self.asked)}


@pytest.fixture
def play(monkeypatch):
    def begin(*script, **options):
        machines = Machines(*script)
        for name, value in options.items():
            setattr(machines, name, value)
        for name in ("GH_REPO", "RUN_ID", "QUEUE_HEAD", "CLOUD_BRANCH"):
            monkeypatch.setenv(name, name.lower())
        monkeypatch.setattr(first_mac, "gh", machines.gh)
        monkeypatch.setattr(first_mac, "read", machines.read)
        monkeypatch.setattr(first_mac.queue_group.Queue, "later", lambda queue: machines.later())
        monkeypatch.setattr(first_mac.time, "monotonic", lambda: machines.now)

        def wait(seconds):
            machines.now += seconds

        monkeypatch.setattr(first_mac.time, "sleep", wait)
        return machines, first_mac.first_answer(BOTH)

    return begin


GITHUB_PASSED = github("completed", "success", "success", "success")


def test_a_free_github_mac_needs_no_xcode_cloud(play):
    machines, results = play({0: github("queued"), 90: github("in_progress"), 1000: GITHUB_PASSED})
    assert (machines.asked, results) == (None, PASSED)


def test_xcode_cloud_answers_when_no_mac_comes(play):
    machines, results = play({0: github("queued")},
                             {0: [], 60: cloud(None, None), 240: cloud("success", "success")})
    assert (machines.asked, machines.now, results) == (120, 360, PASSED)


def test_a_later_entry_that_passed_first_answers(play):
    machines, results = play({0: github("in_progress"), 1000: GITHUB_PASSED},
                             behind={0: "building", 300: "passed"})
    assert (machines.now, results) == (330, PASSED)


@pytest.mark.parametrize("error", [
    subprocess.CalledProcessError(1, "gh", stderr="no answer"),
    RuntimeError("git cannot compare"), KeyError("app="), ValueError("no JSON"),
])
def test_an_unread_queue_changes_nothing(play, error):
    machines, results = play({0: github("in_progress"), 300: GITHUB_PASSED}, queue_error=error)
    assert (machines.now, results) == (300, PASSED)


@pytest.mark.parametrize("behind", [None, "failed", "nothing"])
def test_without_a_pass_behind_it_the_entry_takes_its_own_answer(play, behind):
    machines, results = play({0: github("in_progress"), 300: GITHUB_PASSED}, behind={0: behind})
    assert (machines.now, results) == (300, PASSED)


def test_a_failure_in_xcode_cloud_is_final(play):
    _, results = play({0: github("queued"), 900: GITHUB_PASSED}, {0: cloud("failure", "success")})
    assert results == {"macos": "failure", "ios": "success"}


def test_a_mac_that_comes_late_may_still_answer_first(play):
    _, results = play({0: github("queued"), 150: github("in_progress"), 300: GITHUB_PASSED},
                      {0: cloud(None, None)})
    assert results == PASSED


def test_silent_xcode_cloud_leaves_the_answer_to_github(play):
    machines, results = play({0: github("queued"), 1200: GITHUB_PASSED}, {0: []})
    assert (machines.now, results) == (1200, PASSED)


@pytest.mark.parametrize("refuses", [False, True])
def test_no_machine_at_all_is_no_answer(play, refuses):
    _, results = play({0: github("queued"), 900: github("completed", "cancelled")}, {0: []},
                      refuses=refuses)
    assert results == {}


def test_an_unread_answer_is_read_again(play):
    _, results = play({0: GITHUB_PASSED}, unread=2)
    assert results == PASSED


def test_the_workflow_has_the_names_the_scripts_read():
    workflow = (ROOT / ".github/workflows/apps-queue.yml").read_text()
    steps = re.findall(r"- name: (.+)", workflow)
    assert set(first_mac.STEPS.values()) <= set(steps)
    assert "Both apps passed" in steps


def test_the_scripts_of_xcode_cloud_name_their_setup_failures():
    """Every exit code written in ci_scripts is one of the setup or the one of our own warnings."""
    scripts = "".join(path.read_text() for path in (ROOT / "ci_scripts").glob("*.sh"))
    codes = set(re.findall(r"exit\(?\s*([1-9]\d*)", scripts))
    assert codes
    for code in codes - {"23"}:
        assert first_mac.SETUP_FAILURE.search(f"script failed (exited with code {code})"), code


def test_a_wrong_setup_of_xcode_cloud_leaves_the_answer_to_github(play):
    checks = script_ended(cloud("action_required", "action_required"), "", 40)
    machines, results = play({0: github("queued"), 1200: GITHUB_PASSED}, {0: checks})
    assert (machines.now, results) == (1200, PASSED)
