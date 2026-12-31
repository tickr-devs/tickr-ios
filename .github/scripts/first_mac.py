#!/usr/bin/env python3
"""The first answer about both apps from a GitHub Mac or from Xcode Cloud (apps-queue.yml, job `mac`).

GitHub looks for a free Mac at once and then every five minutes, three times in all. The free hours of
Xcode Cloud are few, so this waits for the second look (GITHUB_SECONDS) and then asks Xcode Cloud too: it
puts a branch at the entry's commit, Xcode Cloud builds each new branch under xcode-cloud/ and reports a
check for each app on that commit. The first of the two that has built everything decides, and its failure
is final. No build is asked for while another one may make it needless (queue_group.py, `turn`).

Xcode Cloud misses some new branches. It marks the commit within a minute of one it has seen, so without
a mark it is asked once more, with a second branch.

A later entry may pass before this one: its build holds this change too, so that is an answer as well.
Without it a slow GitHub Mac would hold up entries that Xcode Cloud has already built.

Prints macos= and ios= (success, failure or empty) and result= (passed, failed or none: neither
gave an answer). When Xcode Cloud gives no answer (no hours left this month, or its setup is wrong), the
entry waits for the GitHub Mac as it would without it.

branch_mac.py asks both for a branch, with the functions of this file.

Reads GH_REPO, GH_TOKEN (gh), RUN_ID, QUEUE_HEAD, CLOUD_BRANCH (the start of the branches' names), and MACOS and IOS ("true" when the
build has to cover that app). Works in a checkout with the full history. The branches are removed by the
workflow.
"""

import json
import os
import re
import subprocess
import sys
import time

import queue_group

GITHUB_SECONDS = 330
# Xcode Cloud marked a commit 5 to 63 seconds after the push of its branch, or never.
MARK_SECONDS = 120
MOST_ASKED = 2
# It was seen to begin 25 to 210 seconds after a push.
CLOUD_SECONDS = 600
# The longest wait for another build before Xcode Cloud is asked all the same.
MOST_HELD_SECONDS = 1200
POLL_SECONDS = 30
# The later entries are read in every second round: each costs several requests of the 1,000 an hour.
ROUNDS_PER_LOOK_BEHIND = 2

# The names of the build steps in the job `apps`, and of the actions in the Xcode Cloud workflow.
STEPS = {"macos": "Build and test macOS", "ios": "Build and test iOS"}
ACTIONS = {"macos": "Build - macOS", "ios": "Test - iOS"}
CLOUD_APP = "xcode-cloud"
CLOUD_FOLDER = "xcode-cloud"
# The mark on a commit is a status "Tickr | <name of the workflow at Apple>".
CLOUD_MARK = "Tickr | "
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


def read(path: str) -> dict | list:
    return json.loads(gh(f"repos/{os.environ['GH_REPO']}/{path}"))


def ask_cloud(number: int) -> bool:
    try:
        gh("-X", "POST", f"repos/{os.environ['GH_REPO']}/git/refs", "--silent",
           "-f", f"ref=refs/heads/{os.environ['CLOUD_BRANCH']}-{number}", "-f", f"sha={os.environ['QUEUE_HEAD']}")
    except subprocess.CalledProcessError as error:
        print(f"::warning::Xcode Cloud was not asked: {error.stderr.strip()}", file=sys.stderr)
        return False
    return True


def marked_by_cloud() -> bool:
    statuses = read(f"commits/{os.environ['QUEUE_HEAD']}/statuses?per_page=100")
    return any(status["context"].startswith(CLOUD_MARK) for status in statuses)


