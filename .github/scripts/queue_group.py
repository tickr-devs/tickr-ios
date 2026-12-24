#!/usr/bin/env python3
"""One macOS build for several entries of the merge queue (apps-queue.yml).

GitHub starts one run for each queue entry, and the commit of an entry holds the changes of all entries
ahead of it. So the build of the last entry covers those ahead: they ask for no machine and take its
result. When a shared build fails, each entry builds itself, and that finds the one at fault.

    queue_group.py plan     which part this entry has: prints mode=build, mode=covered (a later entry
                            passed) or mode=gone (it left the queue), and macos= and ios= (what the
                            entries up to this one touch) for a build
    queue_group.py settle   after a failed build: waits until the entry ahead has its own result, so
                            that only the entry at fault reports a failure

Both end when they know the answer. The queue's own time limit ends an entry that waits too long.
Reads GH_REPO, GH_TOKEN (gh) and QUEUE_HEAD. Works in a checkout with the full history.
"""

import json
import os
import subprocess
import sys
import time
from dataclasses import dataclass

WORKFLOW = "apps-queue.yml"
QUEUE_REFS = "refs/heads/gh-readonly-queue/main/*"
LOCAL_REFS = "refs/queue"
APPS = ("macos", "ios")
# The step of the job `mac` that runs only with a result.
PASSED_STEP = "Both apps passed"

# Entries that GitHub starts together appear within seconds of each other.
SIBLINGS_SECONDS = 45
# Several entries ask at once, and the workflow's token has 1,000 API requests an hour.
POLL_SECONDS = 60
# So many unread answers in a row, and `plan` gives up: the entry then builds itself.
MOST_UNREAD = 5

# What is known of the macOS build of an entry.
UNDECIDED = "undecided"  # its run has not asked for a machine yet
BUILDING = "building"
PASSED = "passed"
FAILED = "failed"
NOTHING = "nothing"  # no result will come: no machine, stopped, or covered by a later entry


@dataclass(frozen=True)
class Entry:
    sha: str
    build: str


def choose(later: list[Entry]) -> str:
    """build, covered or wait, from the app entries behind this one, nearest first."""
    builds = {entry.build for entry in later}
    if PASSED in builds:
        return "covered"
    if FAILED in builds:
        return "build"
    if builds & {BUILDING, UNDECIDED}:
        return "wait"
    return "build"


def at_fault(ahead: Entry | None) -> bool:
    """After a failed build: whether this entry is the first whose build fails.

    `ahead` is the nearest app entry ahead that is still in the queue; None when there is none.
    """
    return ahead is None or ahead.build == PASSED


def may_ask(later: list[Entry], ahead: list[Entry], in_cloud: set[str]) -> bool:
    """Whether an entry needs a build in Xcode Cloud now. `in_cloud`: the commits that Xcode Cloud builds
    at the moment.

    An entry behind that may still build covers this one. Behind an entry that Xcode Cloud builds this one
    waits too: meanwhile more entries may come that share the next build, and a failure there gives this
    one a new commit. After a failed shared build the entries go one by one from the front, because the
    first that fails sends the others back.
    """
    if choose(later) != "build":
        return False
    shared_failed = any(entry.build == FAILED for entry in later)
    held_by = {FAILED, BUILDING, UNDECIDED} if shared_failed else {FAILED}
    return not any(entry.sha in in_cloud or entry.build in held_by for entry in ahead)


def build_state(run: dict | None, jobs: list[dict]) -> str:
    """The macOS build of one entry, from its queue run."""
    if run is None:
        return UNDECIDED
    ended = run["status"] == "completed"
    build = next((job for job in jobs if job["name"] == "mac"), None)
    if build is None:
        return NOTHING if ended else UNDECIDED
    if build["status"] != "completed":
        return NOTHING if ended else BUILDING
    if build["conclusion"] == "failure":
        return FAILED
    # The job also ends well when no machine answered; its last step then did not run.
    passed = any(s["name"] == PASSED_STEP and s["conclusion"] == "success" for s in build["steps"])
    return PASSED if build["conclusion"] == "success" and passed else NOTHING


def run(*command: str) -> str:
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout


def api(path: str) -> dict:
    return json.loads(run("gh", "api", f"repos/{os.environ['GH_REPO']}/{path}"))


def contains(commit: str, ancestor: str) -> bool:
    answer = subprocess.run(["git", "merge-base", "--is-ancestor", ancestor, commit])
    if answer.returncode not in (0, 1):
        raise RuntimeError(f"git cannot compare {ancestor} with {commit}")
    return answer.returncode == 0


