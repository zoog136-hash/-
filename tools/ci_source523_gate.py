#!/usr/bin/env python3
"""Throttle actual optional pack runs, not successful gate-only workflows.

GitHub reports a workflow as successful when its gate succeeds and every
downstream pack job is skipped. Such runs must not restart the 20-hour window.
Queued/running workflows still reserve a slot; completed ones must have
admitted pack work. Manual and pull-request invocations always proceed.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import subprocess
from urllib.parse import urlencode

WORKFLOW = 'core-source523-pack.yml'
WINDOW = timedelta(hours=20)


def gh_json(endpoint: str) -> dict:
    result = subprocess.run(['gh', 'api', endpoint], check=True, capture_output=True, text=True)
    return json.loads(result.stdout)


def entries(api, endpoint: str, field: str):
    """Read every page; an API error or malformed response must fail the gate."""
    separator = '&' if '?' in endpoint else '?'
    page = 1
    while True:
        payload = api(f'{endpoint}{separator}per_page=100&page={page}')
        rows = payload[field]
        if not isinstance(rows, list):
            raise ValueError(f'{field} is not a list')
        yield from rows
        if len(rows) < 100:
            return
        page += 1


def blocking_run(repository: str, run_id: int, now: datetime, api=gh_json) -> int | None:
    since = now - WINDOW
    query = urlencode({'branch': 'main', 'created': '>' + since.isoformat()})
    endpoint = f'repos/{repository}/actions/workflows/{WORKFLOW}/runs?{query}'
    for run in entries(api, endpoint, 'workflow_runs'):
        if run['id'] == run_id or run['conclusion'] in ('cancelled', 'skipped'):
            continue
        created = datetime.fromisoformat(run['created_at'].replace('Z', '+00:00'))
        if created <= since or created > now:
            continue
        if run['status'] != 'completed':
            return run['id']
        jobs = entries(api, f'repos/{repository}/actions/runs/{run["id"]}/jobs', 'jobs')
        for job in jobs:
            pack_job = job['name'] == 'Pack run plan' or re.fullmatch(r'Pack shard \d+', job['name'])
            if pack_job and job['conclusion'] not in ('cancelled', 'skipped'):
                return run['id']
    return None


def main(argv=None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--event', required=True)
    parser.add_argument('--repository', required=True)
    parser.add_argument('--run-id', required=True, type=int)
    args = parser.parse_args(argv)
    blocker = None
    if args.event == 'schedule':
        blocker = blocking_run(args.repository, args.run_id, datetime.now(timezone.utc))
    value = 'true' if blocker is None else 'false'
    # No output is written before all required API reads succeed.
    with Path(os.environ['GITHUB_OUTPUT']).open('a', encoding='utf-8') as output:
        output.write(f'run={value}\n')
    print(f'PACK_GATE run={value} blocking_run={blocker}')


if __name__ == '__main__':
    main()
