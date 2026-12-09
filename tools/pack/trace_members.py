#!/usr/bin/env python3
"""Map strace file-access logs of a real Godot run onto pack members.

Input: one or more strace output files (-e trace=openat,open,stat,newfstatat,
statx,access,readlink, with or without -f), and the extracted pack root(s).
Output (JSON): for every pack root, the members the run touched (successful
open/stat of an existing file below the root), and every path below the root
the run asked for that did not exist (ENOENT/ENOTDIR) -- the "requested but not
in the pack" signal used by the missing-member gate.

Only member paths relative to the pack root are written; no pack bytes are read.
The result is written to --out (keep it outside any public repository: member
names are not published, see tools/ci_source523_pack.py).
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

# pid syscall(args...) = result   (strace -f writes "PID " first; -o per pid has none)
LINE = re.compile(r'^(?:\[pid\s+)?(\d+\]?\s+)?(?:\d\d:\d\d:\d\d(?:\.\d+)?\s+)?(?P<call>openat|open|stat|newfstatat|statx|access|faccessat2?|readlink|readlinkat|lstat)\((?P<args>.*)\)\s+=\s+(?P<ret>-?\d+)(?:\s+(?P<err>E[A-Z]+))?')
QUOTED = re.compile(r'"((?:[^"\\]|\\.)*)"')
WRITE_FLAGS = re.compile(r'O_WRONLY|O_RDWR|O_CREAT')


def unescape(text: str) -> str:
    raw = text.encode('latin-1', 'backslashreplace').decode('unicode_escape').encode('latin-1')
    return raw.decode('utf-8', 'surrogateescape')


def parse(path: Path):
    """Yield (call, path, ok, err, writes) for every path-taking syscall line."""
    pending = {}
    with open(path, 'r', encoding='latin-1') as handle:
        for line in handle:
            line = line.rstrip('\n')
            # strace -f splits interrupted calls: "<unfinished ...>" / "<... openat resumed>"
            if line.endswith('<unfinished ...>'):
                head = line.split(None, 1)
                pending[head[0]] = line[:-len('<unfinished ...>')].rstrip()
                continue
            if '<... ' in line and 'resumed>' in line:
                head = line.split(None, 1)
                start = pending.pop(head[0], None)
                if start is None:
                    continue
                line = start + line.split('resumed>', 1)[1]
            match = LINE.search(line)
            if not match:
                continue
            args = match.group('args')
            quoted = QUOTED.search(args)
            if not quoted:
                continue
            ret = int(match.group('ret'))
            yield (match.group('call'), unescape(quoted.group(1)), ret >= 0, match.group('err') or '',
                   bool(WRITE_FLAGS.search(args)))


def normal(path: str) -> str:
    return os.path.normpath(path)


def analyse(traces, roots):
    roots = {name: normal(str(Path(root).resolve())) for name, root in roots.items()}
    result = {name: {'touched': {}, 'absent': {}, 'written': {}} for name in roots}
    for trace in traces:
        for call, path, ok, err, writes in parse(trace):
            if not path.startswith('/'):
                continue
            full = normal(path)
            for name, root in roots.items():
                if full == root or not full.startswith(root + '/'):
                    continue
                relative = full[len(root) + 1:]
                bucket = result[name]
                if writes and ok:
                    bucket['written'][relative] = bucket['written'].get(relative, 0) + 1
                elif ok:
                    if os.path.isfile(full):
                        bucket['touched'][relative] = bucket['touched'].get(relative, 0) + 1
                elif err in ('ENOENT', 'ENOTDIR'):
                    bucket['absent'][relative] = bucket['absent'].get(relative, 0) + 1
                break
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('traces', nargs='+', type=Path)
    parser.add_argument('--root', action='append', required=True,
                        help='NAME=DIR of an extracted pack (repeatable), e.g. pack=/x/source523')
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    roots = dict(item.split('=', 1) for item in args.root)
    files = []
    for trace in args.traces:
        files.extend(sorted(trace.glob('*')) if trace.is_dir() else [trace])
    result = analyse(files, roots)
    args.out.write_text(json.dumps(result, sort_keys=True, ensure_ascii=False))
    for name, bucket in result.items():
        print(f"TRACE_MEMBERS {name}: touched={len(bucket['touched'])} absent={len(bucket['absent'])} written={len(bucket['written'])}",
              file=sys.stderr)


if __name__ == '__main__':
    main()
