import copy
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile

import published_startup as published
import startup_ota as ota
from build_startup_bakes import BUILD_SCHEMA, REQUIRED, write_archive


class PublishedStartupTests(unittest.TestCase):
    def setUp(self):
        workspace = TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        self.source = "a" * 64
        self.rows = {}
        entries = {}
        for name in sorted(REQUIRED | {"optional_fixture"}):
            payload = name.encode()
            path = self.root / name
            path.write_bytes(payload)
            row = {"key": "b" * 64, "sha256": ota.digest(payload), "bytes": len(payload)}
            self.rows[name] = row
            entries[name] = (row, path)
        self.archive = self.root / "twilight523-startup-01.zip"
        self.index = write_archive(self.archive, entries)
        self.raw = ota.encode({"schema": BUILD_SCHEMA, "source": self.source, "archives": [self.index]})

    def test_existing_archive_and_current_producer_keys(self):
        pin, indexes = published.published_archives(self.raw, self.root, "startup-523.1187")
        self.assertEqual(json.loads(pin)["archives"], [self.index])
        alternate = {name: {**row, "key": "c" * 64} for name, row in self.rows.items()}
        alternate["optional_fixture"]["sha256"] = "1" * 64
        proof = published.selection_proof(indexes, alternate)
        rows = proof[self.index["index_sha256"]]
        self.assertEqual(set(rows), REQUIRED)
        self.assertTrue(all(row["previous_key"] == "b" * 64 and row["key"] == "c" * 64 for row in rows.values()))
        alternate["native_item_templates"]["sha256"] = "d" * 64
        with self.assertRaisesRegex(ValueError, "important startup model differs"):
            published.selection_proof(indexes, alternate)

    def test_untrusted_location_and_equal_size_archive(self):
        with self.assertRaisesRegex(ValueError, "existing Twm"):
            published.published_archives(self.raw, self.root, "startup-523.1187/other.zip")
        data = bytearray(self.archive.read_bytes())
        data[-1] ^= 1
        self.archive.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            published.published_archives(self.raw, self.root, "startup-523.1187")

    def test_exact_apk_assets_and_final_overlay(self):
        base = {ota.BUILD_INFO: b'{"version_code":1190}', ota.SEED: self.raw, "scripts/runtime.gdc": b"old"}
        apk = self.root / "exact.apk"
        with ZipFile(apk, "x") as zipped:
            for name, value in base.items():
                zipped.writestr("assets/" + name, value)
        build = ota.Pack({name: (len(data), ota.digest(data)) for name, data in base.items()}, base)
        self.assertEqual(published.read_apk_receipt(apk, ota.sha256(apk), build), self.raw)
        with self.assertRaisesRegex(ValueError, "APK SHA-256"):
            published.read_apk_receipt(apk, "d" * 64, build)
        changed = copy.deepcopy(build)
        changed.members["scripts/runtime.gdc"] = (3, ota.digest(b"new"))
        with self.assertRaisesRegex(ValueError, "differs from the prepared APK"):
            published.read_apk_receipt(apk, ota.sha256(apk), changed)
        proof, pin = b"exact independent proof", b"exact released archives"
        final = copy.deepcopy(build)
        for name, value in ((ota.SEED, pin), (ota.PROOF, proof)):
            final.members[name] = len(value), ota.digest(value)
            final.metadata[name] = value
        published.verify_final(build, final, pin, proof)
        final.members["scripts/runtime.gdc"] = changed.members["scripts/runtime.gdc"]
        with self.assertRaisesRegex(ValueError, "differs from the tested runtime"):
            published.verify_final(build, final, pin, proof)
