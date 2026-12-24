#!/usr/bin/env python3
"""Runs that ended because GitHub gave their macOS job no machine (mac-machine.yml, ci-alert.yml).

look: prints no-machine= (true when nothing else in the run failed) and last= (true when a machine has
been asked for MOST_REQUESTS times, so it is not asked for again). Reads GH_REPO, GH_TOKEN (gh),
RUN_ID, ATTEMPT and EVENT.

main: for a run on main, prints ask= (true when the run is to be started again). It first lets the merge
queue finish, as nightly-gives-way.yml does, and leaves the matter to a newer run of the same workflow
that builds main. Reads GH_REPO, GH_TOKEN, RUN_ID and WORKFLOW_ID.
"""

import json
import os
import subprocess
import sys
import time

# How many times in all a machine is asked for, for one run. Then a person looks at it.
MOST_REQUESTS = 6
# After this long (5 hours) the run on main starts again even if the queue is not empty.
MOST_WAIT_SECONDS = 18000
# The time between two looks at the queue and the newer runs.
POLL_SECONDS = 300

MAC = "xcode-27"
NOT_ACQUIRED = "job was not acquired by Runner"
# The merge queue's two result jobs only repeat what its macOS job says.
RESULT_JOBS = ("macos-build-and-test", "ios-build-and-test")
MAIN_EVENTS = ("schedule", "push", "workflow_dispatch")


def passed(job: dict) -> bool:
    return job["conclusion"] in ("success", "skipped")


def result(job: dict) -> bool:
    return job["labels"] == ["ubuntu-latest"] and job["name"] in RESULT_JOBS


def jobs_without_machine(jobs: list[dict], event: str) -> list[dict]:
    """The macOS jobs that ended without a step; none when another job of the run failed."""
    waiting = [job for job in jobs
               if MAC in job["labels"] and job["conclusion"] == "cancelled" and not job["steps"]]
    if any(not (passed(job) or result(job) or job in waiting) for job in jobs):
        return []
    # Both checks passed without this machine: Xcode Cloud answered, or a later entry's build.
    if event == "merge_group" and all(passed(job) for job in jobs if result(job)):
        return []
    return waiting


def gh(*command: str) -> str:
    return subprocess.run(["gh", "api", *command], check=True, stdout=subprocess.PIPE, text=True).stdout


def read(path: str):
    return json.loads(gh(f"repos/{os.environ['GH_REPO']}/{path}"))


def no_machine(jobs: list[dict], event: str) -> bool:
    waiting = jobs_without_machine(jobs, event)
    # GitHub's own note tells this from a job that somebody stopped while it waited.
    return bool(waiting) and all(
        any(NOT_ACQUIRED in note["message"] for note in read(f"check-runs/{job['id']}/annotations"))
        for job in waiting)


def builds(jobs: list[dict]) -> bool:
    """Whether the run has a macOS job that runs, will run or has given a result."""
    return any(MAC in job["labels"] and job["conclusion"] not in ("skipped", "cancelled") for job in jobs)


def covers(event: str, newer: str) -> bool:
    """Only the runs that no push started also check the release app bundle (actions/macos-app)."""
    return event == "push" or newer != "push"


def decision(run: str, workflow: str) -> str:
    """`covered`: a newer run builds main, or waits for a machine itself; `wait`: not known yet, or the queue is busy; `ask`."""
    own = read(f"actions/runs/{run}")
    runs = read(f"actions/workflows/{workflow}/runs?branch=main&per_page=100")["workflow_runs"]
    newer = [other for other in runs
             if other["run_number"] > own["run_number"] and other["event"] in MAIN_EVENTS]
    for other in newer:
        if not covers(own["event"], other["event"]):
            continue
        jobs = read(f"actions/runs/{other['id']}/jobs?per_page=100")["jobs"]
        # One that got no machine either is asked for, or reported, on its own.
        if builds(jobs) or (other["status"] == "completed" and no_machine(jobs, other["event"])):
            return "covered"
    # A run that has not ended may still get its macOS job; a run started again now would take its
    # place among those waiting.
    if any(other["status"] != "completed" for other in newer):
        return "wait"
    return "wait" if read("git/matching-refs/heads/gh-readonly-queue") else "ask"


def ask_on_main(run: str, workflow: str) -> bool:
    begun = time.monotonic()
    while True:
        try:
            now = decision(run, workflow)
        except subprocess.CalledProcessError:
            now = "wait"  # One unread answer is no decision: the next round reads it again.
        print(f"run {run}: {now}", file=sys.stderr)
        if now != "wait":
            return now == "ask"
        if time.monotonic() - begun >= MOST_WAIT_SECONDS:
            return True
        time.sleep(POLL_SECONDS)


def answer(value: bool) -> str:
    return "true" if value else "false"


def main() -> None:
    run = os.environ["RUN_ID"]
    if sys.argv[1] == "look":
        attempt = os.environ["ATTEMPT"]
        jobs = read(f"actions/runs/{run}/attempts/{attempt}/jobs?per_page=100")["jobs"]
        print(f"no-machine={answer(no_machine(jobs, os.environ['EVENT']))}")
        print(f"last={answer(int(attempt) >= MOST_REQUESTS)}")
    elif sys.argv[1] == "main":
        print(f"ask={answer(ask_on_main(run, os.environ['WORKFLOW_ID']))}")
    else:
        sys.exit(f"unknown command: {sys.argv[1]}")


if __name__ == "__main__":
    main()
