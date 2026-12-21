#!/usr/bin/env python3
"""Regression checks for the bounded build output and APK/OTA pin pairing."""

import hashlib
import json
import random
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools/boot"))
import build_startup_bakes as builder
import prepare_private_startup as prepare


class BootStageRecordTest(unittest.TestCase):
    def test_sums_end_stages_and_ignores_other_events(self):
        messages = "\n".join([
            "BOOT_PROGRESS run=1 seq=1 t=1 ev=begin stage=loading_tables_check cur=-",
            "BOOT_PROGRESS run=1 seq=2 t=9 ev=end stage=loading_tables_check rows=3 ms=197 cur=- static_kb=1",
            "BOOT_PROGRESS run=1 seq=3 t=9 ev=end stage=loading_table_check:Bonus ms=60 cur=loading_tables_check",
            "BOOT_PROGRESS run=1 seq=4 t=9 ev=cache stage=native_item_templates result=hit seed=true",
            "BOOT_PROGRESS run=1 seq=5 t=9 ev=end stage=loading_tables_check ms=3 cur=-",
            "unrelated ms=99 line"])
        self.assertEqual(prepare.boot_stage_ms(messages),
                         {"loading_table_check:Bonus": 60, "loading_tables_check": 200})
        self.assertEqual(prepare.boot_stage_ms(""), {})


