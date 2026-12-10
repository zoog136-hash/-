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
import struct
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


def s32_tail_sprites(raw: bytes):
    """Sprite IDs of an S32 tail (port of current523_static_spr.gd parse_tail);
    None when the tail does not parse."""
    if not raw:
        return []
    if len(raw) < 2:
        return None
    cursor = 2
    for _ in range(struct.unpack_from('<H', raw, 0)[0]):
        if cursor >= len(raw):
            return None
        size = raw[cursor]
        cursor += 1
        if size + 8 > len(raw) - cursor:
            return None
        cursor += size + 8
    if cursor == len(raw):
        return []
    if len(raw) - cursor < 2:
        return None
    word = struct.unpack_from('<H', raw, cursor)[0]
    cursor += 2
    count, stride = word & 32767, (10 if word & 32768 else 6)
    if count > (len(raw) - cursor) // stride:
        return None
    return [struct.unpack_from('<H', raw, cursor + i * stride)[0] for i in range(count)]


def map_object_sprites(pack: Path) -> set:
    manifest = json.loads((pack / 'maps/source523.json').read_text())
    found = set()
    for member in manifest['members']:
        tail = member.get('sections', {}).get('tail')
        if not tail:
            continue
        with open(pack / 'maps' / member['path'], 'rb') as handle:
            handle.seek(int(tail['offset']))
            sprites = s32_tail_sprites(handle.read(int(tail['bytes'])))
        if sprites is None:
            raise ValueError('S32 tail does not parse: ' + member['member'])
        found.update(s for s in sprites if s > 0)
    return found


SPRITE_KEY = re.compile(r'sprite', re.I)
NOT_SPRITE_ID = re.compile(r'offset|present|actionno|action_no|groupid|group_id|scale|count|frame', re.I)


def repo_sprite_values(data) -> set:
    """Integers under keys naming a sprite (sprite_id, Sprite, DisplaySpriteID,
    run_sprite_id, inworld_sprite_ids, ...) anywhere in a JSON document."""
    found = set()
    stack = [data]
    while stack:
        value = stack.pop()
        if isinstance(value, dict):
            for key, item in value.items():
                if SPRITE_KEY.search(key) and not NOT_SPRITE_ID.search(key):
                    for number in (item if isinstance(item, list) else [item]):
                        if isinstance(number, int) and not isinstance(number, bool) and number > 0:
                            found.add(number)
                stack.append(item)
        elif isinstance(value, list):
            stack.extend(value)
    return found


def tokens_of(data: bytes, out: set) -> None:
    for token in TOKEN.findall(data):
        token = token.lower().strip(b'./')
        if token.endswith(b'_'):
            out.add(token)
        parts = token.split(b'/')
        for index in range(len(parts)):
            tail = b'/'.join(parts[index:])
            out.add(tail)
            if b'.' in parts[-1]:
                out.add(tail.rsplit(b'.', 1)[0])


# Registry tables that list every asset path: naming a path there is not a use.
REGISTRY_TABLES = {'content/AssetView.json', 'content/AssetType.json', 'content/Icon.json'}


