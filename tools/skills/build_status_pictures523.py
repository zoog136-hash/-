#!/usr/bin/env python3
"""Which original debuffs a class skill's own spell tree puts on its target.

A skill row often carries no BuffClass itself: it runs child spells through
SpellBonus SpellClassID / NextSpellClassID or its SpellCompositionNode tree
(SpellNode type 201 casts ConditionValue). This walks that tree and writes the
BuffClass IDs whose BuffBonus rows name a StatusEffect with a sprite
(StatusEffectAttr 8 / 48), for scripts/skills/status_pictures523.gd. IDs only.

Some rows run a composition the tables do not list (SpellCompositionNode 1142 of
브레스 스턴 has no SpellNode row). Such a skill takes the debuff that carries its
own class tag and name ("[투사][디버프] 브레스 스턴"), marked by_name.

usage: build_status_pictures523.py <tables/source.zip> [--check]
"""
import collections
import hashlib
import json
import re
from pathlib import Path
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
BINDINGS = ROOT / 'data/skills/player_skills523_bindings.json'
ARCHIVED = ROOT / 'data/skills/archived_exact_rows523.json'
OUTPUT = ROOT / 'data/skills/status_pictures523.json'
CHILDREN = ('SpellClassID', 'NextSpellClassID')
CAST_NODE = 201
# StatusEffectAttrType: 8 the state's own picture, 48 an aura, 193 and 232 one
# sprite each; 213 and 261 name a SpriteGroup. A body aura holds 8 frames, and the
# pictures of a group are the following parts of one longer turn, by Order.
SPRITE_KINDS = (8, 48, 193, 232)
GROUP_KINDS = (213, 261)
# The groups whose pictures were seen to follow each other: from the last frame of
# one to the first of the next is no more than an ordinary step, while the same
# frame of two pictures differs clearly more (263: one shared layer in all three;
# 392: equal pictures; 251 아이스 런처: its walking frames, less their travel).
# Not seen, so left out: 113 데스 레이븐, 123 패러독스, 402 하울 with
# 버서커(라이징), 424 저지먼트(디바인).
FOLLOWING_GROUPS = (103, 133, 162, 178, 191, 201, 211, 221, 241, 251, 263, 273, 284, 302, 342, 352, 362, 372, 392, 414)
# 총사's rebuilt 매지컬 샷 puts the same debuffs on under these skill IDs.
SAME_AS = {'m523:spell:17504': 'lmref_964e41aa9b3083bc', 'm523:spell:17274': 'lmref_050018bd28f1dfd0',
           'm523:spell:17494': 'lmref_ad190c228820dd8a'}
DEPTH = 3


# Self buffs of skills whose own rows reach no picture, taken by class and name.
# Only those the game runs as the buff itself: 버서커 and 버닝 하트 (their 발동),
# 인카네이션 (ON), 매직 마스터(에이션트). A shield or a chance state inside another
# skill (썬더 프로텍션(미스틱), 어쌔신, 엘븐 윙 슈즈, 페어리) is not that skill's buff.
OWN_BY_NAME = {'lmref_9973a84da80d79d9': 89692, 'lmref_02dd37d3e2147f06': 71912, 'lmref_991edc118ba88506': 89232,
               'lmref_539c3d4a2aa43d19': 74442, 'lmref_f42492e2a984beec': 83041}


