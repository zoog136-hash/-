"""Synthetic seeds for tools/boot/build_startup_delta.py (no original files)."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location('delta', Path(__file__).parents[1] / 'tools/boot/build_startup_delta.py')
DELTA = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(DELTA)
SOURCE = 'ab' * 32


def key(text):
    return hashlib.sha256(text.encode()).hexdigest()


class StartupDeltaTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.tmp = Path(self.temporary.name)
        self.big = bytes(range(256)) * 5000  # more than one chunk
        self.first = {'a': (b'one', 'k1'), 'b': (self.big, 'k1'), 'c': (b'old', 'k1'), 'z': (b'dropped', 'k1')}
        # a: only its key; c: other bytes; d: new; z: gone.
        self.second = {'a': (b'one', 'k2'), 'b': (self.big, 'k1'), 'c': (self.big[::-1], 'k2'), 'd': (b'new', 'k1')}

    def tearDown(self):
        self.temporary.cleanup()

    def seed(self, label, files, source=SOURCE, groups=1):
        folder, loose = self.tmp / label, self.tmp / (label + '-loose')
        folder.mkdir(), loose.mkdir()
        entries = {}
        for name, (data, producer) in files.items():
            (loose / name).write_bytes(data)
            entries[name] = ({'key': key(producer + name), 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}, loose / name)
        names, rows = sorted(entries), []
        for number in range(groups):
            part = {n: entries[n] for n in names[number::groups]}
            rows.append(DELTA.seeds.write_archive(folder / f'twilight523-startup-{number + 1:02d}.zip', part))
        (folder / DELTA.PIN).write_text(json.dumps({'schema': DELTA.seeds.BUILD_SCHEMA, 'source': source, 'archives': rows}))
        return folder

    def test_keeps_the_base_and_adds_only_changes(self):
        base, new = self.seed('base', self.first, groups=2), self.seed('new', self.second)
        out = self.tmp / 'out'
        report = DELTA.build(base, new, out)
        self.assertEqual((report['changed'], report['key_only'], report['gone']), (['c', 'd'], ['a'], ['z']))
        self.assertEqual(report['change_archives'], ['twilight523-startup-03.zip'])
        self.assertFalse(report['new_base_advised'])
        for number in (1, 2):
            name = f'twilight523-startup-{number:02d}.zip'
            self.assertEqual((out / name).read_bytes(), (base / name).read_bytes())
        pin, shards = DELTA.read_seed(out)
        self.assertEqual(pin['archives'][:2], json.loads((base / DELTA.PIN).read_text())['archives'])
        self.assertEqual(sorted(shards[2][2]), ['c', 'd'])
        self.assertEqual(shards[2][2]['c']['key'], key('k2c'))
        # The changed bytes themselves are the new seed's.
        loose = self.tmp / 'check'
        loose.mkdir()
        self.assertEqual({n: p.read_bytes() for n, (_, p) in DELTA.extract(shards[2:], {'c', 'd'}, loose).items()},
                         {'c': self.big[::-1], 'd': b'new'})

    def test_always_against_the_base(self):
        # A second round compares with the base again, not with the first change archive.
        base, new = self.seed('base', self.first), self.seed('new', self.second)
        third = {**self.second, 'd': (b'newer', 'k3')}
        DELTA.build(base, new, self.tmp / 'one')
        report = DELTA.build(base, self.seed('third', third), self.tmp / 'two')
        self.assertEqual((report['changed'], len(report['change_indexes'])), (['c', 'd'], 1))

    def test_refusals(self):
        base, new = self.seed('base', self.first), self.seed('new', self.second)
        with self.assertRaisesRegex(ValueError, 'different originals'):
            DELTA.build(base, self.seed('other', self.second, source='cd' * 32), self.tmp / 'x1')
        with self.assertRaisesRegex(ValueError, 'nothing changed'):
            DELTA.build(base, self.seed('keys', {k: (v[0], 'k9') for k, v in self.first.items()}), self.tmp / 'x2')
        path = base / 'twilight523-startup-01.zip'
        data = bytearray(path.read_bytes())
        data[len(data) // 2] ^= 1
        path.write_bytes(data)
        with self.assertRaisesRegex(ValueError, 'SHA-256 differs'):
            DELTA.build(base, new, self.tmp / 'x3')
        self.assertFalse(any((self.tmp / f'x{n}').exists() for n in (1, 2, 3)))


if __name__ == '__main__':
    unittest.main()