def corpus(paths) -> set:
    out = set()
    for path in paths:
        if not os.path.isfile(path):
            continue
        if path.endswith('.zip'):
            with zipfile.ZipFile(path) as archive:
                for name in archive.namelist():
                    if name in REGISTRY_TABLES:
                        continue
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
            # A later rule (the dynamic union after the phone basis) can keep
            # a member an earlier one left out: it is then kept, not both.
            self.excluded.pop(member, None)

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
        contexts = self.sprite_contexts = defaultdict(set)

        def note(sprite: int, why: str) -> None:
            tiers.setdefault(sprite, why)
            contexts[sprite].add(why)
        # (job kind, body sprite) -> every such job's exact entry is in the
        # cooked pack (usage_static_actors.gd --cooked); empty without it.
        self.job_cooked = {}
        if actors_file is not None:
            for job in json.loads(actors_file.read_text())['jobs']:
                for sprite in job['actions']:
                    note(int(sprite), 'A:' + job['kind'])
                if 'cooked' in job:
                    key = (job['kind'], int(job['sprite']))
                    self.job_cooked[key] = self.job_cooked.get(key, True) and bool(job['cooked'])
        # Map objects: every S32 tail sprite record of every (active) Land
        # (current523_bank_objects.gd draws them from the bank).
        for sprite in map_object_sprites(self.pack):
            note(sprite, 'A:map_object_s32_tail')
        if 'B1' in tier or tier in ('AB', 'ABC'):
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
                            note(value, f'B1:{table}.{field}')
        if tier in ('AB', 'ABC'):
            # Sprite IDs named by this repository's own data that the game
            # loads (res:// path in scripts/: cards, collections, growth ...).
            scripts_text = '\n'.join(p.read_text(encoding='utf-8', errors='replace') for p in (REPO / 'scripts').rglob('*.gd'))
            for path in sorted((REPO / 'data').rglob('*.json')):
                if 'res://' + path.relative_to(REPO).as_posix() not in scripts_text:
                    continue  # review/audit records the game never loads
                try:
                    data = json.loads(path.read_text(encoding='utf-8'))
                except (ValueError, UnicodeDecodeError):
                    continue
                for value in repo_sprite_values(data):
                    note(value, 'B2:repo_data:' + path.name)
        if tier == 'ABC':
            for row in table_rows(tables, 'NpcClass'):
                if row.get('TestNPC') is False and isinstance(row.get('Sprite'), int) and row['Sprite'] > 0:
                    note(row['Sprite'], 'C:NpcClass.Sprite')
        # A kept walk body brings its declared run body (SpriteRun; the
        # runtime reads it for the run role, current523_source_bank.gd).
        runs = {}
        for row in table_rows(tables, 'SpriteRun'):
            if isinstance(row.get('WalkSpriteID'), int) and isinstance(row.get('RunSpriteID'), int):
                runs.setdefault(row['WalkSpriteID'], set()).add(row['RunSpriteID'])
        for walk_sprite in list(tiers):
            for run_sprite in runs.get(walk_sprite, ()):
                note(run_sprite, tiers[walk_sprite].split(':')[0] + ':SpriteRun')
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
        owners = self.bank_owners = defaultdict(set)
        for sprite, why in sorted(tiers.items()):
            key = f'sprite:{sprite}'
            for record in actors.get(key, {}).values():
                self.keep('bank/' + record['path'], f'bank:{why}')
                owners['bank/' + record['path']].add(sprite)
                for raw in layer_members(record['path']):
                    self.keep('bank/' + raw, f'bank:{why}')
                    owners['bank/' + raw].add(sprite)
            for layer in statics.get(key, {}).get('layers', []):
                if layer.get('member') in members:
                    self.keep('bank/' + members[layer['member']]['path'], f'bank:static_picture:{why}')
                    owners['bank/' + members[layer['member']]['path']].add(sprite)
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
        # Tables the code reads that name an image by AssetView ID
        # (MasteryWeaponType.AssetID, ...).
        asset_columns = code_fields(r'"([A-Za-z]*(?:AssetID|AssetId|ImageID|ImageId|PortraitID|PortraitId))"')
        asset_rows = set()
        with zipfile.ZipFile(tables_path) as tables:
            for name in tables.namelist():
                if not name.startswith('content/') or name in REGISTRY_TABLES or not name.endswith('.json'):
                    continue
                try:
                    rows = json.loads(tables.read(name)).get('rows', [])
                except ValueError:
                    continue
                for row in rows:
                    if not isinstance(row, dict) or is_test(row):
                        continue
                    for column in asset_columns:
                        member = member_of(row.get(column)) if isinstance(row.get(column), int) else None
                        if member:
                            asset_rows.add(member['path'])
        repo_files = [str(p) for p in REPO.glob('scripts/**/*') if str(p).endswith(CODE_SUFFIXES)]
        repo_files += [str(p) for p in REPO.glob('data/**/*') if str(p).endswith(CODE_SUFFIXES)]
        repo_files += [str(p) for p in REPO.glob('scenes/**/*') if str(p).endswith(CODE_SUFFIXES)]
        repo_tokens = corpus(repo_files)
        pack_docs = [str(tables_path)] + [str(self.pack / p) for p in (
            'ui/original_ui.json', 'world_map/contract.json', 'world_links/manifest.json',
            'ui_icons/icon_pack/original_ui.json', 'ui_icons/complete_pack/original_ui.json')]
        pack_tokens = corpus(pack_docs)
        prefixes = {t for t in repo_tokens if len(t) >= 5 and t.endswith(b'_') and b'/' not in t}
        for member in manifest['members']:
            path, low = member['path'], member['path'].lower()
            relative = low.split('/', 1)[1] if '/' in low else low
            base = low.rsplit('/', 1)[-1]
            stem = base.rsplit('.', 1)[0]
            keys = (low.encode(), relative.encode(), relative.rsplit('.', 1)[0].encode(), base.encode(), stem.encode())
            # A literal prefix the code composes a name from ("Mastery_Weapon_" + type).
            prefixed = any(stem[:i + 1].encode() in prefixes for i, ch in enumerate(stem) if ch == '_')
            target = 'images/' + member['file']
            if path in consumer:
                self.keep(target, 'images:item_buff_spell_icon')
            elif path in icon_rows:
                self.keep(target, 'images:icon_table_row')
            elif path in asset_rows:
                self.keep(target, 'images:table_asset_id_column')
            elif any(k in repo_tokens for k in keys):
                self.keep(target, 'images:repository_literal')
            elif any(k in pack_tokens for k in keys):
                self.keep(target, 'images:pack_document_literal')
            elif prefixed:
                self.keep(target, 'images:repository_name_prefix')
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


