#!/usr/bin/env python3
"""Count missing/placeholder/fallback signals in Godot run logs.

Every log line (except BOOT_PROGRESS / USAGE_SCENARIO telemetry) that reports a
missing, absent, placeholder or fallback resource, or a resource/script error,
is normalised (numbers -> N, hex digests -> H, path-like tokens -> their first
two folders + '/...') and counted. The missing-member gate compares these
counts between the full pack (baseline) and a trimmed pack (candidate).
Output: {"signals": {normalised line: count}, "lines": total}.
"""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

# Resource signals only: a generic engine condition error (e.g. a UI node
# timing check) is not a resource outcome and differs run to run.
SIGNAL = re.compile(r'missing|placeholder|fallback|not found|absent|no such file|cannot open|failed to (?:load|open)|'
                    r'SCRIPT ERROR|미설치|없습니다|누락', re.I)
SKIP = re.compile(r'^(?:BOOT_PROGRESS|USAGE_SCENARIO|COOK_PROGRESS|PACK_TRACE)')
HEX = re.compile(r'\b[0-9a-f]{16,}\b', re.I)
PATH = re.compile(r'(?:res://|user://|/)?(?:[\w.\-]+/){2,}[\w.\-]*')
NUM = re.compile(r'\d+')


def normalise(line: str) -> str:
    line = HEX.sub('H', line.strip())
    line = PATH.sub(lambda m: '/'.join(m.group(0).split('/')[:3]) + '/...', line)
    return NUM.sub('N', line)[:300]


def scan(paths):
    signals = {}
    total = 0
    for path in paths:
        files = sorted(p for p in path.rglob('*') if p.is_file() and p.suffix in ('.log', '.txt')) if path.is_dir() else [path]
        for file in files:
            with open(file, 'r', encoding='utf-8', errors='replace') as handle:
                for line in handle:
                    if SKIP.match(line) or not SIGNAL.search(line):
                        continue
                    key = normalise(line)
                    signals[key] = signals.get(key, 0) + 1
                    total += 1
    return {'schema': 'twilight-pack-log-signals-v1', 'lines': total, 'signals': signals}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('logs', nargs='+', type=Path)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    result = scan(args.logs)
    args.out.write_text(json.dumps(result, sort_keys=True, ensure_ascii=False))
    print(f"PACK_LOG_SIGNALS lines={result['lines']} distinct={len(result['signals'])}")


if __name__ == '__main__':
    main()
