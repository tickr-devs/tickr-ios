#!/usr/bin/env python3
"""Builds and tests a branch on a GitHub Mac, or in Xcode Cloud when none comes (branch-tests.yml).

Starts the workflow once more for the GitHub Mac, as a run of its own: GitHub cannot stop a single job,
so this is how a machine that is no longer needed is given back. As in the merge queue (first_mac.py),
Xcode Cloud is asked after GitHub's second look for a free Mac, the first full answer decides, and a
failure is final. When neither gives an answer, GitHub is asked again, MOST_MACHINES times in all.

The free hours of Xcode Cloud are 25 a month, and the merge queue comes first: branches get MOST_A_MONTH
builds. Each one leaves an artifact named after the month and the run, and those are counted.

Exits with 1 unless every app passed. Reads GH_REPO, GH_TOKEN (gh), REF (the branch), QUEUE_HEAD (its
commit), CLOUD_BRANCH (the start of the names of the branches for Xcode Cloud), APPS (both, macos or
ios), ASKED_MONTH (how the artifacts' names of this month begin) and ASKED_FILE and MACHINES_FILE, which it writes: that Xcode
Cloud was asked, and the runs it started, which the workflow stops at the end.
"""

import html
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

import first_mac
from first_mac import ENDED, NOTHING, WAITING

WORKFLOW = "branch-tests.yml"
MOST_MACHINES = 3
# About 14 of the 25 free hours: a build of both apps takes about 7 minutes of them.
MOST_A_MONTH = 120


class BranchCloud(first_mac.Cloud):
    """A branch may be tested twice at one commit, so what stood there before is no answer."""

    def __init__(self) -> None:
        super().__init__()
        self.old_checks = {check["id"] for check in super().checks()}
        self.old_marks = set(self.marks())

    def checks(self) -> list[dict]:
        return [check for check in super().checks() if check["id"] not in self.old_checks]

    def marks(self) -> list[int]:
        statuses = first_mac.read(f"commits/{os.environ['QUEUE_HEAD']}/statuses?per_page=100")
        return [status["id"] for status in statuses if status["context"].startswith(first_mac.CLOUD_MARK)]

    def marked(self) -> bool:
        return not self.old_marks.issuperset(self.marks())


def start_machine() -> int:
    """The id of the new run that waits for a GitHub Mac."""
    answer = json.loads(first_mac.gh(
        "-X", "POST", f"repos/{os.environ['GH_REPO']}/actions/workflows/{WORKFLOW}/dispatches",
        "-f", f"ref={os.environ['REF']}", "-F", "return_run_details=true",
        "-f", f"inputs[apps]={os.environ['APPS']}", "-f", f"inputs[commit]={os.environ['QUEUE_HEAD']}"))
    with open(os.environ["MACHINES_FILE"], "a") as file:
        print(answer["workflow_run_id"], file=file)
    print(f"GitHub Mac: {answer['html_url']}")
    return answer["workflow_run_id"]


def hours_left() -> bool:
    names = first_mac.gh("--paginate", f"repos/{os.environ['GH_REPO']}/actions/artifacts?per_page=100",
                         "--jq", ".artifacts[].name").split("\n")
    used = sum(name.startswith(os.environ["ASKED_MONTH"]) for name in names)
    print(f"Xcode Cloud: {used} of {MOST_A_MONTH} builds of branches used this month")
    return used < MOST_A_MONTH


# The tags of its report that end a line.
LINE_END = re.compile(r"<br>|</(?:dd|dt|li|p|div|summary)>")


def tell_failures(checks: list[dict]) -> None:
    """What Xcode Cloud wrote about its failures: its own page opens only for the team at Apple."""
    for check in checks:
        text = check["output"]["text"]
        if check["app"]["slug"] == first_mac.CLOUD_APP and check["conclusion"] != "success" and text:
            words = html.unescape(re.sub(r"<[^>]+>", "", LINE_END.sub("\n", text)))
            lines = [line.strip() for line in words.splitlines() if line.strip()]
            print("\n".join([f"{check['name']}:", *lines]))


def first_answer(apps: list[str]) -> dict[str, str]:
    """The result of each app; empty when no machine gives one."""
    cloud = BranchCloud()
    machine, machines = start_machine(), 1
    begun = time.monotonic()
    while True:
        try:
            jobs = first_mac.read(f"actions/runs/{machine}/jobs?per_page=100")["jobs"]
            github, results = first_mac.github_answer(jobs, apps)
            if github == ENDED:
                print("answer of the GitHub Mac")
                return results
            results = cloud.look(apps)
            if cloud.state == ENDED:
                print("answer of Xcode Cloud")
                tell_failures(cloud.checks())
                return results
            late = github == WAITING and time.monotonic() - begun >= first_mac.GITHUB_SECONDS
            if cloud.asked is None and cloud.state != NOTHING and (late or github == NOTHING):
                if hours_left():
                    Path(os.environ["ASKED_FILE"]).write_text(os.environ["QUEUE_HEAD"] + "\n")
                    cloud.ask()
                else:
                    cloud.state = NOTHING
            if github == NOTHING and cloud.state == NOTHING:
                if machines == MOST_MACHINES:
                    return {}
                machine, machines = start_machine(), machines + 1
        except subprocess.CalledProcessError as error:
            # One unread answer is no result: the next round reads it again.
            print(f"::warning::GitHub did not answer: {error.stderr.strip()}")
            time.sleep(first_mac.POLL_SECONDS)
            continue
        print(f"GitHub Mac: {github}, Xcode Cloud: {cloud.state if cloud.asked is not None else 'not asked'}",
              flush=True)
        time.sleep(first_mac.POLL_SECONDS)


def main() -> None:
    asked = os.environ["APPS"]
    apps = [app for app in first_mac.STEPS if asked in ("both", app)]
    results = first_answer(apps)
    if not results:
        sys.exit("no machine answered, nothing was tested: start it again later")
    for app, result in results.items():
        print(f"{app}: {result}")
    if set(results.values()) != {"success"}:
        sys.exit("the branch failed; a failure on the GitHub Mac is in the log of its run, named above")


if __name__ == "__main__":
    main()
