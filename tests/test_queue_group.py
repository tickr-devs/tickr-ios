"""The shared macOS build of the merge queue (.github/scripts/queue_group.py)."""

import importlib.util
import itertools
import os
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "queue_group", ROOT / ".github/scripts/queue_group.py"
)
queue_group = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(queue_group)
Entry = queue_group.Entry

RUNNING = {"name": "mac", "status": "in_progress", "conclusion": None, "steps": []}
# No machine answered: the job ends well, its last step did not run.
UNANSWERED = {"name": "mac", "status": "completed", "conclusion": "success",
              "steps": [{"name": "Both apps passed", "conclusion": "skipped"}]}


def ended(conclusion):
    return {"name": "mac", "status": "completed", "conclusion": conclusion,
            "steps": [{"name": "Both apps passed", "conclusion": conclusion}]}


@pytest.mark.parametrize(
    ("behind", "mode"),
    [
        ([], "build"),
        (["building"], "wait"),
        (["undecided", "undecided"], "wait"),
        (["undecided", "passed"], "covered"),
        # The shared build failed: everyone builds, also while others already do.
        (["building", "failed"], "build"),
        # A later pass holds this change too, whatever failed before it.
        (["failed", "passed"], "covered"),
        # No machine for the last entry: the next one builds.
        (["nothing"], "build"),
        (["undecided", "nothing"], "wait"),
    ],
)
def test_part_of_an_entry(behind, mode):
    assert queue_group.choose([Entry(str(n), build) for n, build in enumerate(behind)]) == mode


@pytest.mark.parametrize(
    ("ahead", "fault"),
    [(None, True), ("passed", True), ("failed", False), ("building", False),
     ("undecided", False), ("nothing", False)],
)
def test_only_the_first_failure_is_reported(ahead, fault):
    assert queue_group.at_fault(ahead and Entry("a", ahead)) is fault


@pytest.mark.parametrize(
    ("run_status", "job", "state"),
    [
        (None, None, "undecided"),
        ("in_progress", None, "undecided"),
        ("in_progress", RUNNING, "building"),
        ("in_progress", ended("success"), "passed"),
        ("in_progress", ended("failure"), "failed"),
        ("in_progress", UNANSWERED, "nothing"),
        ("completed", ended("cancelled"), "nothing"),
        ("completed", ended("skipped"), "nothing"),
        ("completed", None, "nothing"),
    ],
)
def test_state_of_a_build(run_status, job, state):
    run = run_status and {"status": run_status}
    assert queue_group.build_state(run, [job] if job else []) == state


class FakeQueue:
    """A repository with a merge queue, and the answers of GitHub's API about its runs."""

    def __init__(self, folder: Path):
        self.origin, self.clone = folder / "origin", folder / "clone"
        self.jobs: dict[str, dict | None] = {}
        self.git(folder, "init", "-q", "-b", "main", str(self.origin))
        script = self.origin / ".github/scripts/app_changes.sh"
        script.parent.mkdir(parents=True)
        script.write_text((ROOT / ".github/scripts/app_changes.sh").read_text())
        script.chmod(0o755)
        self.main = self.commit("README.md")
        self.git(folder, "clone", "-q", str(self.origin), str(self.clone))

    def git(self, where, *command):
        names = ("GIT_AUTHOR_NAME", "GIT_COMMITTER_NAME", "GIT_AUTHOR_EMAIL", "GIT_COMMITTER_EMAIL")
        env = {**os.environ, **dict.fromkeys(names, "test@example.com")}
        done = subprocess.run(
            ["git", *command], cwd=where, env=env, check=True, capture_output=True, text=True
        )
        return done.stdout.strip()

    def commit(self, path):
        file = self.origin / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(file.read_text() + "x" if file.exists() else "x")
        self.git(self.origin, "add", "-A")
        self.git(self.origin, "commit", "-q", "-m", path)
        return self.git(self.origin, "rev-parse", "HEAD")

    def enter(self, number, *paths, job=None):
        """An entry behind the ones already there, with one commit for each path."""
        self.git(self.origin, "checkout", "-q", "-B", "work", self.last())
        sha = [self.commit(path) for path in paths][-1]
        self.git(self.origin, "branch", f"gh-readonly-queue/main/pr-{number}-{self.main}", sha)
        self.git(self.origin, "checkout", "-q", "main")
        self.jobs[sha] = job
        return sha

    def last(self):
        return next(reversed(self.jobs), self.main)

    def leave(self, number):
        self.git(self.origin, "branch", "-D", f"gh-readonly-queue/main/pr-{number}-{self.main}")

    def api(self, path):
        if "head_sha=" in path:
            sha = path.split("head_sha=")[1]
            run = {"id": sha, "status": "in_progress", "created_at": "2026-01-01T00:00:00Z"}
            return {"workflow_runs": [run]}
        job = self.jobs[path.split("/")[2]]
        return {"jobs": [job] if job else []}