# Cook job kind -> the consumer of its bundle file (cooked_actor_store.gd file_for).
# Tier label -> the cook job kinds (tools/cook/cook_actors.gd build_jobs)
# whose entries answer that use at runtime. Kinds, not consumers: a town body
# (idle only) and a field NPC body share the npc consumer and bundle file but
# not the entry (2026-12-09 phone gate: npc_17821.twca held only the town
# idle entry while the field body was requested).
COOKED_KIND = {'npc': {'npc'}, 'town': {'town'}, 'class': {'class'}, 'transform': {'transform'},
               'doll': {'doll'}, 'relic': {'relic'}, 'effect': {'effect'}}
CARD = {'transform', 'doll', 'relic'}
# Reference columns (tier B1/C) -> the job kinds that draw them. A column not
# listed (ground items, map objects, emblems, ...) has no cooked path.
COLUMN_KIND = {
    'PolymorphEntity.SpriteID': {'transform'}, 'EarthObjectClass.SpriteID': {'town'}, 'NpcClass.Sprite': {'npc'},
    'BuffCard.DisplaySpriteID': CARD, 'BuffCardByClass.DisplaySpriteID': CARD, 'NpcClassBuffCardMapping.DisplaySpriteID': CARD,
    'SpellClass.EffectSpriteID': {'effect'}, 'SpellClass.EffectExplosionSpriteID': {'effect'},
    'SpellClass.SuccessEffectSpriteID': {'effect'}, 'SpellClass.CasterEffectSpriteID': {'effect'},
    'SpellClass.FailEffectSpriteID': {'effect'}, 'SpellClass.CriticalEffectSpriteID': {'effect'},
    'SpellClass.HostileEffectSpriteID': {'effect'}, 'SpellClass.OnBuffRemovedEffectSpriteID': {'effect'},
    'InvokeOption.TargetEffectSpriteID': {'effect'}, 'InvokeOption.AttackerEffectSpriteID': {'effect'},
    'SpellMoveEffect.EffectSpriteID': {'effect'}, 'SpriteGroupData.SpriteID': {'effect'}, 'SpecialSprite.SpriteID': {'effect'},
    'WeaponType.CriticalEffectSpriteID': {'effect'}, 'SkipDamageMotionSprite.DamageEffectSpriteID': {'effect'},
}
# Repository data the game loads (tier B2) -> job kinds.
DATA_KIND = {'npc_classes.json': {'npc'}, 'cards.json': CARD, 'cards_patch523.json': CARD}


def label_kinds(label: str):
    """Cook job kinds a tier label's use goes through, or None (no cooked path)."""
    tier, _, rest = label.partition(':')
    if tier == 'A':
        return COOKED_KIND.get(rest)
    if tier in ('B1', 'C'):
        return COLUMN_KIND.get(rest)
    if tier == 'B2':
        return DATA_KIND.get(rest.split(':')[-1])
    return None


def phone_exclusions(usage: 'Usage', cooked_root: Path) -> dict:
    """Phone game pack (2026-12-09 decision): bank members whose every owner
    sprite is cooked-covered. A sprite is covered when every way the game
    uses it (each tier label) goes through a cook job kind whose jobs for that
    sprite all have their exact entry in the cooked pack (job_cooked, from
    usage_static_actors.gd --cooked: entry key and inputs, the runtime
    lookup). A map object, a ground item, a run body, a use without a cooked
    path or a job the cook skipped keeps its original members. The phone gate
    (required_miss 0, no new absent request) checks the result on the actual
    Main."""
    if not getattr(usage, 'job_cooked', None):
        raise ValueError('--platform phone needs --actors from usage_static_actors.gd run with --cooked=%s '
                         '(per-entry cooked flags)' % cooked_root)
    covered = set()
    for sprite, labels in usage.sprite_contexts.items():
        ok = bool(labels)
        for label in labels:
            kinds = label_kinds(label)
            if not kinds or not any(usage.job_cooked.get((k, sprite)) for k in kinds):
                ok = False
                break
        if ok:
            covered.add(sprite)
    excluded = {}
    for member, owner_sprites in usage.bank_owners.items():
        if owner_sprites and owner_sprites <= covered and member in usage.reasons:
            excluded[member] = 'phone:cooked_covered_sprite'
    return {'covered_sprites': len(covered), 'excluded': excluded}