class Cloud:
    """The build of one commit in Xcode Cloud, from the request to its answer."""

    def __init__(self) -> None:
        self.state = WAITING
        self.asked: float | None = None  # when it was asked last
        self.times = 0

    def ask(self) -> None:
        self.asked, self.times = time.monotonic(), self.times + 1
        self.state = WAITING if ask_cloud(self.times) else NOTHING

    def checks(self) -> list[dict]:
        return read(f"commits/{os.environ['QUEUE_HEAD']}/check-runs?per_page=100")["check_runs"]

    def marked(self) -> bool:
        return marked_by_cloud()

    def look(self, apps: list[str]) -> dict[str, str]:
        """Reads the answer: the result of each app once `state` is ENDED. Asks once more when Xcode
        Cloud missed the branch, and gives up when nothing begins."""
        if self.asked is None or self.state == NOTHING:
            return {}
        self.state, results = cloud_answer(self.checks(), apps)
        silent = time.monotonic() - self.asked if self.state == WAITING else 0
        if self.times < MOST_ASKED and silent >= MARK_SECONDS and not self.marked():
            print("::warning::Xcode Cloud missed the branch; asking once more", file=sys.stderr)
            self.ask()
        elif silent >= CLOUD_SECONDS:
            print("::warning::Xcode Cloud started nothing", file=sys.stderr)
            self.state = NOTHING
        return results


def commits_in_cloud() -> set[str]:
    """The commits of all its branches: every page, since one left behind would push out newer ones."""
    path = f"repos/{os.environ['GH_REPO']}/git/matching-refs/heads/{CLOUD_FOLDER}?per_page=100"
    return set(gh("--paginate", path, "--jq", ".[].object.sha").split())


def look_at_queue(queue: queue_group.Queue, due: bool) -> str:
    """`covered`: a later entry passed; `hold`: another build may make one in Xcode Cloud needless;
    `free` otherwise. `due`: Xcode Cloud would be asked now."""
    try:
        later = queue.later()
        if later is None:  # The entry has left the queue.
            return "hold"
        if queue_group.choose(later) == "covered":
            return "covered"
        if not due:
            return "free"
        return "free" if queue.turn(later, commits_in_cloud()) else "hold"
    except Exception as error:  # A shortcut only: whatever stops it, this entry's own build goes on.
        reason = getattr(error, "stderr", None) or error
        print(f"::warning::the queue was not read: {type(error).__name__}: {reason}", file=sys.stderr)
        return "free"


def first_answer(apps: list[str]) -> dict[str, str]:
    """The result of each app; empty when neither machine gives one."""
    queue = queue_group.Queue(os.environ["QUEUE_HEAD"])
    rounds = 0
    begun = time.monotonic()
    due = None  # when Xcode Cloud could first be asked
    cloud = Cloud()
    while True:
        rounds += 1
        others = ""
        if rounds % ROUNDS_PER_LOOK_BEHIND == 0:
            others = look_at_queue(queue, due is not None and cloud.asked is None)
        if others == "covered":
            print("answer of a later entry", file=sys.stderr)
            return dict.fromkeys(apps, "success")
        try:
            jobs = read(f"actions/runs/{os.environ['RUN_ID']}/jobs?per_page=100")["jobs"]
            github, results = github_answer(jobs, apps)
            if github == ENDED:
                print("answer of the GitHub Mac", file=sys.stderr)
                return results
            results = cloud.look(apps)
            if cloud.state == ENDED:
                print("answer of Xcode Cloud", file=sys.stderr)
                return results
        except subprocess.CalledProcessError as error:
            # One unread answer is no result: the next round reads it again.
            print(f"::warning::GitHub did not answer: {error.stderr.strip()}", file=sys.stderr)
            time.sleep(POLL_SECONDS)
            continue
        late = github == WAITING and time.monotonic() - begun >= GITHUB_SECONDS
        if cloud.asked is None and (late or github == NOTHING):
            if due is None:
                due = time.monotonic()
                others = look_at_queue(queue, True)
            if others == "free" or time.monotonic() - due >= MOST_HELD_SECONDS:
                cloud.ask()
        print(f"GitHub Mac: {github}, Xcode Cloud: {cloud.state if cloud.asked is not None else 'not asked'}",
              file=sys.stderr)
        if github == NOTHING and cloud.state == NOTHING:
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
