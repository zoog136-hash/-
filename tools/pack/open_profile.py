#!/usr/bin/env python3
"""File-open profile of a traced run, split by the scenario markers.

Input: an `strace -f -tt` trace of tools/pack/usage_scenarios.gd (the driver
probes /__pack_usage_marker__/<label> at every phase and around every Land
entry) and the pack roots. For the boot (process start -> "enter") and every
Land entry (land_begin_N -> land_entered_N, the synchronous travel call, and
land_entered_N -> land_end_N, the settle frames) it counts successful opens of
pack files and of user:// files, split into the main thread (the process ID:
these block a frame) and worker threads, with distinct files, their bytes and
files opened more than once. Feeds the prebake / read-ahead design.
Output JSON (--out) holds counts and bytes; --top N adds the most re-opened
paths (names: keep the output out of public repositories).
"""
from __future__ import annotations

import argparse
import json
import os
import re
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from trace_members import QUOTED, unescape  # noqa: E402

LINE = re.compile(r'^(?P<pid>\d+)\s+(?P<time>\d\d:\d\d:\d\d\.\d+)\s+(?P<call>openat|open|stat|newfstatat|statx|access|faccessat2?)\((?P<args>.*)\)\s+=\s+(?P<ret>-?\d+)')
MARKER = '/__pack_usage_marker__/'


def classify(path: str, roots: dict) -> tuple | None:
    for name, root in roots.items():
        if path.startswith(root + '/'):
            return name, path[len(root) + 1:]
    if '/app_userdata/' in path:
        return 'user', path.split('/app_userdata/', 1)[1].split('/', 1)[-1]
    return None


def profile(trace: Path, roots: dict, top: int):
    main_pid = None
    segment = 'boot'
    segments = defaultdict(lambda: {'main': Counter(), 'worker': Counter()})
    order = ['boot']
    with open(trace, 'r', encoding='latin-1') as handle:
        for line in handle:
            match = LINE.match(line)
            if not match:
                continue
            pid = int(match.group('pid'))
            if main_pid is None:
                main_pid = pid
            quoted = QUOTED.search(match.group('args'))
            if not quoted:
                continue
            path = unescape(quoted.group(1))
            if path.startswith(MARKER):
                label = path[len(MARKER):]
                m = re.match(r'land_(begin|entered|end)_(\d+)$', label)
                if m:
                    segment = {'begin': 'land_entry', 'entered': 'land_settle', 'end': 'between'}[m.group(1)] + ':' + m.group(2)
                else:
                    segment = 'after:' + label
                if segment not in segments:
                    order.append(segment)
                continue
            if match.group('call') not in ('openat', 'open') or int(match.group('ret')) < 0 or 'O_DIRECTORY' in match.group('args'):
                continue
            where = classify(os.path.normpath(path), roots)
            if where is None:
                continue
            segments[segment]['main' if pid == main_pid else 'worker'][where] += 1
    sizes = {}

    def size(where):
        if where not in sizes:
            root = roots.get(where[0])
            full = os.path.join(root, where[1]) if root else None
            sizes[where] = os.path.getsize(full) if full and os.path.isfile(full) else 0
        return sizes[where]

    def summary(counter: Counter) -> dict:
        out = {}
        for kind in sorted({w[0] for w in counter}):
            files = {w: c for w, c in counter.items() if w[0] == kind}
            out[kind] = {'opens': sum(files.values()), 'distinct': len(files),
                         'bytes': sum(size(w) for w in files), 'reopened_files': sum(1 for c in files.values() if c > 1),
                         'reopens': sum(c - 1 for c in files.values() if c > 1)}
        return out

    result = {'segments': {}, 'lands': {}}
    for name in order:
        data = segments[name]
        result['segments'][name] = {'main': summary(data['main']), 'worker': summary(data['worker'])}
    for phase in ('land_entry', 'land_settle'):
        rows = [v for k, v in result['segments'].items() if k.startswith(phase + ':')]
        stats = {}
        for thread in ('main', 'worker'):
            for kind in ('pack', 'cooked', 'user'):
                opens = [r[thread].get(kind, {}).get('opens', 0) for r in rows]
                data = [r[thread].get(kind, {}).get('bytes', 0) for r in rows]
                if rows and any(opens):
                    stats[f'{thread}.{kind}'] = {'lands': len(rows), 'opens_median': statistics.median(opens),
                                                 'opens_p90': sorted(opens)[int(len(opens) * 0.9)], 'opens_max': max(opens),
                                                 'bytes_median': statistics.median(data), 'bytes_p90': sorted(data)[int(len(data) * 0.9)],
                                                 'bytes_max': max(data), 'opens_total': sum(opens)}
        result['lands'][phase] = stats
    whole = Counter()
    for data in segments.values():
        whole.update(data['main'])
        whole.update(data['worker'])
    result['whole_run'] = summary(whole)
    if top:
        result['top_reopened'] = [[w[0], w[1], c] for w, c in whole.most_common(top) if c > 1]
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('trace', type=Path)
    parser.add_argument('--root', action='append', required=True, help='NAME=DIR')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--top', type=int, default=0)
    args = parser.parse_args()
    roots = {k: os.path.normpath(str(Path(v).resolve())) for k, v in (r.split('=', 1) for r in args.root)}
    result = profile(args.trace, roots, args.top)
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=1))
    boot = result['segments'].get('boot', {})
    print('OPEN_PROFILE boot', json.dumps(boot, sort_keys=True))
    print('OPEN_PROFILE lands', json.dumps(result['lands'], sort_keys=True))


if __name__ == '__main__':
    main()