def touched(base: str, head: str) -> dict[str, bool]:
    """Which apps the change from base to head touches (app_changes.sh has the rules)."""
    env = {**os.environ, "EVENT": "merge_group", "QUEUE_BASE": base, "QUEUE_HEAD": head}
    answers = {}
    for app in APPS:
        line = subprocess.run(
            [".github/scripts/app_changes.sh", app], check=True, capture_output=True, text=True, env=env
        ).stdout.strip()
        answers[app] = {"app=true": True, "app=false": False}[line]
    return answers


class Queue:
    """The entries of the queue that touch an app, as git and the runs of the workflow show them."""

    def __init__(self, head: str):
        self.head = head
        self.app_entries: dict[str, bool] = {}
        self.final: dict[str, str] = {}

    def others(self) -> list[str] | None:
        """The other entries ahead of and behind this one that touch an app, in the queue's order;
        None when this entry itself has left the queue."""
        run("git", "fetch", "--quiet", "--prune", "origin", f"+{QUEUE_REFS}:{LOCAL_REFS}/*",
            "+refs/heads/main:refs/remotes/origin/main")
        commits = run("git", "for-each-ref", "--format=%(objectname)", LOCAL_REFS).split()
        if self.head not in commits:
            return None
        related = [c for c in commits if contains(c, self.head) or contains(self.head, c)]
        related.sort(key=lambda c: int(run("git", "rev-list", "--count", c)))
        return [c for n, c in enumerate(related)
                if c != self.head and self.is_app_entry(c, related[:n])]

    def is_app_entry(self, commit: str, ahead: list[str]) -> bool:
        """`ahead`: the entries before it, nearest last. Its own change begins at the nearest one it
        holds, or at main, so an entry may have any number of commits."""
        if commit not in self.app_entries:
            base = next((c for c in reversed(ahead) if contains(commit, c)), None)
            base = base or run("git", "merge-base", "origin/main", commit).strip()
            self.app_entries[commit] = any(touched(base, commit).values())
        return self.app_entries[commit]

    def entry(self, commit: str) -> Entry:
        if commit not in self.final:
            runs = api(f"actions/workflows/{WORKFLOW}/runs?event=merge_group&head_sha={commit}")
            newest = max(runs["workflow_runs"], key=lambda r: r["created_at"], default=None)
            jobs = api(f"actions/runs/{newest['id']}/jobs?per_page=100")["jobs"] if newest else []
            state = build_state(newest, jobs)
            if state in (UNDECIDED, BUILDING):
                return Entry(commit, state)
            self.final[commit] = state
        return Entry(commit, self.final[commit])

    def later(self) -> list[Entry] | None:
        """The app entries behind this one, nearest first; None when it has left the queue."""
        commits = self.others()
        if commits is None:
            return None
        return [self.entry(c) for c in commits if contains(c, self.head)]

    def commits_ahead(self) -> list[str]:
        """The app entries ahead of this one that are not in main yet, nearest last."""
        return [c for c in self.others() or [] if contains(self.head, c)
                and not contains("origin/main", c)]

    def ahead(self) -> Entry | None:
        commits = self.commits_ahead()
        return self.entry(commits[-1]) if commits else None

    def turn(self, later: list[Entry], in_cloud: set[str]) -> bool:
        return may_ask(later, [self.entry(c) for c in self.commits_ahead()], in_cloud)


def wait_after(error: subprocess.CalledProcessError) -> None:
    """One unread answer says nothing about the queue: the next round reads it again."""
    print(f"::warning::the queue was not read: {(error.stderr or '').strip()}", file=sys.stderr)
    time.sleep(POLL_SECONDS)


def plan(head: str) -> None:
    queue = Queue(head)
    time.sleep(SIBLINGS_SECONDS)
    unread = 0
    while True:
        try:
            later = queue.later()
        except subprocess.CalledProcessError as error:
            unread += 1
            if unread == MOST_UNREAD:
                raise
            wait_after(error)
            continue
        unread = 0
        if later is None:
            print("mode=gone")
            return
        mode = choose(later)
        print(f"{mode}: behind this entry {[f'{e.sha[:8]} {e.build}' for e in later]}", file=sys.stderr)
        if mode != "wait":
            break
        time.sleep(POLL_SECONDS)
    print(f"mode={mode}")
    # A build covers the entries ahead too, so it needs every app that any of them touches.
    for app, answer in touched(run("git", "merge-base", "origin/main", head).strip(), head).items():
        print(f"{app}={str(answer).lower()}")


def settle(head: str) -> None:
    queue = Queue(head)
    while True:
        try:
            ahead = queue.ahead()
        except subprocess.CalledProcessError as error:
            wait_after(error)
            continue
        print(f"ahead of this entry: {ahead.sha[:8] + ' ' + ahead.build if ahead else 'none'}")
        if at_fault(ahead):
            return
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    {"plan": plan, "settle": settle}[sys.argv[1]](os.environ["QUEUE_HEAD"])
