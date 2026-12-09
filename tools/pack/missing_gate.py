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


def scenario_lines(folder: Path, phase: str) -> list:
    """The `USAGE_SCENARIO <phase>` results of every scenario log in a folder."""
    rows = []
    prefix = f'USAGE_SCENARIO {phase} '
    for log in sorted(folder.rglob('*.log')):
        for line in log.read_text(encoding='utf-8', errors='replace').splitlines():
            if line.startswith(prefix):
                rows.append(json.loads(line[len(prefix):]))
    return rows


# Scenario section checks (tools/pack/usage_scenarios.gd) and the fields that
# must equal the baseline run of the same game commit.
SECTION_CHECKS = {
    'equipment523': ('rules_sha256', 'effects_sha256', 'rows'),
    'lobby': ('selection_mode', 'manifest_files'),
    'guardian523': ('frames', 'textures'),
    'lobby_render': (),
    'guardian_render': ('frames', 'lit_frames'),
}


def tables_lines(folder: Path) -> list:
    return scenario_lines(folder, 'tables')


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
    # Tables loaded from the pack: the same definitions and catalog as the
    # full pack on the same game commit, every fixed-path copy the same bytes.
    base_tables, cand_tables = tables_lines(baseline), tables_lines(candidate)
    if base_tables and not cand_tables:
        problems.append('(a) tables check missing in the candidate run')
    for row in cand_tables:
        if not all(row.get('table_copies_same_bytes', {}).values()) or not row.get('table_copies_same_bytes'):
            problems.append(f"(a) tables copies differ: {row.get('table_copies_same_bytes')}")
        if base_tables:
            for field in ('native_item_definitions', 'catalog_items', 'full_item_catalog', 'tables_sha256'):
                if row.get(field) != base_tables[0].get(field):
                    problems.append(f"(a) tables {field}: {base_tables[0].get(field)} -> {row.get(field)}")
    # Game pack sections: each check must pass in the candidate run and
    # report the same pinned identity / counts as the baseline run.
    for phase, fields in SECTION_CHECKS.items():
        base_rows, cand_rows = scenario_lines(baseline, phase), scenario_lines(candidate, phase)
        if any(row.get('ok') for row in base_rows) and not cand_rows:
            problems.append(f'(a) {phase} check missing in the candidate run')
        for row in cand_rows:
            if not row.get('ok'):
                problems.append(f"(a) {phase} not ok: {row.get('status') or row.get('error') or row.get('reason') or row}")
            # A section new to the game pack has no passing baseline row (the
            # full original pack does not carry it): then only `ok` counts.
            if base_rows and base_rows[0].get('ok'):
                for field in fields:
                    if row.get(field) != base_rows[0].get(field):
                        problems.append(f"(a) {phase} {field}: {base_rows[0].get(field)} -> {row.get(field)}")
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
