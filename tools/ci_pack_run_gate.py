#!/usr/bin/env python3
"""Decide whether a scheduled "Core with original 523 pack" run is needed.

The full run takes hours of shared runners, so a schedule slot runs it only when
* no full run on main started in the last 20 hours (cancelled runs do not
  count), and
* the current commit has no full run that already succeeded: without a new
  merge the answer cannot change. A failed or cancelled one is run again.

Partial runs, pull request runs (tools only, no shard) and slots this gate
skipped are never full runs. Manual runs do not ask this gate.
"""
from __future__ import annotations

import argparse
import datetime
import json
import os
import subprocess

WORKFLOW = 'core-source523-pack.yml'
FULL_RESULT = 'Core with original 523 pack'
PLAN = 'Pack run plan'
RECENT = datetime.timedelta(hours=20)


def is_full(run: dict, jobs: list) -> bool:
    """A run that ran (or is about to run) every check with the pack."""
    if run.get('event') == 'pull_request' or any(job['name'].startswith('Partial pack') for job in jobs):
        return False
    # GitHub never evaluates the name of a job it skips: it is the workflow's
    # expression, "inputs.checks && '...' || 'Pack run plan'".
    return not any(PLAN in job['name'] and job.get('conclusion') == 'skipped' for job in jobs)


def succeeded(jobs: list) -> bool:
    # Not the run's own conclusion: a slot this gate skipped also ends in "success".
    return any(job['name'] == FULL_RESULT and job.get('conclusion') == 'success' for job in jobs)


def decide(runs: list, same_commit: list, jobs_of, run_id: int, now: datetime.datetime) -> tuple[bool, str]:
    """`runs`: newest runs on main; `same_commit`: runs of the current commit."""
    for run in runs:
        started = datetime.datetime.fromisoformat(run['created_at'].replace('Z', '+00:00'))
        if run['id'] == run_id or now - started >= RECENT or run.get('conclusion') in ('cancelled', 'skipped'):
            continue
        if is_full(run, jobs_of(run['id'])):
            return False, f"full run {run['id']} started {run['created_at']}, less than 20 hours ago"
    for run in same_commit:
        if run['id'] == run_id or run.get('conclusion') != 'success':
            continue
        jobs = jobs_of(run['id'])
        if is_full(run, jobs) and succeeded(jobs):
            return False, f"no new commit: full run {run['id']} already passed on this commit"
    return True, 'no full run in the last 20 hours and none passed on this commit'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--repo', default=os.environ.get('GITHUB_REPOSITORY'))
    parser.add_argument('--sha', default=os.environ.get('GITHUB_SHA'))
    parser.add_argument('--run-id', type=int, default=int(os.environ.get('GITHUB_RUN_ID') or 0))
    args = parser.parse_args()

    def api(path: str) -> dict:
        return json.loads(subprocess.run(['gh', 'api', f'repos/{args.repo}/actions/{path}'],
                                         check=True, capture_output=True, text=True).stdout)

    runs = api(f'workflows/{WORKFLOW}/runs?branch=main&per_page=20')['workflow_runs']
    same = api(f'workflows/{WORKFLOW}/runs?head_sha={args.sha}&per_page=50')['workflow_runs']
    run, reason = decide(runs, same, lambda i: api(f'runs/{i}/jobs?per_page=50')['jobs'],
                         args.run_id, datetime.datetime.now(datetime.timezone.utc))
    print(f'::notice title=Daily pack run::{"run" if run else "skipped"}: {reason}', flush=True)
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a') as output:
            output.write(f'run={"true" if run else "false"}\n')


if __name__ == '__main__':
    main()
