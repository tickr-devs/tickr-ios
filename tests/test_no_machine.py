"""Runs that GitHub gave no macOS machine (.github/scripts/no_machine.py)."""

import importlib.util
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("no_machine", ROOT / ".github/scripts/no_machine.py")
no_machine = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(no_machine)

NOTE = "The job was not acquired by Runner of type hosted even after multiple attempts"


def job(conclusion, name="ios-build-and-test", label="xcode-27", steps=0, number=1):
    return {"id": number, "name": name, "labels": [label], "conclusion": conclusion,
            "steps": [{"name": "step"}] * steps}


def linux(conclusion, name="macos-changes"):
    return job(conclusion, name, "ubuntu-latest", 3)


@pytest.mark.parametrize(
    ("jobs", "event", "waited"),
    [
        ([job("cancelled")], "schedule", True),
        ([linux("success"), job("cancelled")], "push", True),
        ([job("success", steps=5), job("cancelled")], "schedule", True),
        # The build began, failed, or was never needed.
        ([job("cancelled", steps=2)], "schedule", False),
        ([job("failure", steps=5)], "schedule", False),
        ([job("skipped")], "push", False),
        # Another job of the run failed: that is final.
        ([job("failure", steps=5), job("cancelled")], "schedule", False),
        ([linux("failure"), job("cancelled")], "push", False),
        # The queue's result jobs repeat the macOS job, unless both passed without it.
        ([job("cancelled", "apps"), linux("failure", "ios-build-and-test")], "merge_group", True),
        ([job("cancelled", "apps"), linux("success", "ios-build-and-test")], "merge_group", False),
        ([job("cancelled", "apps"), linux("failure", "mac")], "merge_group", False),
    ],
)
def test_jobs_without_a_machine(jobs, event, waited):
    assert bool(no_machine.jobs_without_machine(jobs, event)) == waited


@pytest.mark.parametrize(("notes", "answer"), [([NOTE], True), (["Canceled by a person"], False), ([], False)])
def test_only_githubs_own_note_counts(monkeypatch, notes, answer):
    answers = {"check-runs/5/annotations": [{"message": note} for note in notes]}
    monkeypatch.setattr(no_machine, "read", answers.__getitem__)
    assert no_machine.no_machine([job("cancelled", number=5)], "schedule") is answer


def github(monkeypatch, newer=(), queue=(), event="push"):
    """Run 7 (number 10) of workflow 3; `newer`: (status, event, jobs) of the runs after it."""
    # GitHub's note is on the macOS job 1; job 2 was stopped by somebody.
    notes = {"check-runs/1/annotations": [{"message": NOTE}], "check-runs/2/annotations": []}
    runs = [{"id": 7, "run_number": 10, "event": event, "status": "completed"}]
    answers = {**notes, "actions/runs/7": runs[0], "git/matching-refs/heads/gh-readonly-queue": list(queue)}
    for number, (status, event, jobs) in enumerate(newer, start=11):
        runs.append({"id": number, "run_number": number, "event": event, "status": status})
        answers[f"actions/runs/{number}/jobs?per_page=100"] = {"jobs": jobs}
    answers["actions/workflows/3/runs?branch=main&per_page=100"] = {"workflow_runs": runs}
    monkeypatch.setattr(no_machine, "read", answers.__getitem__)


@pytest.mark.parametrize(
    ("newer", "queue", "expected"),
    [
        ([], [], "ask"),
        ([], [{"ref": "refs/heads/gh-readonly-queue/main/pr-1-a"}], "wait"),
        # A newer run builds main, even while the queue is busy.
        ([("in_progress", "push", [job(None)])], [{"ref": "x"}], "covered"),
        ([("completed", "schedule", [job("failure", steps=4)])], [], "covered"),
        # It has not said yet whether it builds.
        ([("queued", "push", [])], [], "wait"),
        ([("in_progress", "push", [linux(None)])], [], "wait"),
        # It built nothing: the merge left the app alone, or the run was stopped.
        ([("completed", "push", [linux("success"), job("skipped")])], [], "ask"),
        ([("completed", "push", [job("cancelled", number=2)])], [], "ask"),
        # It got no machine either, so it is the one to start again.
        ([("completed", "push", [job("cancelled")])], [], "covered"),
        # A pull request from a branch named main says nothing about main.
        ([("in_progress", "pull_request", [job(None)])], [], "ask"),
    ],
)
def test_decision_on_main(monkeypatch, newer, queue, expected):
    github(monkeypatch, newer, queue)
    assert no_machine.decision("7", "3") == expected


@pytest.mark.parametrize(
    ("status", "event", "expected"),
    [("completed", "push", "ask"), ("in_progress", "push", "wait"),
     ("in_progress", "schedule", "covered"), ("in_progress", "workflow_dispatch", "covered")],
)
def test_a_nightly_run_checks_more_than_a_merge(monkeypatch, status, event, expected):
    github(monkeypatch, [(status, event, [job("success" if status == "completed" else None)])],
           event="schedule")
    assert no_machine.decision("7", "3") == expected


def decisions(monkeypatch, *answers):
    """Plays the answers in turn; an exception is raised. Returns the clock."""
    left, clock = list(answers), [0.0]

    def decision(run, workflow):
        now = left.pop(0) if len(left) > 1 else left[0]
        if isinstance(now, Exception):
            raise now
        return now

    monkeypatch.setattr(no_machine, "decision", decision)
    monkeypatch.setattr(no_machine.time, "monotonic", lambda: clock[0])
    monkeypatch.setattr(no_machine.time, "sleep", lambda seconds: clock.__setitem__(0, clock[0] + seconds))
    return clock


def test_main_waits_and_then_asks_or_leaves_it(monkeypatch):
    unread = subprocess.CalledProcessError(1, "gh")
    clock = decisions(monkeypatch, "wait", unread, "ask")
    assert no_machine.ask_on_main("7", "3")
    assert clock[0] == 2 * no_machine.POLL_SECONDS
    decisions(monkeypatch, "wait", "covered")
    assert not no_machine.ask_on_main("7", "3")


def test_a_busy_day_does_not_go_without_the_run(monkeypatch):
    clock = decisions(monkeypatch, "wait")
    assert no_machine.ask_on_main("7", "3")
    assert clock[0] == no_machine.MOST_WAIT_SECONDS


@pytest.mark.parametrize(("attempt", "last"), [(1, "false"), (no_machine.MOST_REQUESTS, "true")])
def test_the_last_request(monkeypatch, capsys, attempt, last):
    answers = {f"actions/runs/7/attempts/{attempt}/jobs?per_page=100": {"jobs": [job("cancelled")]},
               "check-runs/1/annotations": [{"message": NOTE}]}
    monkeypatch.setattr(no_machine, "read", answers.__getitem__)
    monkeypatch.setattr(no_machine.sys, "argv", ["no_machine.py", "look"])
    for name, value in {"RUN_ID": "7", "ATTEMPT": str(attempt), "EVENT": "push"}.items():
        monkeypatch.setenv(name, value)
    no_machine.main()
    assert capsys.readouterr().out == f"no-machine=true\nlast={last}\n"
