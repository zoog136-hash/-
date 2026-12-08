"""Synthetic-fixture tests for tools/ci_source523_pack.py (no original files)."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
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
        amembers = [(n, len(b)) for n, b in self.addon.items()]
        addon = pin({'schema': PACK.ADDON_SCHEMA, 'cumulative_version': 523, 'members': len(amembers),
                     'bytes': sum(s for _, s in amembers), 'member_listing_sha256': PACK.listing_sha(amembers),
                     'sections': {'ui': {'root': 'ui', 'manifest': 'ui/original_ui.json', 'manifest_sha256': 'c' * 64}}},
                    'addon_id')
        aindex = {'schema': PACK.PART_SCHEMA, 'pack_id': addon['addon_id'], 'part': 1, 'parts': 1, 'addon': True,
                  'members': [[n, s] for n, s in amembers]}
        with zipfile.ZipFile(self.zips / 'twilight523-addon-ui.zip', 'w') as z:
            z.writestr(PACK.PREFIX + PACK.PART_INDEX, json.dumps(aindex))
            z.writestr(PACK.PREFIX + PACK.ADDON_DESCRIPTOR, json.dumps(addon))
            for name, data in self.addon.items():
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


if __name__ == '__main__':
    unittest.main()