class PreparePrivateStartupTest(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.cache = self.root / "cache"
        self.cache.mkdir()
        self.output = self.root / "prepared"

    def make_bake(self, name, payload):
        (self.cache / f"{name}.bin").write_bytes(payload)
        (self.cache / f"{name}.json").write_text(json.dumps({
            "schema": builder.BAKE_SCHEMA, "key": "a" * 64,
            "bytes": len(payload), "sha256": hashlib.sha256(payload).hexdigest(),
        }))

    def test_shards_only_contain_verified_static_bakes(self):
        payload = random.Random(5).randbytes(2800)
        names = {"native_item_templates", "source523_shop_input", "definitions_SpellClass"}
        for name in names | {"character_account_save"}:
            self.make_bake(name, payload)
        write_shards = builder.write_shards
        with patch.object(builder, "write_shards", wraps=lambda dest, entries:
                          write_shards(dest, entries, limit=5000)):
            summary = builder.build_release(self.cache, self.output, "c" * 64, required=names)
        self.assertEqual(summary["files"], len(names))
        self.assertEqual(summary["archives"], 3)
        release = json.loads((self.output / "source523_seed.json").read_text())
        found = set()
        for i, pin in enumerate(release["archives"], 1):
            path = self.output / f"twilight523-startup-{i:02d}.zip"
            self.assertLess(path.stat().st_size, 5000)
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), pin["archive_sha256"])
            with zipfile.ZipFile(path) as shard:
                manifest = shard.read(builder.INDEX)
                self.assertEqual(hashlib.sha256(manifest).hexdigest(), pin["index_sha256"])
                found.update(json.loads(manifest)["files"])
        self.assertEqual(found, names)

    def test_aborts_incomplete_or_corrupt_release_without_partial_output(self):
        name = "native_item_templates"
        with self.assertRaisesRegex(ValueError, "incomplete original startup"):
            builder.build_release(self.cache, self.output, "c" * 64, required={name})
        self.make_bake(name, b"verified")
        (self.cache / f"{name}.bin").write_bytes(b"tampered")
        with self.assertRaisesRegex(ValueError, "changed or damaged"):
            builder.build_release(self.cache, self.output, "c" * 64, required={name})
        self.assertFalse(self.output.exists())

    def test_build_requires_and_delivers_static_indexes(self):
        names = {"skill_card523_index", "trade523_market_index", "item_book523_collections", "sp2_manifest_actors",
                 "sp2_manifest_members", "sp2_manifest_top", "card_collection523_projection"}
        source = {"source_manifest_sha256": "a" * 64, "tile_manifest_sha256": "b" * 64}
        self.assertTrue(names.issubset(prepare.preparation_scope(source)))
        # With an original main UI selection the seed must carry the boot
        # loading scope (the loading screen has no full-bake fallback).
        ui = "d" * 64
        self.assertTrue({"original_ui_pack_" + "d" * 16, "original_ui_loading_" + "d" * 16}.issubset(prepare.preparation_scope(source, ui)))
        self.assertFalse(any(name.startswith("original_ui_") for name in prepare.preparation_scope(source)))
        # The account lobby scope is required exactly when the UI pack carries
        # the original character screens (ui51+); a ui50 selection builds a seed
        # without it, as benchmark_full_startup.gd produces none there.
        self.assertNotIn("original_ui_lobby_" + "d" * 16, prepare.preparation_scope(source, ui))
        self.assertIn("original_ui_lobby_" + "d" * 16, prepare.preparation_scope(source, ui, ui_lobby=True))
        self.assertNotIn("original_ui_lobby_" + "d" * 16, prepare.preparation_scope(source, None, ui_lobby=True))
        self.assertIn("card_collection523_projection", prepare.WORLD_HITS)
        with self.assertRaisesRegex(ValueError, "incomplete original startup"):
            builder.build_release(self.cache, self.output, "c" * 64, required=names)
        for name in names:
            self.make_bake(name, name.encode())
        summary = builder.build_release(self.cache, self.output, "c" * 64, required=names)
        self.assertEqual(summary["archives"], 1)
        self.assertLess(summary["archive_bytes"], builder.BUILD_ARCHIVE_LIMIT)
        with zipfile.ZipFile(self.output / "twilight523-startup-01.zip") as shard:
            self.assertEqual(set(json.loads(shard.read(builder.INDEX))["files"]), names)

    def test_lobby_scope_required_only_with_original_character_screens(self):
        with TemporaryDirectory() as raw:
            source = Path(raw)
            (source / "ui").mkdir()
            (source / "source523_pack.json").write_text(json.dumps({"maps": {}, "tiles": {}}))
            # No UI selection at all.
            self.assertFalse(prepare.ui_has_lobby_scenes(source))
            (source / "source523_addons.json").write_text(json.dumps({"ui": {"manifest": "ui/original_ui.json", "manifest_sha256": "d" * 64, "root": "ui"}}))
            # ui50: no CharacterSelectScene.
            (source / "ui" / "original_ui.json").write_text(json.dumps({"scenes": {"UI/MainScene.csb": {}}}))
            self.assertFalse(prepare.ui_has_lobby_scenes(source))
            # ui51: the original character screens.
            (source / "ui" / "original_ui.json").write_text(json.dumps({"scenes": {"UI/MainScene.csb": {}, prepare.LOBBY_SCENE: {}}}))
            self.assertTrue(prepare.ui_has_lobby_scenes(source))

    def test_exact_pin_and_layered_producer_files_required(self):
        identity = {"scripts/example.gdc": (20, "hash"), "data/value.json": (10, "value")}
        approved = SimpleNamespace(members=identity)
        pin = b"{}"
        pin_entry = {prepare.SEED_MEMBER: (len(pin), hashlib.sha256(pin).hexdigest())}
        apk = SimpleNamespace(members={**identity, **pin_entry})
        ota = SimpleNamespace(members={"scripts/example.gdc": identity["scripts/example.gdc"], **pin_entry})
        prepare.verify_seed_exports(approved, apk, ota, pin)
        ota.members["scripts/example.gdc"] = (20, "another hash")
        with self.assertRaisesRegex(ValueError, "changed the compiled seed producers"):
            prepare.verify_seed_exports(approved, apk, ota, pin)
        ota.members.pop(prepare.SEED_MEMBER)
        with self.assertRaisesRegex(ValueError, "did not include the exact startup seed pin"):
            prepare.verify_seed_exports(approved, apk, ota, pin)

    def test_installer_stage_has_regular_map_files_and_separate_selection_state(self):
        source = self.root / "extracted"
        maps = source / "maps"
        maps.mkdir(parents=True)
        (maps / "source523.json").write_text("manifest")
        (source / "source523_pack.json").write_text("active pack")
        (source / "cooked_actors.json").write_text("existing actor pack")
        (source / "incoming-1.zip").write_text("abandoned input")
        prepare.stage_selection(source, self.output)
        self.assertEqual(prepare.installed_selection(source), prepare.installed_selection(self.output))
        self.assertFalse((self.output / "maps").is_symlink())
        self.assertFalse((self.output / "maps/source523.json").is_symlink())
        self.assertEqual((self.output / "maps/source523.json").read_text(), "manifest")
        self.assertFalse((self.output / "incoming-1.zip").exists())
        (self.output / "source523_pack.json").write_text("staged")
        self.assertEqual((source / "source523_pack.json").read_text(), "active pack")


if __name__ == "__main__":
    unittest.main()
