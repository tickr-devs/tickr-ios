#!/usr/bin/env python3
"""The first answer about both apps from a GitHub Mac or from Xcode Cloud (apps-queue.yml, job `mac`).

A GitHub Mac that is free begins within two minutes; one that does not may take an hour or never come.
So after GITHUB_SECONDS this asks Xcode Cloud too: it puts a branch at the entry's commit, Xcode Cloud
builds each new branch under xcode-cloud/ and reports a check for each app on that commit. The first of
the two that has built everything decides, and its failure is final.

A later entry may pass before this one: its build holds this change too, so that is an answer as well.
Without it a slow GitHub Mac would hold up entries that Xcode Cloud has already built.

Prints macos= and ios= (success, failure or empty) and result= (passed, failed or none: neither
gave an answer). When Xcode Cloud gives no answer (no hours left this month, or its setup is wrong), the
entry waits for the GitHub Mac as it would without it.

Reads GH_REPO, GH_TOKEN (gh), RUN_ID, QUEUE_HEAD, CLOUD_BRANCH, and MACOS and IOS ("true" when the
build has to cover that app). Works in a checkout with the full history. The branch is removed by the
workflow.
"""

import json
import os
import re
import subprocess
import sys
import time

import queue_group

GITHUB_SECONDS = 120
# Xcode Cloud was seen to begin 25 to 80 seconds after a push.
CLOUD_SECONDS = 600
POLL_SECONDS = 30
# The later entries are read in every second round: each costs several requests of the 1,000 an hour.
ROUNDS_PER_LOOK_BEHIND = 2

# The names of the build steps in the job `apps`, and of the actions in the Xcode Cloud workflow.
STEPS = {"macos": "Build and test macOS", "ios": "Build and test iOS"}
ACTIONS = {"macos": "Build - macOS", "ios": "Test - iOS"}
CLOUD_APP = "xcode-cloud"
# The scripts in ci_scripts end with 40 to 49 when Xcode Cloud itself is not set up as they need (another
# Xcode, no fixtures, no result bundle). That says nothing about the change.
SETUP_FAILURE = re.compile(r"script failed \(exited with code 4\d\)")

WAITING = "waiting"  # not begun
RUNNING = "running"
ENDED = "ended"  # with a result for each app
NOTHING = "nothing"  # no result will come

Answer = tuple[str, dict[str, str]]


def github_answer(jobs: list[dict], apps: list[str]) -> Answer:
    job = next((job for job in jobs if job["name"] == "apps"), None)
    if job is None:
        return WAITING, {}
    if job["status"] != "completed":
        return (RUNNING if job["status"] == "in_progress" else WAITING), {}
    if job["conclusion"] not in ("success", "failure", "timed_out"):
        return NOTHING, {}
    steps = {step["name"]: step["conclusion"] for step in job["steps"]}
    return ENDED, {app: outcome(steps.get(STEPS[app])) for app in apps}


def cloud_answer(checks: list[dict], apps: list[str]) -> Answer:
    newest_of, results, silent = {}, {}, False
    for app in apps:
        own = [check for check in checks if check["app"]["slug"] == CLOUD_APP
               and check["name"].endswith(f"| {ACTIONS[app]}")]
        if not own:
            return WAITING, {}
        newest_of[app] = max(own, key=lambda check: check["id"])
    if any(check["status"] != "completed" for check in newest_of.values()):
        return RUNNING, {}
    for app, check in newest_of.items():
        if (check["conclusion"] in ("cancelled", "skipped", "neutral", "stale")
                or SETUP_FAILURE.search(check["output"]["text"] or "")):
            silent = True
        else:
            results[app] = outcome(check["conclusion"])
    # A real failure is final even when the other app got no answer.
    if silent and "failure" not in results.values():
        return NOTHING, {}
    return ENDED, results


def outcome(conclusion: str | None) -> str:
    """Only a success passes: a step that never ran or any other end of a check is a failure."""
    return "success" if conclusion == "success" else "failure"


def gh(*command: str) -> str:
    return subprocess.run(["gh", "api", *command], check=True, capture_output=True, text=True).stdout


def read(path: str) -> dict:
    return json.loads(gh(f"repos/{os.environ['GH_REPO']}/{path}"))


def ask_cloud() -> bool:
    try:
        gh("-X", "POST", f"repos/{os.environ['GH_REPO']}/git/refs", "--silent",
           "-f", f"ref=refs/heads/{os.environ['CLOUD_BRANCH']}", "-f", f"sha={os.environ['QUEUE_HEAD']}")
    except subprocess.CalledProcessError as error:
        print(f"::warning::Xcode Cloud was not asked: {error.stderr.strip()}", file=sys.stderr)
        return False
    return True


def later_entry_passed(queue: queue_group.Queue) -> bool:
    try:
        later = queue.later()
    except Exception as error:  # A shortcut only: whatever stops it, this entry's own build goes on.
        reason = getattr(error, "stderr", None) or error
        print(f"::warning::the queue was not read: {type(error).__name__}: {reason}", file=sys.stderr)
        return False
    return queue_group.choose(later or []) == "covered"


def first_answer(apps: list[str]) -> dict[str, str]:
    """The result of each app; empty when neither machine gives one."""
    queue = queue_group.Queue(os.environ["QUEUE_HEAD"])
    rounds = 0
    begun = time.monotonic()
    asked = None  # when Xcode Cloud was asked
    cloud = WAITING
    while True:
        rounds += 1
        if rounds % ROUNDS_PER_LOOK_BEHIND == 0 and later_entry_passed(queue):
            print("answer of a later entry", file=sys.stderr)
            return dict.fromkeys(apps, "success")
        try:
            jobs = read(f"actions/runs/{os.environ['RUN_ID']}/jobs?per_page=100")["jobs"]
            github, results = github_answer(jobs, apps)
            if github == ENDED:
                print("answer of the GitHub Mac", file=sys.stderr)
                return results
            if asked is not None and cloud != NOTHING:
                checks = read(f"commits/{os.environ['QUEUE_HEAD']}/check-runs?per_page=100")
                cloud, results = cloud_answer(checks["check_runs"], apps)
                if cloud == ENDED:
                    print("answer of Xcode Cloud", file=sys.stderr)
                    return results
                if cloud == WAITING and time.monotonic() - asked >= CLOUD_SECONDS:
                    print("::warning::Xcode Cloud started nothing", file=sys.stderr)
                    cloud = NOTHING
        except subprocess.CalledProcessError as error:
            # One unread answer is no result: the next round reads it again.
            print(f"::warning::GitHub did not answer: {error.stderr.strip()}", file=sys.stderr)
            time.sleep(POLL_SECONDS)
            continue
        late = github == WAITING and time.monotonic() - begun >= GITHUB_SECONDS
        if asked is None and (late or github == NOTHING):
            asked = time.monotonic()
            cloud = WAITING if ask_cloud() else NOTHING
        print(f"GitHub Mac: {github}, Xcode Cloud: {cloud if asked is not None else 'not asked'}",
              file=sys.stderr)
        if github == NOTHING and cloud == NOTHING:
            return {}
        time.sleep(POLL_SECONDS)


def main() -> None:
    apps = [app for app in STEPS if os.environ[app.upper()] == "true"]
    results = first_answer(apps)
    for app in STEPS:
        print(f"{app}={results.get(app, '')}")
    if not results:
        print("result=none")
    else:
        print(f"result={'passed' if set(results.values()) == {'success'} else 'failed'}")


if __name__ == "__main__":
    main()
