#!/usr/bin/env python3
"""Merge the per-run trace reductions of tools/pack/trace_members.py.

  merge   --in DIR... --out FILE [--hash]
          Union of every run: per pack root, touched members and absent
          (requested, not present) paths with run counts. With --hash, every
          path is replaced by sha256(path) so the result can leave a public CI
          runner without member names (resolve it locally with `resolve`).
  resolve --in FILE --pack NAME=DIR... --out FILE
          Map a hashed merge back to member paths by hashing every file of the
          local extracted pack (absent paths that are not members stay hashed).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path


def path_hash(path: str) -> str:
    return hashlib.sha256(path.encode('utf-8', 'surrogateescape')).hexdigest()


def merge(inputs, hashed):
    out = {}
    runs = 0
    for directory in inputs:
        files = sorted(directory.rglob('*.json')) if directory.is_dir() else [directory]
        for file in files:
            try:
                data = json.loads(file.read_text())
            except (OSError, ValueError):
                continue
            if not isinstance(data, dict):
                continue
            already = bool(data.get('hashed'))
            if 'roots' in data and 'runs' in data:  # an earlier merge
                runs += int(data['runs'])
                data = data['roots']
                weight = None
            else:
                runs += 1
                weight = 1
            if already and not hashed:
                raise ValueError(f'{file}: hashed input cannot be merged into a named result')
            for root, buckets in data.items():
                target = out.setdefault(root, {'touched': {}, 'absent': {}})
                for kind in ('touched', 'absent'):
                    for path, count in buckets.get(kind, {}).items():
                        key = path_hash(path) if hashed and not already else path
                        target[kind][key] = target[kind].get(key, 0) + (count if weight is None else 1)
    return {'schema': 'twilight-pack-usage-dynamic-v1', 'hashed': bool(hashed), 'runs': runs, 'roots': out}


def resolve(data, packs):
    if not data.get('hashed'):
        return data
    result = {'schema': data['schema'], 'hashed': False, 'runs': data['runs'], 'roots': {}, 'unresolved': {}}
    for root, buckets in data['roots'].items():
        base = packs.get(root)
        names = {}
        if base:
            for folder, _, files in os.walk(base):
                for name in files:
                    relative = os.path.relpath(os.path.join(folder, name), base)
                    names[path_hash(relative)] = relative
        target = result['roots'][root] = {'touched': {}, 'absent': {}}
        missing = result['unresolved'][root] = {'touched': 0, 'absent': 0}
        for kind in ('touched', 'absent'):
            for key, count in buckets[kind].items():
                if key in names:
                    target[kind][names[key]] = count
                else:
                    target[kind][key] = count
                    missing[kind] += 1
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    sub = parser.add_subparsers(dest='command', required=True)
    m = sub.add_parser('merge')
    m.add_argument('--in', dest='inputs', nargs='+', type=Path, required=True)
    m.add_argument('--out', type=Path, required=True)
    m.add_argument('--hash', action='store_true')
    r = sub.add_parser('resolve')
    r.add_argument('--in', dest='input', type=Path, required=True)
    r.add_argument('--pack', action='append', default=[])
    r.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    if args.command == 'merge':
        result = merge(args.inputs, args.hash)
    else:
        result = resolve(json.loads(args.input.read_text()), dict(item.split('=', 1) for item in args.pack))
    args.out.write_text(json.dumps(result, sort_keys=True, ensure_ascii=False))
    for root, buckets in result['roots'].items():
        print(f"PACK_USAGE_DYNAMIC {root} runs={result['runs']} touched={len(buckets['touched'])} absent={len(buckets['absent'])}")


if __name__ == '__main__':
    main()