@pytest.fixture
def queue(tmp_path, monkeypatch):
    fake = FakeQueue(tmp_path)
    monkeypatch.chdir(fake.clone)
    monkeypatch.setattr(queue_group, "api", fake.api)
    return fake


def answers(capsys):
    return dict(line.split("=", 1) for line in capsys.readouterr().out.split())


def play(monkeypatch, *steps):
    """Runs one step at each wait of the script; the first wait is the one for the siblings."""
    left = iter(steps)
    monkeypatch.setattr(queue_group.time, "sleep", lambda _: next(left)())


def nothing_happens():
    pass


def test_the_last_entry_builds_what_all_of_them_touch(queue, monkeypatch, capsys):
    queue.enter(1, "apps/ios/a.swift")
    last = queue.enter(2, "apps/macos/Launch/b.swift")
    play(monkeypatch, nothing_happens)
    queue_group.plan(last)
    assert answers(capsys) == {"mode": "build", "macos": "true", "ios": "true"}


def test_an_entry_ahead_takes_the_result_of_the_last(queue, monkeypatch, capsys):
    first = queue.enter(1, "apps/ios/a.swift")
    last = queue.enter(2, "apps/ios/b.swift", job=RUNNING)
    play(monkeypatch, nothing_happens, lambda: queue.jobs.update({last: ended("success")}))
    queue_group.plan(first)
    assert answers(capsys)["mode"] == "covered"


def test_an_entry_builds_itself_after_the_shared_build_failed(queue, monkeypatch, capsys):
    first = queue.enter(1, "apps/ios/a.swift")
    last = queue.enter(2, "apps/macos/Launch/b.swift", job=RUNNING)
    play(monkeypatch, nothing_happens, lambda: queue.jobs.update({last: ended("failure")}))
    queue_group.plan(first)
    assert answers(capsys) == {"mode": "build", "macos": "false", "ios": "true"}


def test_an_entry_does_not_wait_for_one_that_builds_nothing(queue, monkeypatch, capsys):
    first = queue.enter(1, "apps/ios/a.swift")
    queue.enter(2, "docs/b.md")
    play(monkeypatch, nothing_happens)
    queue_group.plan(first)
    assert answers(capsys)["mode"] == "build"


def test_an_entry_of_several_commits_is_judged_by_all_of_them(queue, monkeypatch, capsys):
    first = queue.enter(1, "apps/ios/a.swift", "docs/a.md")
    last = queue.enter(2, "apps/ios/b.swift", "docs/b.md", job=RUNNING)
    play(monkeypatch, nothing_happens, lambda: queue.jobs.update({last: ended("success")}))
    queue_group.plan(first)
    assert answers(capsys)["mode"] == "covered"


def test_the_last_entry_of_several_commits_builds(queue, monkeypatch, capsys):
    only = queue.enter(1, "apps/ios/a.swift", "docs/a.md")
    play(monkeypatch, nothing_happens)
    queue_group.plan(only)
    assert answers(capsys) == {"mode": "build", "macos": "false", "ios": "true"}


def test_a_failure_waits_for_an_entry_of_several_commits_ahead(queue, monkeypatch):
    first = queue.enter(1, "apps/ios/a.swift", "docs/a.md", job=RUNNING)
    last = queue.enter(2, "apps/ios/b.swift", job=ended("failure"))
    waits = []

    def ahead_passes():
        waits.append(1)
        queue.jobs[first] = ended("success")

    play(monkeypatch, ahead_passes)
    queue_group.settle(last)
    assert waits == [1]


def test_an_entry_that_left_the_queue_asks_for_no_machine(queue, monkeypatch, capsys):
    first = queue.enter(1, "apps/ios/a.swift")
    queue.enter(2, "apps/ios/b.swift", job=RUNNING)
    play(monkeypatch, nothing_happens, lambda: queue.leave(1))
    queue_group.plan(first)
    assert answers(capsys) == {"mode": "gone"}


