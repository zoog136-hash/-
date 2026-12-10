#!/usr/bin/env python3
"""Unit tests of the pack usage tools (tools/pack/*.py) on synthetic fixtures.

No pack bytes: the fixture pack is a few hand-made files in a temp folder.
"""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools' / 'pack'))

import log_signals  # noqa: E402
import missing_gate  # noqa: E402
import trace_members  # noqa: E402
import usage_dynamic  # noqa: E402
import usage_static  # noqa: E402


class TraceMembersTest(unittest.TestCase):
    def test_touched_absent_and_written(self):
        with tempfile.TemporaryDirectory() as tmp:
            pack = Path(tmp) / 'pack'
            (pack / 'bank' / 'raw').mkdir(parents=True)
            (pack / 'bank' / 'raw' / 'a.sp2').write_bytes(b'x')
            (pack / 'ui').mkdir()
            (pack / 'ui' / '한글.png').write_bytes(b'x')
            korean = ''.join('\\%o' % b for b in '한글'.encode())
            trace = Path(tmp) / 't.strace'
            trace.write_text('\n'.join([
                f'101 openat(AT_FDCWD, "{pack}/bank/raw/a.sp2", O_RDONLY|O_CLOEXEC) = 5',
                f'101 newfstatat(AT_FDCWD, "{pack}/bank/raw/missing.sp2", 0x7ff, 0) = -1 ENOENT (No such file or directory)',
                f'102 openat(AT_FDCWD, "{pack}/ui/{korean}.png", O_RDONLY <unfinished ...>',
                '102 <... openat resumed>) = 7',
                f'103 openat(AT_FDCWD, "{pack}/written.json", O_WRONLY|O_CREAT|O_TRUNC, 0644) = 8',
                f'103 openat(AT_FDCWD, "{tmp}/elsewhere", O_RDONLY) = 9',
                f'103 stat("{pack}/bank", {{st_mode=S_IFDIR}}) = 0',
            ]) + '\n')
            result = trace_members.analyse([trace], {'pack': str(pack)})['pack']
            self.assertEqual(set(result['touched']), {'bank/raw/a.sp2', 'ui/한글.png'})
            self.assertEqual(set(result['absent']), {'bank/raw/missing.sp2'})
            self.assertEqual(set(result['written']), {'written.json'})