def section_of(member: str) -> str:
    parts = member.split('/')
    if parts[0] in ('bank', 'ui_icons') and len(parts) > 2:
        return parts[0] + '/' + parts[1]
    return parts[0] if len(parts) > 1 else '(root)'


def build(pack: Path, actors: Path | None, tier: str, dynamic: Path | None,
          platform: str = 'common', cooked: Path | None = None) -> dict:
    usage = Usage(pack)
    tables_path = pack / 'tables/source.zip'
    with zipfile.ZipFile(tables_path) as tables:
        usage.whole()
        bank_counts = usage.bank(tables, actors, tier)
    usage.images(tables_path)
    usage.ui_icons()
    phone = None
    if platform == 'phone':
        if cooked is None:
            raise ValueError('--platform phone needs --cooked (the cooked pack the game pack carries)')
        phone = phone_exclusions(usage, cooked)
        for member, reason in phone['excluded'].items():
            del usage.reasons[member]
            usage.excluded[member] = reason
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
            'platform': platform, 'phone_cooked_covered_sprites': phone['covered_sprites'] if phone else None,
            'dynamic': bool(dynamic), 'members': members, 'member_list_sha256': listing,
            'reasons': usage.reasons, 'excluded': dict(sorted(usage.excluded.items())),
            'sections': {k: {**{f: v[f] for f in ('kept', 'kept_bytes', 'excluded', 'excluded_bytes')},
                             'reasons': dict(v['reasons']), 'exclusions': dict(v['exclusions'])}
                         for k, v in sorted(sections.items())}}


USED_SET_SCHEMA = 'twilight-pack-used-set-v1'


def write_used_set(pack: Path, result: dict, path: Path) -> None:
    """Builder input (tools/pack/build_game_pack.py --used-set): member_path is
    relative to the extracted pack root (= user://source523)."""
    descriptor = json.loads((pack / 'source523_pack.json').read_text())
    members = []
    for member in result['members']:
        digest = hashlib.sha256()
        with open(pack / member, 'rb') as handle:
            for chunk in iter(lambda: handle.read(8 << 20), b''):
                digest.update(chunk)
        members.append({'member_path': member, 'size': os.path.getsize(pack / member), 'sha256': digest.hexdigest(),
                        'sections': [section_of(member)], 'reasons': [result['reasons'][member]]})
    path.write_text(json.dumps({'schema': USED_SET_SCHEMA, 'source_pack_id': descriptor.get('pack_id'),
                                'bank_tier': result['bank_tier'], 'dynamic': result['dynamic'],
                                'member_list_sha256': result['member_list_sha256'],
                                'members': members}, ensure_ascii=False, sort_keys=True))
    print(f'PACK_USED_SET {USED_SET_SCHEMA} members={len(members)} bytes={sum(m["size"] for m in members)}')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--pack', type=Path, help='extracted pack directory (source523_pack.json at its root)')
    parser.add_argument('--actors', type=Path, help='output of tools/pack/usage_static_actors.gd')
    parser.add_argument('--bank-tier', choices=('A', 'AB1', 'AB', 'ABC'), default='ABC',
                        help='A game selection; B1 code-read table reference columns; B2 sprite IDs in loaded repository data; C every non-test NpcClass')
    parser.add_argument('--dynamic', type=Path, help='resolved tools/pack/usage_dynamic.py result to union')
    parser.add_argument('--platform', choices=('common', 'phone'), default='common',
                        help='phone: leave out bank members only cooked-covered sprites use (needs --cooked)')
    parser.add_argument('--cooked', type=Path, help='extracted cooked pack root (holds <FORMAT_TAG>/actors/)')
    parser.add_argument('--out', type=Path)
    parser.add_argument('--used-set', type=Path,
                        help='also write the pack builder input (schema %s): one record per kept member '
                             'with size and SHA-256' % USED_SET_SCHEMA)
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
    result = build(args.pack.resolve(), args.actors, args.bank_tier, args.dynamic, args.platform, args.cooked)
    args.out.write_text(json.dumps(result, ensure_ascii=False, sort_keys=True))
    if args.used_set:
        write_used_set(args.pack.resolve(), result, args.used_set)
    total_kept = sum(s['kept_bytes'] for s in result['sections'].values())
    total_excl = sum(s['excluded_bytes'] for s in result['sections'].values())
    for name, row in result['sections'].items():
        print(f"PACK_STATIC {name:24s} kept {row['kept']:7d} {row['kept_bytes']/1e6:10.1f} MB  excluded {row['excluded']:7d} {row['excluded_bytes']/1e6:10.1f} MB")
    print(f"PACK_STATIC total kept {len(result['members'])} {total_kept/1e9:.3f} GB excluded {len(result['excluded'])} {total_excl/1e9:.3f} GB "
          f"list_sha256={result['member_list_sha256']}")


if __name__ == '__main__':
    main()
