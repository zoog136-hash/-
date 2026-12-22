#!/usr/bin/env python3
"""Summarize a sharded core run: every failed, timed-out and skipped check.

Reads the downloaded shard artifacts (shard-result.json plus each check's own
log <check>.txt) and writes:
* a Markdown table to --markdown (e.g. $GITHUB_STEP_SUMMARY), one row per
  check that did not pass, with the first failure line from that check's log;
* a small JSON file to --json for later reading (no pack bytes, only check
  names, outcome kinds and log lines the checks printed).

Kinds:
* fail: the check failed (exit code, error line or missing completion marker);
* hang_after_result: timed out although its completion marker reported no
  failures, so the process did not exit after a passing run;
* timeout: timed out without a passing completion marker;
* skipped: the check reported that it skipped its meaningful part.
It never changes the verdict; tools/ci_core.py --verify-shards decides that.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re

FAIL_LINE = re.compile(r'(_FAIL\b|"failures":\["|SCRIPT ERROR|^ERROR:|_REQUIRES_|SESSION_OPEN_FAILED|_REJECT )')
NOISE = ('BOOT_PROGRESS', 'FRAME_HITCH', 'at: ', '   at:')
TIMEOUT = re.compile(r"res://tests/(\w+)\.gd.*timed out after (\d+)")
TIMEOUT_LOG = re.compile(r' \(log (\w+)\.txt\)$')
FAILED = re.compile(r'^(\w+)\.txt: exit=(-?\d+), errors=(\d+), completion=(\w+)')
STALLED = re.compile(r'^(\w+)\.txt: stalled (\d+)s after SCRIPT ERROR')


def first_lines(log: Path, limit: int = 2) -> list[str]:
    found = []
    if not log.is_file():
        return found
    for raw in log.read_text(errors='replace').splitlines():
        line = raw.strip()
        if not line or line.startswith(NOISE) or not FAIL_LINE.search(line):
            continue
        match = re.search(r'"failures":\[(.*?)\]', line)
        found.append((match.group(1) if match else line)[:220])
        if len(found) >= limit:
            break
    return found


def passing_marker(log: Path) -> bool:
    if not log.is_file():
        return False
    for line in log.read_text(errors='replace').splitlines():
        match = re.match(r'^[A-Z0-9_]+ (\{.*\})\s*$', line.strip())
        if not match:
            continue
        try:
            data = json.loads(match.group(1))
        except ValueError:
            continue
        if isinstance(data, dict) and data.get('failures') == [] and not data.get('skipped'):
            return True
    return False


def summarize(directory: Path) -> dict:
    rows, shards, planned, completed = [], 0, 0, 0
    for receipt_path in sorted(directory.rglob('shard-result.json')):
        receipt = json.loads(receipt_path.read_text())
        shards += 1
        planned += int(receipt.get('planned', 0))
        completed += len(receipt.get('completed', []))
        shard = receipt.get('shard')
        logs = receipt_path.parent
        for message in receipt.get('failures', []):
            timeout = TIMEOUT.search(message)
            failed = FAILED.match(message)
            stalled = STALLED.match(message)
            name = timeout.group(1) if timeout else failed.group(1) if failed else stalled.group(1) if stalled else None
            if name is None:
                rows.append({'check': '-', 'shard': shard, 'kind': 'fail', 'first': [message[:220]]})
                continue
            named = TIMEOUT_LOG.search(message) if timeout else None
            log = logs / ((named.group(1) if named else name) + '.txt')
            kind = 'stalled_after_error' if stalled else 'fail'
            if timeout:
                kind = 'hang_after_result' if passing_marker(log) else 'timeout'
            rows.append({'check': name, 'shard': shard, 'kind': kind, 'first': first_lines(log)})
        for name, reason in receipt.get('skipped', []):
            rows.append({'check': name, 'shard': shard, 'kind': 'skipped', 'first': [str(reason)[:220]]})
    counts = {}
    for row in rows:
        counts[row['kind']] = counts.get(row['kind'], 0) + 1
    return {'shards': shards, 'planned': planned, 'completed': completed, 'counts': counts,
            'rows': sorted(rows, key=lambda r: (r['kind'], r['check']))}


TITLES = {'fail': 'Failed', 'stalled_after_error': 'Stopped: no output after a SCRIPT ERROR', 'hang_after_result': 'Passed, then did not exit (timed out after its completion marker)',
          'timeout': 'Timed out', 'skipped': 'Skipped'}


def markdown(summary: dict, title: str) -> str:
    out = [f'## {title}', '',
           f"{summary['completed']} of {summary['planned']} checks completed in {summary['shards']} shards. "
           + ', '.join(f"{TITLES[k].split(' (')[0].lower()}: {v}" for k, v in sorted(summary['counts'].items())), '']
    for kind in ('fail', 'stalled_after_error', 'timeout', 'hang_after_result', 'skipped'):
        rows = [r for r in summary['rows'] if r['kind'] == kind]
        if not rows:
            continue
        out += [f'### {TITLES[kind]} — {len(rows)}', '', '| check | shard | first line |', '|---|---|---|']
        for row in rows:
            text = ' / '.join(row['first']) or '(no failure line in its log)'
            out.append(f"| `{row['check']}` | {row['shard']} | {text.replace('|', chr(92) + '|')} |")
        out.append('')
    return '\n'.join(out) + '\n'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('directory', type=Path, help='folder holding the downloaded shard artifacts')
    parser.add_argument('--markdown', type=Path, help='append the Markdown table here')
    parser.add_argument('--json', type=Path, help='write the summary JSON here')
    parser.add_argument('--title', default='Core run summary')
    args = parser.parse_args()
    summary = summarize(args.directory)
    if args.markdown:
        with args.markdown.open('a', encoding='utf-8') as stream:
            stream.write(markdown(summary, args.title))
    if args.json:
        args.json.write_text(json.dumps(summary, ensure_ascii=False, indent=1))
    print('CORE_RUN_SUMMARY', json.dumps({k: summary[k] for k in ('shards', 'planned', 'completed', 'counts')}), flush=True)


if __name__ == '__main__':
    main()
