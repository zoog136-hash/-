#!/usr/bin/env python3
"""Raw SP2 dependency of cooked-covered actors (proposal input, no code change).

Inputs: the extracted pack, the extracted cooked pack root (folder holding
<FORMAT_TAG>/actors/<kind>_<sprite>.twca), a static usage result
(tools/pack/usage_static.py --out) and optionally resolved dynamic results
(tools/pack/usage_dynamic.py, roots "pack" and "cooked").

Reports (IDs, counts and bytes only):
  * cooked coverage of the statically kept sprites, by cooked kind;
  * dynamic: action JSONs and SP2 members read for sprites that have a cooked
    bundle, cooked bundles requested but absent;
  * savings if raw were no longer needed for cooked-covered sprites: kept
    members referenced only by cooked-covered sprites (exclusive bytes),
    measured on the bank manifest closure.
"""
from __future__ import annotations

import argparse
import json
import os
import re
from collections import Counter, defaultdict
from pathlib import Path

SPRITE_FILE = re.compile(r'([a-z]+)_(\d+)(?:_field|_cast)?\.twca$')


def cooked_sprites(root: Path) -> dict[int, set]:
    out = defaultdict(set)
    for path in root.glob('*/actors/*.twca'):
        match = SPRITE_FILE.match(path.name)
        if match:
            out[int(match.group(2))].add(match.group(1))
    return out


def owners(pack: Path, sprites) -> dict[str, set]:
    """member path -> sprites whose actions/static picture reference it."""
    manifest = json.loads((pack / 'bank/manifest.json').read_text())
    actors, members, statics = manifest['actors'], manifest['members'], manifest.get('static_pictures', {})
    result = defaultdict(set)
    for sprite in sprites:
        key = f'sprite:{sprite}'
        for record in actors.get(key, {}).values():
            result['bank/' + record['path']].add(sprite)
            stack = [json.loads((pack / 'bank' / record['path']).read_text())]
            while stack:
                value = stack.pop()
                if isinstance(value, dict):
                    member = value.get('member')
                    if isinstance(member, str) and member in members:
                        result['bank/' + members[member]['path']].add(sprite)
                    stack.extend(value.values())
                elif isinstance(value, list):
                    stack.extend(value)
        for layer in statics.get(key, {}).get('layers', []):
            if layer.get('member') in members:
                result['bank/' + members[layer['member']]['path']].add(sprite)
    return result


def sprite_of(member: str):
    match = re.search(r'bank/actors/(\d+)/', member) or re.search(r'/(\d+)-\d+\.sp2$', member)
    return int(match.group(1)) if match else None


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--pack', type=Path, required=True)
    parser.add_argument('--cooked', type=Path, required=True)
    parser.add_argument('--static', type=Path, required=True)
    parser.add_argument('--dynamic', type=Path, nargs='*', default=[])
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    cooked = cooked_sprites(args.cooked)
    static = json.loads(args.static.read_text())
    kept = set(static['members'])
    kept_sprites = set()
    for member in kept:
        if member.startswith('bank/actors/'):
            kept_sprites.add(int(member.split('/')[2]))
    covered = {s for s in kept_sprites if s in cooked}
    by_kind = Counter(k for s in covered for k in cooked[s])
    owner = owners(args.pack, kept_sprites)
    size = {m: os.path.getsize(args.pack / m) for m in owner}
    exclusive = [m for m, who in owner.items() if who and who <= covered]
    shared = [m for m, who in owner.items() if who & covered and not who <= covered]
    report = {
        'kept_sprites': len(kept_sprites), 'cooked_sprites': len(cooked), 'kept_sprites_with_cooked_bundle': len(covered),
        'covered_by_kind': dict(by_kind),
        'exclusive_to_cooked_sprites': {'members': len(exclusive), 'bytes': sum(size[m] for m in exclusive),
                                        'raw_bytes': sum(size[m] for m in exclusive if '/raw/' in m),
                                        'json_bytes': sum(size[m] for m in exclusive if '/actors/' in m)},
        'shared_with_uncooked_sprites': {'members': len(shared), 'bytes': sum(size[m] for m in shared)},
        'dynamic': {},
    }
    for path in args.dynamic:
        data = json.loads(path.read_text())
        roots = data.get('roots', data)  # a merge or a single trace_members.py result
        touched = roots.get('pack', {}).get('touched', {})
        absent_cooked = sorted(p for p in roots.get('cooked', {}).get('absent', {}) if p.endswith('.twca'))
        reads = defaultdict(lambda: {'json': 0, 'json_bytes': 0, 'raw': 0, 'raw_bytes': 0})
        sprites_read = defaultdict(set)
        for member in touched:
            sprite = sprite_of(member)
            if sprite is None or not member.startswith('bank/'):
                continue
            kind = 'json' if '/actors/' in member else 'raw'
            group = 'cooked_covered' if sprite in cooked else 'not_cooked'
            reads[group][kind] += 1
            reads[group][kind + '_bytes'] += os.path.getsize(args.pack / member)
            sprites_read[group].add(sprite)
        report['dynamic'][path.name] = {
            'reads': {k: dict(v) for k, v in reads.items()},
            'sprites_read': {k: len(v) for k, v in sprites_read.items()},
            'cooked_covered_sprites_read': sorted(sprites_read['cooked_covered']),
            'absent_cooked_bundles': [Path(p).name for p in absent_cooked],
        }
    args.out.write_text(json.dumps(report, indent=1, sort_keys=True))
    print(json.dumps({k: v for k, v in report.items() if k != 'dynamic'}, sort_keys=True))
    for name, row in report['dynamic'].items():
        print('DYNAMIC', name, json.dumps({'reads': row['reads'], 'sprites_read': row['sprites_read'],
                                            'absent_cooked_bundles': len(row['absent_cooked_bundles'])}, sort_keys=True))


if __name__ == '__main__':
    main()
