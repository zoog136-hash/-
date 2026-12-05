import copy
import json
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import published_startup as published
import replay_published_startup as replay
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


    def test_built_in_approval_preserves_exact_producers(self):
        producers = {ota.BUILD_INFO: b"build stamp", "scripts/item.gdc": b"original", "data/table.bin": b"table"}
        pin, proof = self.raw, b"approved proof"
        update = ota.Pack({name: (len(data), ota.digest(data)) for name, data in producers.items()}, {})
        base = {**producers, ota.SEED: pin, replay.APK_PROOF: proof}
        for label, changes, remove, problem in (
            ("exact", {}, "", ""),
            ("build", {ota.BUILD_INFO: b"other stamp"}, "", "producer member differs"),
            ("producer", {"scripts/item.gdc": b"modified"}, "", "producer member differs"),
            ("extra", {"data/unproved.json": b"{}"}, "", "producer member differs"),
            ("missing", {}, replay.APK_PROOF, "missing reviewed startup inputs"),
            ("ota", {ota.PROOF: proof}, "", "OTA-only startup approval"),
        ):
            with self.subTest(label=label):
                apk = self.root / f"{label}.apk"
                with ZipFile(apk, "x") as zipped:
                    for name, data in (base | changes).items():
                        if name != remove:
                            zipped.writestr("assets/" + name, data)
                if problem:
                    with self.assertRaisesRegex(ValueError, problem):
                        replay.verify_apk_startup(apk, update, pin, proof)
                else:
                    replay.verify_apk_startup(apk, update, pin, proof)


class ReplayPublishedStartupTests(unittest.TestCase):
    def pack(self, code, *, uid=1, option=b"expected", imported_uid="old", producer_uid="fixed", compat="d" * 64):
        version = f"523.{code}"
        text = version.encode()
        value = struct.pack("<II", 4, len(text)) + text + bytes(-len(text) % 4)

        def field(data):
            return struct.pack("<I", len(data)) + data

        build = ota.encode({"schema": "twilight-build-info-v1", "version_code": code,
                            "version_name": version, "commit": f"{code:040x}", "compat_key": compat})
        path = b"res://Main.tscn"
        sha = {ota.BUILD_INFO: build, ota.SEED: b"{}\n",
               ota.PROJECT: b"ECFG\x02\x00\x00\x00" + field(replay.VERSION_SETTING) + field(value)
               + field(b"application/ordinary_option") + field(option),
               ".godot/exported/133200997/export-" + "0" * 32 + "-Main.scn": b"RSRC" + replay.NODE_IDS
               + struct.pack("<II", 1, uid) + b"scene content",
               replay.UID_CACHE: struct.pack("<IQ", 1, uid) + field(path),
               replay.PRODUCER_IMPORT: f'uid="uid://{producer_uid}"\n'.encode(),
               "assets/fonts/NotoSansKR.ttf.import": f'uid="uid://{imported_uid}"\n'.encode(),
               "scripts/item.producer.gdc": b"unchanged runtime code"}
        return ota.Pack({name: (len(data), ota.digest(data)) for name, data in sha.items()}, sha)

    def test_version_and_generated_ids_are_normalized_only_in_known_fields(self):
        original = self.pack(1191)
        later = self.pack(10001, uid=17, imported_uid="different")
        self.assertEqual(replay.runtime_identity(original), replay.runtime_identity(later))
        self.assertNotEqual(replay.runtime_identity(original), replay.runtime_identity(self.pack(1192, option=b"tampered")))
        self.assertNotEqual(replay.runtime_identity(original), replay.runtime_identity(self.pack(1192, producer_uid="different")))
        scene = next(name for name in later.members if ota.EXPORTED_SCENE.fullmatch(name))
        later.metadata[scene] += b"different scene content"
        self.assertNotEqual(replay.runtime_identity(original), replay.runtime_identity(later))

    def test_proof_is_rebound_to_actual_stamp_and_refuses_drift(self):
        original = self.pack(1191)
        later = self.pack(1192)
        ticket = {"reference": ota.pack_build(original), "runtime_sha256": replay.runtime_identity(original),
                  "pin": {"fixture": True}, "proof": {"build_sha256": ota.digest(original.metadata[ota.BUILD_INFO])}}
        _, proof = replay.proof_for(later, ticket)
        self.assertEqual(json.loads(proof)["build_sha256"], ota.digest(later.metadata[ota.BUILD_INFO]))
        with self.assertRaisesRegex(ValueError, "compatible"):
            replay.proof_for(self.pack(1192, compat="c" * 64), ticket)
        with self.assertRaisesRegex(ValueError, "differs from the verified startup handoff"):
            replay.proof_for(self.pack(1192, producer_uid="different"), ticket)

    def test_unrelated_future_checkout_does_not_install_editor_metadata(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            target = root / replay.PRODUCER_IMPORT
            target.parent.mkdir(parents=True)
            ticket = {"source_tree_sha256": "c" * 64, "producer_import": "source metadata"}
            with patch.object(replay, "source_tree", return_value="d" * 64):
                self.assertEqual(replay.prepare(root, ticket), "ordinary")
                self.assertFalse(target.exists())
            with patch.object(replay, "source_tree", return_value="c" * 64):
                self.assertEqual(replay.prepare(root, ticket), "published")
                self.assertEqual(target.read_text(), "source metadata")
