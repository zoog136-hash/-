#!/usr/bin/env python3
"""Missing-member gate: a trimmed pack must behave like the full pack.

Compares a candidate run of .github/workflows/pack-usage-trace.yml (trimmed
pack) with a baseline run (full original pack) of the same game commit:
  (a) every pack path the candidate runs asked for and did not find was also
      absent with the full pack (no new "requested but missing" member), and no
      missing/placeholder/fallback log signal is new or more frequent;
  (b) optional --static: the static usage list (tools/pack/usage_static.py) is
      fully present in the candidate pack listing;
  (c) no core check fails, times out or is skipped with the candidate that
      passed with the baseline.
Inputs are folders holding pack-usage-union.json, pack-run-summary.json and
any log-signals.json files (hashed paths only). Exit 1 on any regression.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path


def load(path: Path, name: str):
    files = sorted(path.rglob(name))
    return [json.loads(f.read_text()) for f in files]


def signals(folder: Path) -> dict:
    total = {}
    for data in load(folder, 'log-signals.json'):
        for key, count in data.get('signals', {}).items():
            total[key] = total.get(key, 0) + count
    return total


def failures(folder: Path) -> set:
    """(kind, check) of every failed / timed-out / stalled / skipped check
    (tools/ci_core_failure_summary.py rows), plus ('incomplete', N) when not
    every planned check completed."""
    names = set()
    for data in load(folder, 'pack-run-summary.json'):
        for row in data.get('rows', []):
            names.add((str(row.get('kind')), str(row.get('check'))))
        if data.get('completed') != data.get('planned'):
            names.add(('incomplete', f"{data.get('completed')}/{data.get('planned')}"))
    return names


def gate(baseline: Path, candidate: Path, static_list: Path | None, candidate_listing: Path | None,
         roots: tuple = ('pack',)):
    problems = []
    base = load(baseline, 'pack-usage-union.json')
    cand = load(candidate, 'pack-usage-union.json')
    if not base or not cand:
        problems.append('pack-usage-union.json missing in baseline or candidate')
    else:
        for root, buckets in cand[0]['roots'].items():
            if root not in roots:
                continue  # an untrimmed root (e.g. the same cooked pack) varies only with the scenario
            known = set(base[0]['roots'].get(root, {}).get('absent', {}))
            new = sorted(set(buckets.get('absent', {})) - known)
            if new:
                problems.append(f'(a) {root}: {len(new)} pack paths requested and absent only with the candidate pack')
    base_signals, cand_signals = signals(baseline), signals(candidate)
    grown = {k: (base_signals.get(k, 0), v) for k, v in cand_signals.items() if v > base_signals.get(k, 0)}
    for key, (before, after) in sorted(grown.items())[:50]:
        problems.append(f'(a) log signal {before}->{after}: {key}')
    if static_list is not None and candidate_listing is not None:
        wanted = set(json.loads(static_list.read_text())['members'])
        present = set(json.loads(candidate_listing.read_text())['members'])
        lost = wanted - present
        if lost:
            problems.append(f'(b) {len(lost)} statically used members are not in the candidate pack')
    new_failures = failures(candidate) - failures(baseline)
    for kind, name in sorted(new_failures):
        problems.append(f'(c) {kind}: {name}')
    return problems


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--baseline', type=Path, required=True)
    parser.add_argument('--candidate', type=Path, required=True)
    parser.add_argument('--static', type=Path, help='static usage list (members) of the full pack')
    parser.add_argument('--candidate-listing', type=Path, help='{"members": [...]} of the candidate pack')
    parser.add_argument('--markdown', type=Path)
    parser.add_argument('--roots', default='pack', help='comma list of trimmed pack roots to compare (default pack)')
    args = parser.parse_args()
    problems = gate(args.baseline, args.candidate, args.static, args.candidate_listing, tuple(args.roots.split(',')))
    text = '## Pack missing-member gate\n\n' + ('PASS: no new absent request, log signal or check failure.\n' if not problems
                                                 else ''.join(f'- {p}\n' for p in problems))
    if args.markdown:
        with open(args.markdown, 'a') as handle:
            handle.write(text)
    print(text)
    raise SystemExit(1 if problems else 0)


if __name__ == '__main__':
    main()
