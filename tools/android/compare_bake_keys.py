#!/usr/bin/env python3
"""Compare two cold-boot bake stores and flag a stale-cache risk.

Each bake in user://current523_bake has a metadata file <name>.json with its
cache "key" and the "sha256" of the bytes it produced. Run the same original
pack cold on two commits (an empty profile each), then compare:

  same key, different sha256   STALE: a phone that already holds the base
                               bake keeps it, but the head code builds other
                               bytes. Some input of that producer is missing
                               from its key. Fails (exit 1).
  different key, same sha256   harmless: the phone rebuilds once, same bytes.
  different key and sha256     a real model change, rebuilt on the phone.
                               List it before a reseal.

Run it before a reseal, with the base being the commit of the last seal:

  python3 tools/android/compare_bake_keys.py <base bake dir> <head bake dir>

A bake dir is the current523_bake folder of the profile, or any folder above
it (the first current523_bake below it is used).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

BAKE_DIR = "current523_bake"


def bake_dir(path: Path) -> Path:
    if path.name == BAKE_DIR or not path.is_dir():
        return path
    found = sorted(path.rglob(BAKE_DIR))
    return found[0] if found else path


def read_store(path: Path) -> dict[str, tuple[str, str]]:
    """name -> (key, sha256) for every bake metadata file in the folder."""
    store: dict[str, tuple[str, str]] = {}
    for meta in sorted(bake_dir(path).glob("*.json")):
        try:
            value = json.loads(meta.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if not isinstance(value, dict):
            continue
        key, digest = value.get("key"), value.get("sha256")
        if isinstance(key, str) and isinstance(digest, str):
            store[meta.stem] = (key, digest)
    return store


def compare(base: dict[str, tuple[str, str]], head: dict[str, tuple[str, str]]) -> dict[str, list[str]]:
    result: dict[str, list[str]] = {"stale": [], "rekeyed_same_bytes": [], "changed": [],
                                    "only_base": [], "only_head": []}
    for name in sorted(set(base) | set(head)):
        if name not in head:
            result["only_base"].append(name)
        elif name not in base:
            result["only_head"].append(name)
        else:
            (base_key, base_sha), (head_key, head_sha) = base[name], head[name]
            if base_key == head_key and base_sha != head_sha:
                result["stale"].append(name)
            elif base_key != head_key and base_sha == head_sha:
                result["rekeyed_same_bytes"].append(name)
            elif base_key != head_key:
                result["changed"].append(name)
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("base", type=Path)
    parser.add_argument("head", type=Path)
    parser.add_argument("--json", action="store_true", help="print the result as one JSON line")
    args = parser.parse_args(argv)
    base, head = read_store(args.base), read_store(args.head)
    if not base or not head:
        print("BAKE_KEY_COMPARE no bake metadata in %s" % (args.base if not base else args.head), file=sys.stderr)
        return 2
    result = compare(base, head)
    if args.json:
        print(json.dumps({"common": len(set(base) & set(head)), **result}, ensure_ascii=False, sort_keys=True))
    else:
        print("BAKE_KEY_COMPARE common=%d stale=%d changed=%d rekeyed_same_bytes=%d only_base=%d only_head=%d" % (
            len(set(base) & set(head)), len(result["stale"]), len(result["changed"]),
            len(result["rekeyed_same_bytes"]), len(result["only_base"]), len(result["only_head"])))
        for name in result["stale"]:
            print("  STALE (same key, other bytes): %s" % name)
        for name in result["changed"]:
            print("  changed: %s" % name)
    return 1 if result["stale"] else 0


if __name__ == "__main__":
    sys.exit(main())