def test_a_failure_waits_for_the_entry_ahead(queue, monkeypatch):
    first = queue.enter(1, "apps/ios/a.swift", job=RUNNING)
    last = queue.enter(2, "apps/ios/b.swift", job=ended("failure"))
    waits = []

    def ahead_passes():
        waits.append(1)
        queue.jobs[first] = ended("success")

    play(monkeypatch, ahead_passes)
    queue_group.settle(last)
    assert waits == [1]


def unread(times, answer):
    """GitHub's API that fails so many times before it answers."""
    left = [None] * times

    def api(path):
        if left:
            left.pop()
            raise subprocess.CalledProcessError(1, "gh", stderr="rate limit")
        return answer(path)

    return api


def test_a_failure_waits_through_an_unread_answer(queue, monkeypatch):
    first = queue.enter(1, "apps/ios/a.swift", job=RUNNING)
    last = queue.enter(2, "apps/ios/b.swift", job=ended("failure"))
    monkeypatch.setattr(queue_group, "api", unread(1, queue.api))
    waits = []

    def ahead_passes():
        waits.append(1)
        queue.jobs[first] = ended("success")

    play(monkeypatch, lambda: waits.append(0), ahead_passes)
    queue_group.settle(last)
    assert waits == [0, 1]


def test_an_entry_takes_the_result_after_an_unread_answer(queue, monkeypatch, capsys):
    first = queue.enter(1, "apps/ios/a.swift")
    queue.enter(2, "apps/ios/b.swift", job=ended("success"))
    monkeypatch.setattr(queue_group, "api", unread(1, queue.api))
    play(monkeypatch, nothing_happens, nothing_happens)
    queue_group.plan(first)
    assert answers(capsys)["mode"] == "covered"


def test_a_queue_that_cannot_be_read_ends_the_plan(queue, monkeypatch):
    first = queue.enter(1, "apps/ios/a.swift")
    queue.enter(2, "apps/ios/b.swift", job=RUNNING)
    monkeypatch.setattr(queue_group, "api", unread(queue_group.MOST_UNREAD, queue.api))
    play(monkeypatch, *[nothing_happens] * queue_group.MOST_UNREAD)
    with pytest.raises(subprocess.CalledProcessError):
        queue_group.plan(first)


def test_the_first_entry_reports_its_failure_at_once(queue, monkeypatch):
    first = queue.enter(1, "apps/ios/a.swift", job=ended("failure"))
    queue.enter(2, "apps/ios/b.swift", job=ended("failure"))
    play(monkeypatch)
    queue_group.settle(first)


def turns(*builds, in_cloud=()):
    """For each entry, front first, whether it may ask Xcode Cloud; entries are named by their place."""
    line = [Entry(str(place), build) for place, build in enumerate(builds)]
    return [queue_group.may_ask(line[place + 1:], line[:place], set(in_cloud)) for place in range(len(line))]


@pytest.mark.parametrize(
    ("builds", "in_cloud", "expected"),
    [
        # Only the last entry; one that has just come may be the last too.
        (["building", "building"], [], [False, True]),
        (["building", "undecided"], [], [False, True]),
        # Xcode Cloud builds the one ahead, or that build has failed and sends this one back.
        (["building", "building"], ["0"], [False, False]),
        (["failed", "building"], [], [True, False]),
        (["passed", "building"], [], [False, True]),
        # The shared build failed: one by one from the front.
        (["building", "building", "failed"], [], [True, False, True]),
        (["passed", "building", "failed"], [], [True, True, True]),
    ],
)
def test_turn_in_xcode_cloud(builds, in_cloud, expected):
    building = [place for place, build in enumerate(builds) if build == "building"]
    answers = turns(*builds, in_cloud=in_cloud)
    assert [answers[place] for place in building] == [expected[place] for place in building]


def test_no_entries_hold_each_other():
    """Of the entries that wait for a build one may always ask, unless something else is under way: a
    failed entry about to leave, or one behind that still has to choose."""
    states = ["building", "undecided", "failed", "nothing"]
    for builds in itertools.product(states, repeat=4):
        held = [place for place, build in enumerate(builds) if build == "building"]
        if held and not any(turns(*builds)[place] for place in held):
            assert "undecided" in builds or "failed" in builds[:held[0]], builds


def test_the_turn_is_read_from_the_queue(queue):
    first = queue.enter(1, "apps/ios/a.swift", job=RUNNING)
    last = queue_group.Queue(queue.enter(2, "apps/ios/b.swift", job=RUNNING))
    assert last.turn(last.later(), set())
    assert not last.turn(last.later(), {first})