class UsageDynamicTest(unittest.TestCase):
    def test_merge_hash_and_resolve(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            pack = tmp / 'pack'
            (pack / 'maps').mkdir(parents=True)
            (pack / 'maps' / 'm.s32').write_bytes(b'x')
            runs = tmp / 'runs'
            runs.mkdir()
            (runs / '1.json').write_text(json.dumps({'pack': {'touched': {'maps/m.s32': 3}, 'absent': {'gone': 1}}}))
            (runs / '2.json').write_text(json.dumps({'pack': {'touched': {'maps/m.s32': 1}, 'absent': {}}}))
            merged = usage_dynamic.merge([runs], True)
            self.assertEqual(merged['runs'], 2)
            key = usage_dynamic.path_hash('maps/m.s32')
            self.assertEqual(merged['roots']['pack']['touched'], {key: 2})
            self.assertNotIn('maps/m.s32', json.dumps(merged))
            # A hashed merge merges again without double hashing.
            (tmp / 'm.json').write_text(json.dumps(merged))
            again = usage_dynamic.merge([tmp / 'm.json', runs / '1.json'], True)
            self.assertEqual(again['roots']['pack']['touched'], {key: 3})
            resolved = usage_dynamic.resolve(merged, {'pack': str(pack)})
            self.assertEqual(resolved['roots']['pack']['touched'], {'maps/m.s32': 2})
            self.assertEqual(resolved['unresolved']['pack'], {'touched': 0, 'absent': 1})


class GateTest(unittest.TestCase):
    def write(self, folder: Path, absent, signals, rows, completed=10):
        folder.mkdir(parents=True)
        (folder / 'pack-usage-union.json').write_text(json.dumps(
            {'hashed': True, 'runs': 1, 'roots': {'pack': {'touched': {}, 'absent': {a: 1 for a in absent}}}}))
        (folder / 'log-signals.json').write_text(json.dumps({'signals': signals}))
        (folder / 'pack-run-summary.json').write_text(json.dumps({'planned': 10, 'completed': completed, 'rows': rows}))

    def test_pass_and_each_regression(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            self.write(tmp / 'base', ['h1'], {'x missing': 2}, [{'kind': 'skipped', 'check': 'a'}])
            self.write(tmp / 'same', ['h1'], {'x missing': 2}, [{'kind': 'skipped', 'check': 'a'}])
            self.assertEqual(missing_gate.gate(tmp / 'base', tmp / 'same', None, None), [])
            self.write(tmp / 'bad', ['h1', 'h2'], {'x missing': 3, 'new fallback': 1},
                       [{'kind': 'fail', 'check': 'b'}], completed=9)
            problems = missing_gate.gate(tmp / 'base', tmp / 'bad', None, None)
            text = '\n'.join(problems)
            self.assertIn('(a) pack: 1 pack paths requested and absent', text)
            self.assertIn('x missing', text)
            self.assertIn('new fallback', text)
            self.assertIn('(c) fail: b', text)
            self.assertIn('(c) incomplete', text)

    def test_tables_compared(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            row = {'native_item_definitions': 18638, 'catalog_items': 21828, 'full_item_catalog': False,
                   'tables_sha256': 'd5', 'table_copies_same_bytes': {'a': True}}
            for name, value in (('base', row), ('good', row), ('bad', {**row, 'catalog_items': 1, 'table_copies_same_bytes': {'a': False}})):
                self.write(tmp / name, [], {}, [])
                (tmp / name / 'scenario.log').write_text('USAGE_SCENARIO tables ' + json.dumps(value) + '\n')
            self.assertEqual(missing_gate.gate(tmp / 'base', tmp / 'good', None, None), [])
            text = '\n'.join(missing_gate.gate(tmp / 'base', tmp / 'bad', None, None))
            self.assertIn('tables copies differ', text)
            self.assertIn('tables catalog_items: 21828 -> 1', text)


class LogSignalsTest(unittest.TestCase):
    def test_normalised_and_telemetry_skipped(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / 'run.log'
            log.write_text('BOOT_PROGRESS ev=cache result=miss reason=missing\n'
                           'ERROR: missing member user://source523/bank/raw/Sprite/12-0.sp2 (3)\n'
                           'ERROR: missing member user://source523/bank/raw/Sprite/99-0.sp2 (7)\n'
                           'all good\n')
            result = log_signals.scan([log])
            self.assertEqual(result['lines'], 2)
            self.assertEqual(len(result['signals']), 1)
            self.assertNotIn('12-0', json.dumps(result))


class PhoneBasisTest(unittest.TestCase):
    def test_label_kinds(self):
        self.assertEqual(usage_static.label_kinds('A:town'), {'town'})
        self.assertEqual(usage_static.label_kinds('A:npc'), {'npc'})
        self.assertEqual(usage_static.label_kinds('C:NpcClass.Sprite'), {'npc'})
        self.assertEqual(usage_static.label_kinds('B1:EarthObjectClass.SpriteID'), {'town'})
        self.assertEqual(usage_static.label_kinds('B1:PolymorphEntity.SpriteID'), {'transform'})
        self.assertEqual(usage_static.label_kinds('B1:SpellClass.EffectSpriteID'), {'effect'})
        self.assertEqual(usage_static.label_kinds('B2:repo_data:cards.json'), {'transform', 'doll', 'relic'})
        self.assertIsNone(usage_static.label_kinds('A:map_object_s32_tail'))
        self.assertIsNone(usage_static.label_kinds('B1:ItemClass.SpriteID'))
        self.assertIsNone(usage_static.label_kinds('A:SpriteRun'))

    def _usage(self, tmp, jobs):
        usage = usage_static.Usage(Path(tmp))
        usage.job_cooked = jobs
        return usage

    def test_only_members_of_covered_sprites_leave(self):
        with tempfile.TemporaryDirectory() as tmp:
            usage = self._usage(tmp, {('npc', 10): True, ('npc', 20): True, ('npc', 30): False})
            usage.sprite_contexts = {10: {'A:npc', 'C:NpcClass.Sprite'}, 20: {'A:npc', 'A:map_object_s32_tail'}, 30: {'A:npc'}}
            usage.bank_owners = {'bank/raw/a': {10}, 'bank/raw/shared': {10, 20}, 'bank/raw/c': {30}}
            usage.reasons = {m: 'bank:A:npc' for m in usage.bank_owners}
            result = usage_static.phone_exclusions(usage, Path(tmp))
            self.assertEqual(result['covered_sprites'], 1)
            self.assertEqual(set(result['excluded']), {'bank/raw/a'})

    def test_town_entry_does_not_cover_a_field_body(self):
        # 2026-12-09: npc_17821.twca held only the town idle entry; the field
        # NPC body (NpcClass.Sprite) had no cooked entry, its raw must stay.
        with tempfile.TemporaryDirectory() as tmp:
            usage = self._usage(tmp, {('town', 17821): True})
            usage.sprite_contexts = {17821: {'A:town', 'C:NpcClass.Sprite'}}
            usage.bank_owners = {'bank/raw/b': {17821}}
            usage.reasons = {'bank/raw/b': 'bank:A:town'}
            self.assertEqual(usage_static.phone_exclusions(usage, Path(tmp))['excluded'], {})
            usage.job_cooked[('npc', 17821)] = True
            self.assertEqual(set(usage_static.phone_exclusions(usage, Path(tmp))['excluded']), {'bank/raw/b'})

    def test_keep_clears_an_earlier_exclusion(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / 'bank').mkdir()
            (Path(tmp) / 'bank' / 'x').write_bytes(b'1')
            usage = usage_static.Usage(Path(tmp))
            usage.excluded['bank/x'] = 'phone:cooked_covered_sprite'
            usage.keep('bank/x', 'dynamic:touched_by_traced_run')
            self.assertIn('bank/x', usage.reasons)
            self.assertNotIn('bank/x', usage.excluded)

    def test_phone_basis_needs_entry_flags(self):
        with tempfile.TemporaryDirectory() as tmp:
            usage = self._usage(tmp, {})
            usage.sprite_contexts = {}
            usage.bank_owners = {}
            with self.assertRaises(ValueError):
                usage_static.phone_exclusions(usage, Path(tmp))


class StaticCheckTest(unittest.TestCase):
    def test_check_mode(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / 'pack' / 'a').mkdir(parents=True)
            (tmp / 'pack' / 'a' / 'x').write_bytes(b'1')
            (tmp / 'list.json').write_text(json.dumps({'members': ['a/x']}))
            tool = str(ROOT / 'tools' / 'pack' / 'usage_static.py')
            ok = subprocess.run([sys.executable, tool, '--check', str(tmp / 'pack'), '--list', str(tmp / 'list.json')])
            self.assertEqual(ok.returncode, 0)
            (tmp / 'list.json').write_text(json.dumps({'members': ['a/x', 'a/y']}))
            bad = subprocess.run([sys.executable, tool, '--check', str(tmp / 'pack'), '--list', str(tmp / 'list.json')],
                                 capture_output=True, text=True)
            self.assertEqual(bad.returncode, 1)
            self.assertIn('missing=1', bad.stdout)


if __name__ == '__main__':
    unittest.main()
