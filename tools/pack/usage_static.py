#!/usr/bin/env python3
"""Static usage set of an extracted original 523 pack (+ add-ons).

Resolves, from the pack's own manifests, the game data tables and the game
code in this repository, which pack members the game can read. Every member
gets one reason (why it is kept) or one exclusion reason. Sections:

  root/tables      descriptor, add-on record, tables/source.zip: always kept.
  bank             manifest.json (pinned) + the cooked-effect evidence the code
                   reads; actors by tier (--bank-tier):
                     A  identities the game's own selection reaches
                        (tools/pack/usage_static_actors.gd = cook build_jobs:
                        spawn-admitted NPCs, town NPCs, class x weapon,
                        transform, doll, relic, every effect caller sprite);
                     B  + every sprite ID in a code-read table reference
                        column (ItemClass.SpriteID ground items,
                        ClientMapObject, EarthObjectClass, SpellClass effects,
                        SpriteGroupData, SpecialSprite, ...; property tables
                        keyed by sprite are not references);
                     C  + every non-test NpcClass sprite (default: ambiguous
                        reachability is kept).
                   For each kept sprite: every action JSON, every SP2 member
                   its layers name, its static picture and shadow layers.
  images           manifest.json, source/*; members reached from an
                   ItemClass/BuffClass/SpellClass icon role or any Icon row,
                   or named literally (path, folder-less path or no-extension
                   path) by repository code/data or by a pack document
                   (tables, original UI scenes, world map contract, ...).
  maps/tiles       every member (every 523 Land is active, user decision
                   2026-11-09; tiles are the subset the maps use).
  ui, world_links, world_map, equipment_smelt
                   every member (original UI scenes verify their whole file
                   set; the others are small definition add-ons).
  ui_icons         icon-selection.json, its icon pack (packs[].root), the
                   complete UI manifest and only the complete-UI files listed
                   by this repository's scene-scope indexes
                   (source_complete_ui_scope.gd).

Anything else is reported as excluded with its reason. With --dynamic (a
resolved tools/pack/usage_dynamic.py result) every member a traced run touched
is kept too ("dynamic"), so the result is static U dynamic.

Output (--out, keep it outside public repositories: member names):
  {"members": [...], "reasons": {member: reason}, "excluded": {member: reason},
   "sections": {section: {kept, kept_bytes, excluded, excluded_bytes}}}
--check DIR: exit 1 when a member of --list is not a file below DIR (gate b).
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
import re
import sys
import zipfile
from collections import defaultdict
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
TEST_FLAGS = ('TestItem', 'TestNPC', 'TestSpell', 'IsTest')
# Tables keyed by sprite that describe a sprite, not a reference to show it.
PROPERTY_COLUMNS = {('SpriteRun', 'WalkSpriteID'), ('SpriteRun', 'RunSpriteID'), ('SpriteSeparatedWalk', 'SpriteId'),
                    ('SpineAssetMap', 'SpriteID'), ('SpriteAnimationAsset', 'SpriteAnimationID'),
                    ('SkipDamageMotionSprite', 'SpriteID'), ('EffectObjectRestrictDelay', 'SpriteID')}
COMPLETE_UI_MANIFEST_SHA = '121efdebdb481b6630972507aabba4ed434972795f38266ac86525495d4d2eb5'
TOKEN = re.compile(rb'[A-Za-z0-9_\-\./\x80-\xff]{3,}')
CODE_SUFFIXES = ('.gd', '.json', '.tscn', '.tres', '.cfg', '.txt', '.csv')


# ---------------------------------------------------------------- helpers
def files_below(root: Path):
    for folder, _, names in os.walk(root):
        for name in names:
            yield os.path.relpath(os.path.join(folder, name), root)


def table_rows(tables: zipfile.ZipFile, name: str) -> list:
    try:
        return json.loads(tables.read('content/' + name + '.json')).get('rows', [])
    except KeyError:
        return []


def is_test(row: dict) -> bool:
    return any(row.get(flag) is True for flag in TEST_FLAGS)


def code_fields(pattern: str) -> set:
    """Table column names the game code reads (quoted literals in scripts/)."""
    found = set()
    regex = re.compile(pattern)
    for path in (REPO / 'scripts').rglob('*.gd'):
        found.update(regex.findall(path.read_text(encoding='utf-8', errors='replace')))
    return found


def tokens_of(data: bytes, out: set) -> None:
    for token in TOKEN.findall(data):
        token = token.lower().strip(b'./')
        parts = token.split(b'/')
        for index in range(len(parts)):
            tail = b'/'.join(parts[index:])
            out.add(tail)
            if b'.' in parts[-1]:
                out.add(tail.rsplit(b'.', 1)[0])


def corpus(paths) -> set:
    out = set()
    for path in paths:
        if not os.path.isfile(path):
            continue
        if path.endswith('.zip'):
            with zipfile.ZipFile(path) as archive:
                for name in archive.namelist():
                    if name.endswith(('.json', '.txt', '.csv', '.jsonl')):
                        tokens_of(archive.read(name), out)
        else:
            with open(path, 'rb') as handle:
                tokens_of(handle.read(), out)
    return out


# ---------------------------------------------------------------- sections
class Usage:
    def __init__(self, pack: Path):
        self.pack = pack
        self.reasons: dict[str, str] = {}
        self.excluded: dict[str, str] = {}

    def keep(self, member: str, reason: str) -> None:
        if (self.pack / member).is_file() and member not in self.reasons:
            self.reasons[member] = reason

    def keep_tree(self, folder: str, reason: str) -> None:
        base = self.pack / folder
        if base.is_dir():
            for relative in files_below(base):
                self.keep(folder + '/' + relative, reason)
        elif base.is_file():
            self.keep(folder, reason)

    # bank -------------------------------------------------------------
    def bank(self, tables: zipfile.ZipFile, actors_file: Path | None, tier: str) -> dict:
        manifest = json.loads((self.pack / 'bank/manifest.json').read_text())
        actors, members, statics = manifest['actors'], manifest['members'], manifest.get('static_pictures', {})
        self.keep('bank/manifest.json', 'bank:manifest_pinned')
        for name in os.listdir(self.pack / 'bank'):
            if (self.pack / 'bank' / name).is_file() and self.referenced_by_code(name):
                self.keep('bank/' + name, 'bank:code_reads_file')
        tiers: dict[int, str] = {}
        if actors_file is not None:
            for job in json.loads(actors_file.read_text())['jobs']:
                for sprite in job['actions']:
                    tiers.setdefault(int(sprite), 'A:' + job['kind'])
        if tier in ('AB', 'ABC'):
            fields = code_fields(r'"([A-Za-z]*Sprite[A-Za-z]*(?:ID|Id))"')
            for name in tables.namelist():
                if not (name.startswith('content/') and name.endswith('.json')):
                    continue
                table = name[len('content/'):-len('.json')]
                try:
                    rows = json.loads(tables.read(name)).get('rows', [])
                except ValueError:
                    continue
                for row in rows:
                    if not isinstance(row, dict) or is_test(row):
                        continue
                    for field in fields:
                        value = row.get(field)
                        if (isinstance(value, int) and value > 0 and (table, field) not in PROPERTY_COLUMNS
                                and not field.endswith('GroupID')):
                            tiers.setdefault(value, f'B:{table}.{field}')
        if tier == 'ABC':
            for row in table_rows(tables, 'NpcClass'):
                if row.get('TestNPC') is False and isinstance(row.get('Sprite'), int) and row['Sprite'] > 0:
                    tiers.setdefault(row['Sprite'], 'C:NpcClass.Sprite')
        layer_cache: dict[str, set] = {}

        def layer_members(path: str) -> set:
            if path not in layer_cache:
                found = set()

                def walk(value):
                    if isinstance(value, dict):
                        member = value.get('member')
                        if isinstance(member, str) and member in members:
                            found.add(members[member]['path'])
                        for item in value.values():
                            walk(item)
                    elif isinstance(value, list):
                        for item in value:
                            walk(item)
                walk(json.loads((self.pack / 'bank' / path).read_text()))
                layer_cache[path] = found
            return layer_cache[path]

        counts = defaultdict(int)
        for sprite, why in sorted(tiers.items()):
            key = f'sprite:{sprite}'
            for record in actors.get(key, {}).values():
                self.keep('bank/' + record['path'], f'bank:{why}')
                for raw in layer_members(record['path']):
                    self.keep('bank/' + raw, f'bank:{why}')
            for layer in statics.get(key, {}).get('layers', []):
                if layer.get('member') in members:
                    self.keep('bank/' + members[layer['member']]['path'], f'bank:static_picture:{why}')
            counts[why.split(':')[0]] += 1
        return dict(counts)

    def referenced_by_code(self, file_name: str) -> bool:
        needle = file_name.encode()
        for path in list((REPO / 'scripts').rglob('*.gd')) + list((REPO / 'tools' / 'cook').rglob('*.gd')):
            if needle in path.read_bytes():
                return True
        return False

    # images -----------------------------------------------------------
    def images(self, tables_path: Path) -> None:
        manifest = json.loads((self.pack / 'images/manifest.json').read_text())
        self.keep('images/manifest.json', 'images:manifest_pinned')
        self.keep_tree('images/source', 'images:source_tables')
        by_path = {m['path'].lower(): m for m in manifest['members']}
        assets = {a['asset_id']: a for a in manifest['assets']}
        icons = {i['id']: i['asset_id'] for i in manifest['icons']}

        def member_of(asset_id):
            asset = assets.get(asset_id)
            if not asset or asset.get('status') != 'verified_original':
                return None
            path = asset['path'].lower()
            return by_path.get(path) or by_path.get('image/' + path)
        consumer, icon_rows = set(), set()
        for rows in manifest['consumers'].values():
            for row in rows:
                for value in row['roles'].values():
                    member = member_of(icons.get(value)) if value in icons else None
                    if member:
                        consumer.add(member['path'])
        for asset_id in icons.values():
            member = member_of(asset_id)
            if member:
                icon_rows.add(member['path'])
        repo_files = [str(p) for p in REPO.glob('scripts/**/*') if str(p).endswith(CODE_SUFFIXES)]
        repo_files += [str(p) for p in REPO.glob('data/**/*') if str(p).endswith(CODE_SUFFIXES)]
        repo_files += [str(p) for p in REPO.glob('scenes/**/*') if str(p).endswith(CODE_SUFFIXES)]
        repo_tokens = corpus(repo_files)
        pack_docs = [str(tables_path)] + [str(self.pack / p) for p in (
            'ui/original_ui.json', 'world_map/contract.json', 'world_links/manifest.json',
            'ui_icons/icon_pack/original_ui.json', 'ui_icons/complete_pack/original_ui.json')]
        pack_tokens = corpus(pack_docs)
        for member in manifest['members']:
            path, low = member['path'], member['path'].lower()
            relative = low.split('/', 1)[1] if '/' in low else low
            keys = (low.encode(), relative.encode(), relative.rsplit('.', 1)[0].encode())
            target = 'images/' + member['file']
            if path in consumer:
                self.keep(target, 'images:item_buff_spell_icon')
            elif path in icon_rows:
                self.keep(target, 'images:icon_table_row')
            elif any(k in repo_tokens for k in keys):
                self.keep(target, 'images:repository_literal')
            elif any(k in pack_tokens for k in keys):
                self.keep(target, 'images:pack_document_literal')
            else:
                self.excluded[target] = 'images:no_consumer_icon_or_literal_reference'

    # ui_icons ---------------------------------------------------------
    def ui_icons(self) -> None:
        selection = json.loads((self.pack / 'ui_icons/icon-selection.json').read_text())
        self.keep('ui_icons/icon-selection.json', 'ui_icons:selection_pinned')
        for pack in selection.get('packs', []):
            self.keep_tree('ui_icons/' + pack['root'], 'ui_icons:selected_icon_pack')
        self.keep('ui_icons/complete_pack/original_ui.json', 'ui_icons:complete_ui_manifest')
        for path in REPO.glob('data/**/*.json'):
            try:
                data = json.loads(path.read_text())
            except (ValueError, UnicodeDecodeError):
                continue
            if isinstance(data, dict) and data.get('source_manifest_sha256') == COMPLETE_UI_MANIFEST_SHA:
                for member in data.get('files', {}):
                    self.keep('ui_icons/complete_pack/originals/' + member, 'ui_icons:complete_ui_scope_index')

    # whole sections ---------------------------------------------------
    def whole(self) -> None:
        for member in ('source523_pack.json', 'source523_addons.json'):
            self.keep(member, 'root:installer_record')
        self.keep('tables/source.zip', 'tables:pinned_tables')
        self.keep_tree('maps', 'maps:every_land_active')
        self.keep_tree('tiles', 'tiles:map_tile_subset')
        self.keep_tree('ui', 'ui:original_ui_scene_file_set')
        self.keep_tree('world_links', 'world_links:travel_definitions')
        self.keep_tree('world_map', 'world_map:contract')
        self.keep_tree('equipment_smelt', 'equipment_smelt:rules')


def section_of(member: str) -> str:
    parts = member.split('/')
    if parts[0] in ('bank', 'ui_icons') and len(parts) > 2:
        return parts[0] + '/' + parts[1]
    return parts[0] if len(parts) > 1 else '(root)'


def build(pack: Path, actors: Path | None, tier: str, dynamic: Path | None) -> dict:
    usage = Usage(pack)
    tables_path = pack / 'tables/source.zip'
    with zipfile.ZipFile(tables_path) as tables:
        usage.whole()
        bank_counts = usage.bank(tables, actors, tier)
    usage.images(tables_path)
    usage.ui_icons()
    if dynamic is not None:
        data = json.loads(dynamic.read_text())
        for member in data['roots'].get('pack', {}).get('touched', {}):
            usage.keep(member, 'dynamic:touched_by_traced_run')
    sections = defaultdict(lambda: {'kept': 0, 'kept_bytes': 0, 'excluded': 0, 'excluded_bytes': 0, 'reasons': defaultdict(int), 'exclusions': defaultdict(int)})
    for member in files_below(pack):
        size = os.path.getsize(pack / member)
        row = sections[section_of(member)]
        if member in usage.reasons:
            row['kept'] += 1
            row['kept_bytes'] += size
            row['reasons'][usage.reasons[member].split(':')[0] + ':' + usage.reasons[member].split(':')[1]] += 1
        else:
            reason = usage.excluded.get(member) or f'{section_of(member)}:not_referenced_by_code_data_or_manifest'
            usage.excluded[member] = reason
            row['excluded'] += 1
            row['excluded_bytes'] += size
            row['exclusions'][reason] += 1
    members = sorted(usage.reasons)
    listing = hashlib.sha256('\n'.join(members).encode('utf-8', 'surrogateescape')).hexdigest()
    return {'schema': 'twilight-pack-usage-static-v1', 'bank_tier': tier, 'bank_sprites_by_tier': bank_counts,
            'dynamic': bool(dynamic), 'members': members, 'member_list_sha256': listing,
            'reasons': usage.reasons, 'excluded': dict(sorted(usage.excluded.items())),
            'sections': {k: {**{f: v[f] for f in ('kept', 'kept_bytes', 'excluded', 'excluded_bytes')},
                             'reasons': dict(v['reasons']), 'exclusions': dict(v['exclusions'])}
                         for k, v in sorted(sections.items())}}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--pack', type=Path, help='extracted pack directory (source523_pack.json at its root)')
    parser.add_argument('--actors', type=Path, help='output of tools/pack/usage_static_actors.gd')
    parser.add_argument('--bank-tier', choices=('A', 'AB', 'ABC'), default='ABC')
    parser.add_argument('--dynamic', type=Path, help='resolved tools/pack/usage_dynamic.py result to union')
    parser.add_argument('--out', type=Path)
    parser.add_argument('--check', type=Path, help='candidate pack dir: fail when a listed member is missing')
    parser.add_argument('--list', type=Path, help='with --check: a previous --out result')
    args = parser.parse_args()
    if args.check:
        wanted = json.loads(args.list.read_text())['members']
        missing = [m for m in wanted if not (args.check / m).is_file()]
        print(f'PACK_STATIC_CHECK members={len(wanted)} missing={len(missing)}')
        raise SystemExit(1 if missing else 0)
    if not args.pack or not args.out:
        parser.error('--pack and --out are required')
    if args.actors is None:
        print('PACK_STATIC_WARNING no --actors: bank tier A (game selection) is not included', file=sys.stderr)
    result = build(args.pack.resolve(), args.actors, args.bank_tier, args.dynamic)
    args.out.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True))
    total_kept = sum(s['kept_bytes'] for s in result['sections'].values())
    total_excl = sum(s['excluded_bytes'] for s in result['sections'].values())
    for name, row in result['sections'].items():
        print(f"PACK_STATIC {name:24s} kept {row['kept']:7d} {row['kept_bytes']/1e6:10.1f} MB  excluded {row['excluded']:7d} {row['excluded_bytes']/1e6:10.1f} MB")
    print(f"PACK_STATIC total kept {len(result['members'])} {total_kept/1e9:.3f} GB excluded {len(result['excluded'])} {total_excl/1e9:.3f} GB "
          f"list_sha256={result['member_list_sha256']}")


if __name__ == '__main__':
    main()