def build(archive: Path) -> dict:
    z = zipfile.ZipFile(archive)
    rows = lambda name: json.loads(z.read(f'content/{name}.json'))['rows']
    bonus = {r['ID']: r for r in rows('Bonus')}
    kind = {r['ID']: r['Name'] for r in rows('BonusType')}
    spells = {r['ID']: r for r in rows('SpellClass')}
    buffs = {r['ID']: r for r in rows('BuffClass')}
    pictured = collections.defaultdict(list)
    grouped = collections.defaultdict(list)
    for r in sorted(rows('SpriteGroupData'), key=lambda r: (r['SpriteGroupID'], r['Order'])):
        grouped[r['SpriteGroupID']].append(r['SpriteID'])
    for r in rows('StatusEffectAttr'):
        if r['StatusEffectAttrType'] in GROUP_KINDS and not r['GenderID']:
            parts = grouped[int(r['Value'])]
            if len(parts) == 1 or int(r['Value']) in FOLLOWING_GROUPS:
                pictured[r['StatusEffectID']].append([r['ID'], r['StatusEffectAttrType'], *parts])
        if r['StatusEffectAttrType'] in SPRITE_KINDS and not r['GenderID'] and int(r['Value']) > 0:
            pictured[r['StatusEffectID']].append([r['ID'], r['StatusEffectAttrType'], int(r['Value'])])
    states = collections.defaultdict(set)
    flags = collections.defaultdict(set)
    for link in rows('BuffBonus'):
        value = bonus.get(link['BonusID'])
        if value and value['Value']:
            flags[link['BuffClassID']].add(kind[value['BonusTypeID']])
        if value and kind[value['BonusTypeID']] == 'StatusEffectID' and value['Value'] in pictured:
            states[link['BuffClassID']].add(value['Value'])
    of_spell = collections.defaultdict(list)
    for link in rows('SpellBonus'):
        value = bonus.get(link['BonusID'])
        if value and not link['MinSpellLevel']:
            of_spell[link['SpellClassID']].append((kind[value['BonusTypeID']], value['Value']))
    nodes = {r['ID']: r for r in rows('SpellNode')}
    below = collections.defaultdict(list)
    for node in nodes.values():
        below[node['ParentID']].append(node['ID'])

    def node_casts(root: int) -> list:
        found, seen, queue = [], set(), [root]
        while queue:
            at = queue.pop(0)
            if at in seen or at not in nodes:
                continue
            seen.add(at)
            node = nodes[at]
            if node['SpellNodeTypeID'] == CAST_NODE and node['ConditionValue'] in spells:
                found.append(node['ConditionValue'])
            queue += [node['TrueNodeID'], node['FalseNodeID']] + below[at]
        return found

    def walk(spell: int, good: bool = False) -> list:
        result, seen, level = [], {spell}, [spell]
        for _ in range(DEPTH):
            following = []
            for at in level:
                for name, value in of_spell[at]:
                    if name == 'BuffClassID' and value in buffs and bool(buffs[value]['IsGood']) == good and states[value] and value not in result:
                        result.append(value)
                children = [v for n, v in of_spell[at] if n in CHILDREN] + node_casts(spells[at].get('SpellCompositionNode') or 0)
                for child in children:
                    if child in spells and child not in seen and spells[child]['TestSpell'] is False:
                        seen.add(child)
                        following.append(child)
            level = following
        return result

    def control(buff: int) -> str:
        own = flags[buff]
        if 'CannotMoveRequest' in own:
            return 'fear'
        if 'Stunned' in own or {'CannotMove', 'CannotCastSpell'} <= own:
            return 'stun'
        if 'CannotMove' in own:
            return 'hold'
        if 'CannotCastSpell' in own:
            return 'silence'
        return 'slow' if 'MoveSpeedDecrease' in own else ''

    def plain(name: str) -> tuple:
        tags = re.findall(r'\[([^\]]+)\]', name)
        return tags[:1], re.sub(r'_stun$', '', re.sub(r'\[[^\]]+\]|#.*', '', name).strip())

    named = collections.defaultdict(list)
    for key, buff in buffs.items():
        if states[key] and not buff['IsGood']:
            named[str(plain(str(buff['Name'])))].append(key)

    skills = {}
    auras = {}
    bound = json.loads(ARCHIVED.read_text())['skills'] | json.loads(BINDINGS.read_text())['skills']
    for key, value in sorted(bound.items()):
        spell = int(value.get('spell_id') or 0)
        found = walk(spell) if spell in spells else []
        entry = {'spell_id': spell, 'buffs': [{'id': buff, 'kind': control(buff)} for buff in found]}
        if not found and spell in spells:
            entry['buffs'] = [{'id': buff, 'kind': control(buff)} for buff in named[str(plain(spells[spell]['Name']))][:2]]
            entry['by_name'] = True
        base = [v for n, v in of_spell[spell] if n == 'RequiredSpellClassID']
        if base:
            entry['requires'] = base[0]  # a learned upgrade shows its own picture
        if entry['buffs']:
            skills[key] = entry
        own = [OWN_BY_NAME[key]] if key in OWN_BY_NAME else walk(spell, True) if spell in spells else []
        if own:
            auras[key] = {'spell_id': spell, 'buffs': own} | ({'requires': base[0]} if base else {})
    for key, same in SAME_AS.items():
        if same in skills:
            skills[key] = skills[same] | {'spell_id': int(key.split(':')[-1])}
    # Every BuffClass with a picture, so that showing one in a fight reads no table.
    return {'schema': 1, 'source_sha256': hashlib.sha256(archive.read_bytes()).hexdigest(), 'skills': skills,
            'auras': auras,
            'buffs': {str(key): sorted(states[key]) for key in sorted(states) if states[key]},
            # States of one group never stand together: the highest priority shows.
            'groups': [[r['StatusEffectID'], r['GroupID'], r['Priority']] for r in rows('StatusEffectGroupLink')],
            'statuses': {str(key): pictured[key] for key in sorted(pictured)}}


def dump(value: dict) -> str:
    """One line per entry: a changed row is a changed line."""
    parts = []
    for name, entries in value.items():
        if isinstance(entries, dict):
            lines = ',\n'.join(f'\t\t{json.dumps(key)}: {json.dumps(entry)}' for key, entry in entries.items())
            parts.append(f'\t{json.dumps(name)}: {{\n{lines}\n\t}}')
        else:
            parts.append(f'\t{json.dumps(name)}: {json.dumps(entries)}')
    return '{\n' + ',\n'.join(parts) + '\n}\n'


def main() -> None:
    text = dump(build(Path(sys.argv[1])))
    if '--check' in sys.argv:
        if OUTPUT.read_text() != text:
            raise SystemExit('status_pictures523.json differs from the original rows')
    else:
        OUTPUT.write_text(text)
    print('STATUS_PICTURES523', len(json.loads(text)['skills']), 'skills')


if __name__ == '__main__':
    main()
