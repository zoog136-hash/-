"""Synthetic-fixture tests for tools/ci_source523_pack.py (no original files)."""
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import types
import unittest
from unittest import mock
import zipfile

SPEC = importlib.util.spec_from_file_location('pack', Path(__file__).parents[1] / 'tools/ci_source523_pack.py')
PACK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PACK)


def pin(data: dict, key: str) -> dict:
    data[key] = hashlib.sha256(json.dumps(data, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
    return data


class Fixture:
    def __init__(self, root: Path):
        self.zips = root / 'zips'
        self.zips.mkdir()
        self.parts = [{'bank/manifest.json': b'{}', 'images/a.png': b'png-a'},
                      {'images/b.png': b'png-bb', 'tables/source.zip': b'zip'}]
        self.addon = {'ui/original_ui.json': b'{"ui":1}'}

    def descriptor(self, members):
        d = {'schema': PACK.PACK_SCHEMA, 'cumulative_version': 523, 'tables': {'path': 'tables/source.zip', 'sha256': 'x'},
             'bank': {'root': 'bank', 'manifest': 'bank/manifest.json', 'manifest_sha256': 'b' * 64},
             'members': len(members), 'bytes': sum(s for _, s in members), 'parts': len(self.parts),
             'member_listing_sha256': PACK.listing_sha(members)}
        return pin(d, 'pack_id')

    def write(self, mutate=None):
        members = [(n, len(b)) for part in self.parts for n, b in part.items()]
        descriptor = self.descriptor(members)
        for number, part in enumerate(self.parts, 1):
            index = {'schema': PACK.PART_SCHEMA, 'pack_id': descriptor['pack_id'], 'part': number,
                     'parts': len(self.parts), 'members': [[n, len(b)] for n, b in part.items()]}
            files = {PACK.PART_INDEX: json.dumps(index).encode()}
            if number == 1:
                files[PACK.DESCRIPTOR] = json.dumps(descriptor).encode()
            files.update(part)
            if mutate:
                files = mutate(number, files)
            with zipfile.ZipFile(self.zips / f'twilight523-resources-{number}of{len(self.parts)}.zip', 'w') as z:
                for name, data in files.items():
                    z.writestr(PACK.PREFIX + name, data)
        self.write_addon('twilight523-addon-ui.zip', self.addon)

    def write_addon(self, file_name, members_bytes, section='ui'):
        amembers = [(n, len(b)) for n, b in members_bytes.items()]
        addon = pin({'schema': PACK.ADDON_SCHEMA, 'cumulative_version': 523, 'members': len(amembers),
                     'bytes': sum(s for _, s in amembers), 'member_listing_sha256': PACK.listing_sha(amembers),
                     'sections': {section: {'root': section, 'manifest': next(iter(members_bytes)), 'manifest_sha256': 'c' * 64}}},
                    'addon_id')
        aindex = {'schema': PACK.PART_SCHEMA, 'pack_id': addon['addon_id'], 'part': 1, 'parts': 1, 'addon': True,
                  'members': [[n, s] for n, s in amembers]}
        with zipfile.ZipFile(self.zips / file_name, 'w') as z:
            z.writestr(PACK.PREFIX + PACK.PART_INDEX, json.dumps(aindex))
            z.writestr(PACK.PREFIX + PACK.ADDON_DESCRIPTOR, json.dumps(addon))
            for name, data in members_bytes.items():
                z.writestr(PACK.PREFIX + name, data)

class Source523PackPrepareTest(unittest.TestCase):
    def test_extracts_complete_pack_and_merges_addons(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = Fixture(Path(d))
            fixture.write()
            out = Path(d) / 'pack'
            report = PACK.prepare(fixture.zips, out)
            self.assertEqual((report['parts'], report['members']), (2, 4))
            self.assertEqual((out / 'images/b.png').read_bytes(), b'png-bb')
            self.assertTrue((out / PACK.DESCRIPTOR).is_file())
            self.assertEqual(json.loads((out / PACK.ADDONS).read_text())['ui']['manifest_sha256'], 'c' * 64)
            self.assertEqual((out / 'ui/original_ui.json').read_bytes(), b'{"ui":1}')
            self.assertEqual(list(fixture.zips.iterdir()), [])

    def test_rejects_missing_part_truncated_extra_and_unsafe_members(self):
        cases = {
            'missing part': lambda f: (f.zips / 'twilight523-resources-2of2.zip').unlink(),
            'truncated member': lambda f: f.write(lambda n, files: {**files, 'images/a.png': b'png'} if n == 1 else files),
            'unlisted member': lambda f: f.write(lambda n, files: {**files, 'extra.bin': b'x'} if n == 2 else files),
            'unsafe path': lambda f: f.write(lambda n, files: {**files, '../escape': b'x'} if n == 2 else files),
            'stray file': lambda f: (f.zips / 'notes.txt').write_text('x'),
        }
        for label, damage in cases.items():
            with self.subTest(label), tempfile.TemporaryDirectory() as d:
                fixture = Fixture(Path(d))
                fixture.write()
                damage(fixture)
                with self.assertRaises((PACK.PackError, KeyError)):
                    PACK.prepare(fixture.zips, Path(d) / 'pack')

    def test_rejects_listing_that_does_not_match_descriptor(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = Fixture(Path(d))
            original = fixture.descriptor
            fixture.descriptor = lambda members: original(members[:-1])
            fixture.write()
            with self.assertRaises(PACK.PackError):
                PACK.prepare(fixture.zips, Path(d) / 'pack')


class Source523AddonListTest(unittest.TestCase):
    # The release keeps two editions of the UI add-on (ui49 and ui50); only
    # the listed one may be installed, and overlaps still fail closed.
    def fixture(self, d):
        fixture = Fixture(Path(d))
        fixture.write()
        fixture.write_addon('twilight523-addon-ui50.zip', {'ui/original_ui.json': b'{"ui":50}'})
        fixture.write_addon('twilight523-addon-world-links.zip', {'links/world.json': b'[]'}, 'links')
        return fixture

    def test_installs_only_listed_addons(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = self.fixture(d)
            (fixture.zips / 'twilight523-addon-ui.zip').unlink()  # the workflow downloads only listed ones
            out = Path(d) / 'pack'
            report = PACK.prepare(fixture.zips, out, ['twilight523-addon-ui50.zip', 'twilight523-addon-world-links.zip'])
            self.assertEqual(len(report['addons']), 2)
            self.assertEqual((out / 'ui/original_ui.json').read_bytes(), b'{"ui":50}')

    def test_rejects_unlisted_and_missing_addons(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = self.fixture(d)
            with self.assertRaisesRegex(PACK.PackError, r'twilight523-addon-ui\.zip: add-on not in'):
                PACK.prepare(fixture.zips, Path(d) / 'pack', ['twilight523-addon-ui50.zip', 'twilight523-addon-world-links.zip'])
        with tempfile.TemporaryDirectory() as d:
            fixture = self.fixture(d)
            with self.assertRaisesRegex(PACK.PackError, 'missing from the release: twilight523-addon-equipment-smelt.zip'):
                PACK.prepare(fixture.zips, Path(d) / 'pack', ['twilight523-addon-ui.zip', 'twilight523-addon-ui50.zip',
                             'twilight523-addon-world-links.zip', 'twilight523-addon-equipment-smelt.zip'])

    def test_overlap_names_both_zips_but_no_member(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = self.fixture(d)
            with self.assertRaises(PACK.PackError) as caught:
                PACK.prepare(fixture.zips, Path(d) / 'pack', ['twilight523-addon-ui.zip', 'twilight523-addon-ui50.zip',
                             'twilight523-addon-world-links.zip'])
            message = str(caught.exception)
            self.assertEqual(message, 'twilight523-addon-ui50.zip: 1 of 1 files overlap files installed by twilight523-addon-ui.zip')
            self.assertNotIn('original_ui', message)

    def test_overlap_with_resource_pack_is_named(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = Fixture(Path(d))
            fixture.write()
            fixture.write_addon('twilight523-addon-world-links.zip', {'images/a.png': b'x'}, 'links')
            with self.assertRaisesRegex(PACK.PackError, 'installed by the resource pack'):
                PACK.prepare(fixture.zips, Path(d) / 'pack', ['twilight523-addon-ui.zip', 'twilight523-addon-world-links.zip'])

    def test_committed_list_matches_game_pack_build(self):
        self.assertEqual(PACK.load_addon_list(), ['twilight523-addon-ui52.zip', 'twilight523-addon-world-links.zip',
                                                  'twilight523-addon-equipment-smelt.zip'])


class Source523DecodedSceneTest(unittest.TestCase):
    OUT = 'ui_icons/extra_scenes/UI/A.json'

    def run_with(self, raw_sha, blockers=()):
        class Reader:
            def __init__(self, data):
                self.data = data

            def parse(self):
                return {'nodeTree': len(self.data), '_decode_blockers': list(blockers)}

        with tempfile.TemporaryDirectory() as d, \
                mock.patch.dict(sys.modules, {'read_source_csb': types.SimpleNamespace(Reader=Reader)}):
            fixture = Fixture(Path(d))
            fixture.write()
            out = Path(d) / 'pack'
            report = PACK.prepare(fixture.zips, out, None, {self.OUT: ['images/a.png', raw_sha]})
            return report['decoded_scenes'], json.loads((out / self.OUT).read_text())

    def test_decodes_the_listed_original_only(self):
        good = hashlib.sha256(b'png-a').hexdigest()
        self.assertEqual(self.run_with(good), (1, {'nodeTree': 5, '_decode_blockers': []}))
        for label, args in {'other bytes than the list': ('0' * 64,), 'unknown field': (good, ['unknown field'])}.items():
            with self.subTest(label), self.assertRaisesRegex(ValueError, label):
                self.run_with(*args)

    def test_newest_list_holds_every_earlier_scene(self):
        # numeric order: a13 is newer than a9
        newest = PACK.load_scene_list()
        lists = [p for p in PACK.PACK_TOOLS.iterdir() if PACK.MEMBER_LIST.match(p.name)]
        self.assertTrue(lists)
        for path in lists:
            scenes = json.loads(path.read_text()).get('decoded_scenes') or {}
            self.assertEqual({k: newest.get(k) for k in scenes}, scenes, path.name)


if __name__ == '__main__':
    unittest.main()
