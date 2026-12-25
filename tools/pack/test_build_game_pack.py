#!/usr/bin/env python3
"""Fixture tests for build_game_pack.py and make_addon_pack.py (no private bytes)."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_game_pack as game  # noqa: E402
import make_addon_pack as addon  # noqa: E402

PART_SCHEMA = game.PART_SCHEMA
FORMAT = "twilight-cooked-actor-v2:test"


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def write_zip(path: Path, entries: dict):
    with zipfile.ZipFile(path, "w") as archive:
        for name, data in entries.items():
            archive.writestr(name, data)


class Fixture:
    def __init__(self, root: Path):
        self.root = root
        self.repo = root / "repo"
        self.inputs = root / "in"
        self.inputs.mkdir()
        tables = b"T" * 300
        bank_manifest = b'{"kind":"current523_reference_sp2_action_bank"}'
        self.files = {
            "tables/source.zip": tables,
            "bank/manifest.json": bank_manifest,
            "bank/a.sp2": b"A" * 500,
            "bank/unused.sp2": b"U" * 700,
            "images/manifest.json": b'{"images":1}',
            "images/x.png": b"P" * 200,
            "images/same_as_x.png": b"P" * 200,
            "maps/source523.json": b'{"kind":"current523_s32_source_pack","cumulative_version":523}',
            "maps/m.s32": b"M" * 400,
            "tiles/tilepack523.json": b"{}",
            "tiles/t.bin": b"L" * 100,
        }
        descriptor = {"schema": game.PACK_SCHEMA, "cumulative_version": 523, "start_land_id": 4,
                      "tables": {"path": "tables/source.zip", "sha256": sha(tables)}}
        for section, manifest in (("bank", "manifest.json"), ("images", "manifest.json"),
                                  ("maps", "source523.json"), ("tiles", "tilepack523.json")):
            descriptor[section] = {"root": section, "manifest": f"{section}/{manifest}",
                                   "manifest_sha256": sha(self.files[f"{section}/{manifest}"])}
        descriptor["pack_id"] = "1" * 64
        names = sorted(self.files)
        halves = [names[:5], names[5:]]
        self.pack_zips = []
        for number, chunk in enumerate(halves, 1):
            index = {"schema": PART_SCHEMA, "pack_id": "1" * 64, "part": number, "parts": 2,
                     "members": [[n, len(self.files[n])] for n in chunk]}
            entries = {"source523/source523_part.json": json.dumps(index)}
            if number == 1:
                entries["source523/source523_pack.json"] = json.dumps(descriptor)
            entries.update({"source523/" + n: self.files[n] for n in chunk})
            path = self.inputs / f"orig-{number}.zip"
            write_zip(path, entries)
            self.pack_zips.append(path)
        # Add-on: world map contract.
        contract = b'{"schema":"twilight-source523-world-map-v1","offered_worlds":{}}'
        addon_index = {"schema": PART_SCHEMA, "pack_id": "2" * 64, "part": 1, "parts": 1, "addon": True,
                       "members": [["world_map/contract.json", len(contract)]]}
        addon = {"schema": game.ADDON_SCHEMA, "cumulative_version": 523, "addon_id": "2" * 64,
                 "sections": {"world_map": {"root": "world_map", "manifest": "world_map/contract.json",
                                            "manifest_sha256": sha(contract)}}}
        self.addon = self.inputs / "addon.zip"
        write_zip(self.addon, {"source523/source523_part.json": json.dumps(addon_index),
                               "source523/source523_addon.json": json.dumps(addon),
                               "source523/world_map/contract.json": contract})
        # Cooked: two pinned parts.
        self.cooked = []
        cooked_parts = {}
        for number, body in ((1, b"C1" * 30000), (2, b"C2" * 20000)):
            member = f"cooked/v2/actors/b{number}.twca"
            index = {"schema": PART_SCHEMA, "pack_id": "3" * 64, "part": number, "parts": 2, "cooked": True,
                     "format": FORMAT, "members": [[member, len(body)]]}
            path = self.inputs / f"cooked-{number}.zip"
            write_zip(path, {"source523/source523_part.json": json.dumps(index), "source523/" + member: body})
            cooked_parts[sha(path.read_bytes())] = [number, 2, path.name]
            self.cooked.append(path)
        # Feedback sidecar.
        overlay = b"O" * 90
        fb_index = {"schema": PART_SCHEMA, "pack_id": "4" * 64, "part": 1, "parts": 1, "cooked": True,
                    "format": FORMAT, "members": [["cooked/v2/actors/overlay_1.twca", len(overlay)]]}
        self.feedback = self.inputs / "feedback.zip"
        write_zip(self.feedback, {"source523/source523_part.json": json.dumps(fb_index),
                                  "source523/cooked/v2/actors/overlay_1.twca": overlay})
        feedback_sha = sha(self.feedback.read_bytes())
        # Startup shard: one stored entry spanning two 1 MiB chunks.
        payload = b"".join(hashlib.sha256(i.to_bytes(4, "big")).digest() for i in range(33600))
        startup_index = json.dumps({"schema": game.STARTUP_SCHEMA, "files": {"definitions_x": {
            "bytes": len(payload), "key": "5" * 64, "sha256": sha(payload)}}}).encode()
        self.startup = self.inputs / "startup-01.zip"
        write_zip(self.startup, {"startup_bakes.json": startup_index,
                                 "data/definitions_x/0": payload[:game.STARTUP_CHUNK],
                                 "data/definitions_x/1": payload[game.STARTUP_CHUNK:]})
        self.startup_payload = payload
        self.startup_index_sha = sha(startup_index)
        # Pins as the game code holds them.
        (self.repo / "scripts/boot").mkdir(parents=True)
        (self.repo / "scripts/resources").mkdir(parents=True)
        parts = "\n".join(f'\t"{k}": [{v[0]}, {v[1]}, "{v[2]}"],' for k, v in cooked_parts.items())
        (self.repo / "scripts/boot/cooked_actor_pins.gd").write_text(
            f'const COOKED_DIR := "cooked"\nconst SOURCE_BANK_MANIFEST_SHA256 := "{sha(bank_manifest)}"\n'
            f'const COOKED_ID := "{"3" * 64}"\nconst PARTS := {{\n{parts}\n}}\n')
        (self.repo / "scripts/boot/cooked_feedback_supplement.gd").write_text(
            f'const ARCHIVE_SHA := "{feedback_sha}"\nconst PACK_ID := "{"4" * 64}"\nconst DIR := "cooked-feedback"\n'
            f'const FILES := {{\n\t"overlay_1.twca": [{len(overlay)}, "{sha(overlay)}"],\n}}\n')
        (self.repo / "scripts/boot/source523_pack.gd").write_text(
            f'const TABLES_SHA := "{sha(tables)}"\nconst WORLD_LINKS_SHA := "{"6" * 64}"\n')
        (self.repo / "scripts/resources/cooked_actor_format.gd").write_text('const FORMAT_TAG := "v2"\n')

    def args(self, out: str, **extra):
        argv = ["--repo", str(self.repo), "--output", str(self.root / out), "--feedback-zip", str(self.feedback)]
        for p in self.pack_zips:
            argv += ["--pack-zip", str(p)]
        argv += ["--addon-zip", str(self.addon), "--startup-zip", str(self.startup)]
        for p in self.cooked:
            argv += ["--cooked-zip", str(p)]
        for key, value in extra.items():
            argv += ["--" + key.replace("_", "-"), str(value)]
        return argv


def extract(out: Path) -> dict:
    """Mirror of the installer: every part's members under source523/."""
    files, copies = {}, []
    for part in sorted(out.glob("twilight523-game-*.zip")):
        with zipfile.ZipFile(part) as archive:
            index = json.loads(archive.read("source523/source523_part.json"))
            for name, size, digest in index["members"]:
                data = archive.read("source523/" + name)
                assert len(data) == size and sha(data) == digest, name
                files[name] = data
            copies.extend(index.get("copies", []))
    for target, source in copies:
        files[target] = files[source]
    return files


class PackCase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="game-pack-test-"))
        self.fx = Fixture(self.tmp)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def build(self, out="out", **extra):
        self.assertEqual(game.main(self.fx.args(out, **extra)), 0)
        return json.loads((self.tmp / out / "game_pack_report.json").read_text())


class BuildGamePackTest(PackCase):
    def test_contents_keep_installed_layout_and_manifests(self):
        report = self.build()
        files = extract(self.tmp / "out")
        for name, data in self.fx.files.items():
            self.assertEqual(files[name], data)
        folder = f"startup_bakes/{self.fx.startup_index_sha}/"
        self.assertEqual(files[folder + "definitions_x.bin"], self.fx.startup_payload)
        self.assertIn(folder + "startup_bakes.json", files)
        feedback_sha = sha(self.fx.feedback.read_bytes())
        self.assertEqual(files[f"cooked-feedback/{feedback_sha}/overlay_1.twca"], b"O" * 90)
        self.assertIn("cooked/v2/actors/b1.twca", files)
        self.assertIn("world_map/contract.json", files)
        with zipfile.ZipFile(self.tmp / "out" / report["parts"][0]["file"]) as archive:
            names = archive.namelist()
            self.assertEqual(names[:2], ["source523/source523_part.json", "source523/source523_pack.json"])
            descriptor = json.loads(archive.read("source523/source523_pack.json"))
        self.assertEqual(descriptor["pack_id"], report["pack_id"])
        self.assertEqual(descriptor["world_map"]["manifest"], "world_map/contract.json")
        self.assertEqual(descriptor["bank"]["manifest_sha256"], sha(self.fx.files["bank/manifest.json"]))
        self.assertEqual(descriptor["game_pack"]["startup"], [self.fx.startup_index_sha])
        self.assertEqual(set(descriptor["game_pack"]["groups"]), {"original", "addon", "startup", "feedback", "cooked"})

    def test_identical_files_travel_once(self):
        report = self.build()
        names = []
        for part in sorted((self.tmp / "out").glob("twilight523-game-*.zip")):
            with zipfile.ZipFile(part) as archive:
                names += archive.namelist()
        self.assertEqual(sum(n.endswith("/x.png") or n.endswith("/same_as_x.png") for n in names), 1)
        self.assertEqual(report["copies"], {"files": 1, "bytes": 200})
        self.assertEqual(extract(self.tmp / "out")["images/same_as_x.png"], b"P" * 200)

    def test_equipment_section_from_pinned_files(self):
        rules, effects = self.tmp / "rules.json", self.tmp / "effects.json"
        rules.write_bytes(b'{"schema":"patch523-five-systems-v1"}\n')
        effects.write_bytes(b'{"schema":"patch523-equipment-effects-v1"}\n')
        store = self.fx.repo / "scripts/equipment523"
        store.mkdir(parents=True)
        (store / "pack_store.gd").write_text(f'const GAME_PACK_RULES_SHA256: String = "{sha(rules.read_bytes())}"\n'
                                             f'const GAME_PACK_EFFECTS_SHA256: String = "{sha(effects.read_bytes())}"\n')
        self.build(equipment_rules=rules, equipment_effects=effects)
        files = extract(self.tmp / "out")
        self.assertEqual(files["equipment523/rules.json"], rules.read_bytes())
        self.assertEqual(files["equipment523/effects.json"], effects.read_bytes())
        effects.write_bytes(b"{}")
        self.assertEqual(game.main(self.fx.args("bad", equipment_rules=rules, equipment_effects=effects)), 1)

    def test_lobby_and_guardian_sections_from_pinned_originals(self):
        manifest = b'{"lobby_source":{}}'
        lobby = self.tmp / "lobby.zip"
        write_zip(lobby, {"original_ui.json": manifest, "originals/UI/Spine/a.png": b"S" * 64})
        page_name = "UI/UI_Resource/Atlas_Z_Fx_Seet_Skilltree_EnchantActive.png"
        plist_name = page_name[:-4] + ".plist"
        page, plist = b"G" * 50, b"<plist/>"
        ui128 = self.tmp / "UI128.dat"
        write_zip(ui128, {page_name: page, plist_name: plist, "UI/other.png": b"X"})
        characters = self.fx.repo / "scripts/characters"
        characters.mkdir(parents=True)
        (characters / "lobby_pack_installer.gd").write_text(
            f'const ARCHIVE_SHA := "{sha(lobby.read_bytes())}"\nconst MANIFEST_SHA := "{sha(manifest)}"\n')
        growth = self.fx.repo / "data/growth"
        growth.mkdir(parents=True)
        index = {"container_sha256": sha(ui128.read_bytes()), "page": page_name,
                 "members": {page_name: {"bytes": len(page), "sha256": sha(page)},
                             plist_name: {"bytes": len(plist), "sha256": sha(plist)}}}
        (growth / "guardian_media.json").write_text(json.dumps(index))
        report = self.build(lobby_zip=lobby, guardian_ui128=ui128)
        files = extract(self.tmp / "out")
        self.assertEqual(files["lobby/original_ui.json"], manifest)
        self.assertEqual(files["lobby/originals/UI/Spine/a.png"], b"S" * 64)
        self.assertEqual(files["guardian523/" + page_name], page)
        self.assertEqual(files["guardian523/" + plist_name], plist)
        self.assertNotIn("guardian523/UI/other.png", files)
        self.assertEqual(report["sections"]["lobby"], sha(manifest))
        self.assertEqual(report["sections"]["guardian523"], sha(page))
        # Other bytes than the pinned ones are refused.
        write_zip(lobby, {"original_ui.json": manifest + b" "})
        self.assertEqual(game.main(self.fx.args("bad", lobby_zip=lobby)), 1)
        write_zip(ui128, {page_name: page + b"!", plist_name: plist})
        index["container_sha256"] = sha(ui128.read_bytes())
        (growth / "guardian_media.json").write_text(json.dumps(index))
        self.assertEqual(game.main(self.fx.args("bad2", guardian_ui128=ui128)), 1)

    def test_deterministic(self):
        first = self.build("a")
        second = self.build("b")
        self.assertEqual([p["sha256"] for p in first["parts"]], [p["sha256"] for p in second["parts"]])

    def test_small_parts_split_and_stay_under_limit(self):
        report = self.build(part_bytes=game.DESCRIPTOR_RESERVE + 1_100_000)
        self.assertGreaterEqual(len(report["parts"]), 2)
        for part in report["parts"]:
            self.assertLess(part["bytes"], game.DESCRIPTOR_RESERVE + 1_100_000)
        self.assertEqual(len(extract(self.tmp / "out")), report["members"])

    def test_split_is_even_under_both_limits(self):
        members = []
        for n, size in enumerate([900, 700, 600, 500, 400, 300, 200, 100]):
            m = game.Member(f"big/{n}", "original", size, ("bytes", b""))
            m.packed = size
            members.append(m)
        for n in range(40):
            m = game.Member(f"small/{n:02d}", "original", 1, ("bytes", b""))
            m.packed = 1
            members.append(m)
        cap = game.DESCRIPTOR_RESERVE + 3000
        parts = game.plan_parts(members, cap, 23)
        sizes = [sum(game._cost(m) for m in p) for p in parts]
        self.assertTrue(all(len(p) <= 20 for p in parts))
        self.assertTrue(all(s <= cap - game.DESCRIPTOR_RESERVE for s in sizes))
        self.assertEqual(sorted(m.name for p in parts for m in p), sorted(m.name for m in members))
        # No part is left small: the small files fill the lightest parts.
        self.assertLess(max(sizes) - min(sizes), 1000)
        self.assertEqual(parts, game.plan_parts(members, cap, 23))

    def test_used_set_drops_only_unused_originals(self):
        used = self.tmp / "used.json"
        used.write_text(json.dumps({"members": ["bank/a.sp2", "images/x.png", "images/same_as_x.png", "maps/m.s32", "tiles/t.bin"]}))
        report = self.build(used_set=used)
        files = extract(self.tmp / "out")
        self.assertNotIn("bank/unused.sp2", files)
        self.assertIn("bank/manifest.json", files)
        self.assertEqual(report["used_set"]["omitted"], 1)
        self.assertEqual(report["sections"]["bank"], sha(self.fx.files["bank/manifest.json"]))

    def test_used_set_rows_from_the_missing_gate(self):
        used = self.tmp / "used.json"
        rows = [{"member_path": n, "size": len(self.fx.files[n]), "sha256": sha(self.fx.files[n]), "sections": [], "reasons": []}
                for n in ("bank/a.sp2", "images/x.png", "images/same_as_x.png", "maps/m.s32", "tiles/t.bin")]
        used.write_text(json.dumps({"schema": "test", "members": rows}))
        report = self.build(used_set=used)
        self.assertEqual(report["used_set"]["omitted"], 1)
        # The extracted pack's descriptor files (written by the installer) are
        # not members; a used set made from an extracted pack names them.
        rows.append({"member_path": "source523_pack.json", "size": 1, "sha256": "1" * 64})
        rows.append({"member_path": "source523_addons.json", "size": 1, "sha256": "2" * 64})
        used.write_text(json.dumps({"schema": "test", "members": rows}))
        report = self.build("out_generated", used_set=used)
        self.assertEqual(report["used_set"]["generated_skipped"], ["source523_addons.json", "source523_pack.json"])
        self.assertEqual(report["used_set"]["omitted"], 1)
        rows = rows[:-2]
        rows[0]["sha256"] = "0" * 64
        used.write_text(json.dumps({"schema": "test", "members": rows}))
        self.assertEqual(game.main(self.fx.args("bad", used_set=used)), 1)

    def test_unpinned_cooked_part_is_refused(self):
        with zipfile.ZipFile(self.fx.cooked[0], "a") as archive:
            archive.writestr("extra", b"x")
        self.assertEqual(game.main(self.fx.args("bad")), 1)
        self.assertFalse((self.tmp / "bad").exists())

    def test_missing_original_part_is_refused(self):
        argv = self.fx.args("bad")
        drop = argv.index(str(self.fx.pack_zips[1]))
        del argv[drop - 1:drop + 1]
        self.assertEqual(game.main(argv), 1)


class MakeAddonPackTest(PackCase):
    def base(self):
        used = self.tmp / "used.json"
        used.write_text(json.dumps({"members": ["bank/a.sp2", "images/x.png", "images/same_as_x.png", "maps/m.s32", "tiles/t.bin"]}))
        report = self.build("base", used_set=used)
        return report, sorted((self.tmp / "base").glob("twilight523-game-*.zip"))

    def addon_args(self, out, parts, *extra):
        argv = ["--output", str(self.tmp / out)]
        for p in parts:
            argv += ["--base-zip", str(p)]
        return argv + list(extra)

    def test_picks_omitted_original_member(self):
        report, parts = self.base()
        wanted = self.tmp / "want.json"
        wanted.write_text(json.dumps({"members": ["bank/unused.sp2", "bank/a.sp2"]}))
        argv = self.addon_args("add", parts, "--members", str(wanted))
        for p in self.fx.pack_zips:
            argv += ["--from-zip", str(p)]
        self.assertEqual(addon.main(argv), 0)
        out = json.loads((self.tmp / "add" / "addon_pack_report.json").read_text())
        self.assertEqual(out["requires_pack_id"], report["pack_id"])
        self.assertEqual(out["same_as_base"], 1)
        (zip_path,) = (self.tmp / "add").glob("twilight523-addon-*.zip")
        with zipfile.ZipFile(zip_path) as archive:
            names = archive.namelist()
            self.assertEqual(names[:2], ["source523/source523_part.json", "source523/source523_addon.json"])
            descriptor = json.loads(archive.read("source523/source523_addon.json"))
            self.assertEqual(archive.read("source523/bank/unused.sp2"), self.fx.files["bank/unused.sp2"])
        body = {k: v for k, v in descriptor.items() if k != "addon_id"}
        self.assertEqual(descriptor["addon_id"], sha(game.canonical(body)))
        # Same inputs, same bytes.
        argv2 = [a if a != str(self.tmp / "add") else str(self.tmp / "add2") for a in argv]
        self.assertEqual(addon.main(argv2), 0)
        (zip2,) = (self.tmp / "add2").glob("twilight523-addon-*.zip")
        self.assertEqual(sha(zip_path.read_bytes()), sha(zip2.read_bytes()))

    def test_regenerated_startup_folder(self):
        _, parts = self.base()
        folder = self.tmp / "regen"
        folder.mkdir()
        payload = b"new-bake" * 10
        (folder / "definitions_y.bin").write_bytes(payload)
        (folder / "startup_bakes.json").write_text(json.dumps({"schema": game.STARTUP_SCHEMA, "files": {
            "definitions_y": {"bytes": len(payload), "key": "7" * 64, "sha256": sha(payload)}}}))
        self.assertEqual(addon.main(self.addon_args("add", parts, "--startup-dir", str(folder))), 0)
        out = json.loads((self.tmp / "add" / "addon_pack_report.json").read_text())
        self.assertEqual(out["startup"], [sha((folder / "startup_bakes.json").read_bytes())])
        (folder / "definitions_y.bin").write_bytes(b"tampered")
        self.assertEqual(addon.main(self.addon_args("bad", parts, "--startup-dir", str(folder))), 1)

    def test_startup_shard_zip(self):
        report, parts = self.base()
        # The same shard the base holds is refused as adding nothing ...
        self.assertEqual(addon.main(self.addon_args("same", parts, "--startup-zip", str(self.fx.startup))), 1)
        # ... a regenerated one (new producer key) is a new folder.
        payload = b"regenerated" * 50
        index = json.dumps({"schema": game.STARTUP_SCHEMA, "files": {"definitions_x": {
            "bytes": len(payload), "key": "8" * 64, "sha256": sha(payload)}}}).encode()
        shard = self.tmp / "startup-new.zip"
        write_zip(shard, {"startup_bakes.json": index, "data/definitions_x/0": payload})
        self.assertEqual(addon.main(self.addon_args("new", parts, "--startup-zip", str(shard))), 0)
        out = json.loads((self.tmp / "new" / "addon_pack_report.json").read_text())
        self.assertEqual(out["startup"], [sha(index)])

    def test_needs_names_the_earlier_addon(self):
        report, parts = self.base()
        earlier, own = "e" * 64, self.tmp / "startup-own.zip"
        payload = b"changed only"
        index = json.dumps({"schema": game.STARTUP_SCHEMA, "files": {"definitions_x": {
            "bytes": len(payload), "key": "8" * 64, "sha256": sha(payload)}}}).encode()
        write_zip(own, {"startup_bakes.json": index, "data/definitions_x/0": payload})
        full = "twilight523-addon-0123abcd-1of1.zip"

        def run(label, startup=(earlier,), pack=report["pack_id"], full_file=full, name="a14"):
            path = self.tmp / (label + "-report.json")
            path.write_text(json.dumps({"requires_pack_id": pack, "startup": list(startup)}))
            extra = ["--full-file", full_file] if full_file else []
            return addon.main(self.addon_args(label, parts, "--startup-zip", str(own), "--needs", f"{name}={path}", *extra))

        self.assertEqual(run("small"), 0)
        (zip_path,) = (self.tmp / "small").glob("twilight523-addon-*.zip")
        with zipfile.ZipFile(zip_path) as archive:
            descriptor = json.loads(archive.read("source523/source523_addon.json"))
        self.assertEqual(descriptor["needs"], {"name": "a14", "startup": [earlier], "full": full})
        self.assertEqual(descriptor["startup"], [sha(index)])
        self.assertEqual(run("other-pack", pack="9" * 64), 1)
        self.assertEqual(run("no-seed", startup=()), 1)
        self.assertEqual(run("no-full", full_file=""), 1)
        self.assertEqual(run("bad-name", name="base"), 1)
        self.assertEqual(run("own-seed", startup=(sha(index),)), 1)

    def test_section_from_zip_moves_a_section_under_its_own_root(self):
        _, parts = self.base()
        manifest = b'{"schema":"twilight-original-ui-v1","entries":[]}'
        csb = b"CSB" * 40
        ui_addon = self.tmp / "ui-addon.zip"
        entry = {"root": "ui", "manifest": "ui/original_ui.json", "manifest_sha256": sha(manifest),
                 "settings_frames_sha256": "5" * 64}
        index = {"schema": PART_SCHEMA, "pack_id": "6" * 64, "part": 1, "parts": 1, "addon": True,
                 "members": [["ui/original_ui.json", len(manifest)], ["ui/originals/a.csb", len(csb)]]}
        descriptor = {"schema": game.ADDON_SCHEMA, "cumulative_version": 523, "addon_id": "6" * 64, "sections": {"ui": entry}}
        write_zip(ui_addon, {"source523/source523_part.json": json.dumps(index),
                             "source523/source523_addon.json": json.dumps(descriptor),
                             "source523/ui/original_ui.json": manifest, "source523/ui/originals/a.csb": csb,
                             "source523/world_map/contract.json": b"{}"})
        argv = self.addon_args("ui51", parts, "--section-from-zip", f"ui=ui51={ui_addon}")
        self.assertEqual(addon.main(argv), 0)
        (zip_path,) = (self.tmp / "ui51").glob("twilight523-addon-*.zip")
        with zipfile.ZipFile(zip_path) as archive:
            made = json.loads(archive.read("source523/source523_addon.json"))
            self.assertEqual(archive.read("source523/ui51/originals/a.csb"), csb)
            self.assertNotIn("source523/world_map/contract.json", archive.namelist())
        self.assertEqual(made["sections"], {"ui": dict(entry, root="ui51", manifest="ui51/original_ui.json")})
        self.assertEqual(sorted(r[0] for r in made["members"]), ["ui51/original_ui.json", "ui51/originals/a.csb"])
        # A section the ZIP does not carry, or a nested root, is refused.
        self.assertEqual(addon.main(self.addon_args("bad1", parts, "--section-from-zip", f"world_links=wl={ui_addon}")), 1)
        self.assertEqual(addon.main(self.addon_args("bad2", parts, "--section-from-zip", f"ui=a/b={ui_addon}")), 1)

    def test_refuses_replacing_base_member_with_other_bytes(self):
        _, parts = self.base()
        other = self.tmp / "other.zip"
        index = {"schema": PART_SCHEMA, "pack_id": "9" * 64, "part": 1, "parts": 1,
                 "members": [["bank/a.sp2", 3]]}
        write_zip(other, {"source523/source523_part.json": json.dumps(index), "source523/bank/a.sp2": b"xyz"})
        wanted = self.tmp / "want.json"
        wanted.write_text(json.dumps({"members": ["bank/a.sp2"]}))
        argv = self.addon_args("bad", parts, "--members", str(wanted), "--from-zip", str(other))
        self.assertEqual(addon.main(argv), 1)

    def cook(self, members, label="cook", **changes):
        """A cook-actors release: one part and its cooked_manifest.json."""
        folder = self.tmp / label
        folder.mkdir()
        part = folder / "twilight523-cooked-1of1.zip"
        index = {"schema": PART_SCHEMA, "pack_id": "a" * 64, "part": 1, "parts": 1, "cooked": True, "format": FORMAT,
                 "members": [[n, len(b)] for n, b in members.items()]}
        write_zip(part, {"source523/source523_part.json": json.dumps(index), **{"source523/" + n: b for n, b in members.items()}})
        record = {"cooked_id": "a" * 64, "format": FORMAT, "bank_manifest_sha256": sha(self.fx.files["bank/manifest.json"]),
                  "totals": {"bundles": 1, "failed_bundles": 0, "failed_entries": 0}, "verification": {"entries": 1, "failed": 0},
                  "parts": [{"file": part.name, "sha256": sha(part.read_bytes())}]}
        record.update(changes)
        (folder / "cooked_manifest.json").write_text(json.dumps(record))
        return ["--cooked-zip", str(part), "--cooked-record", str(folder / "cooked_manifest.json")]

    def test_new_cooked_actors(self):
        report, parts = self.base()
        body = b"NEW" * 400
        cooked = self.cook({"cooked/v2/actors/npc_9.twca": body, "cooked/v2/effects/effect_index.bin": b"i", "cooked/cooked_manifest.json": b"{}"})
        wanted = self.tmp / "want.json"
        wanted.write_text(json.dumps({"members": ["bank/unused.sp2"]}))
        extra = ["--members", str(wanted)]
        for p in self.fx.pack_zips:
            extra += ["--from-zip", str(p)]
        self.assertEqual(addon.main(self.addon_args("both", parts, *cooked, *extra)), 0)
        out = json.loads((self.tmp / "both" / "addon_pack_report.json").read_text())
        self.assertEqual((out["requires_pack_id"], out["cooked"], out["members"]), (report["pack_id"], ["cooked/v2/actors/npc_9.twca"], 2))
        (zip_path,) = (self.tmp / "both").glob("twilight523-addon-*.zip")
        with zipfile.ZipFile(zip_path) as archive:
            self.assertEqual(archive.read("source523/cooked/v2/actors/npc_9.twca"), body)
            rows = json.loads(archive.read("source523/source523_addon.json"))["members"]
        self.assertIn(["cooked/v2/actors/npc_9.twca", len(body), sha(body)], rows)

    def test_cooked_actor_the_base_has(self):
        _, parts = self.base()
        with zipfile.ZipFile(self.fx.cooked[0]) as archive:
            held = archive.read("source523/cooked/v2/actors/b1.twca")
        fresh = {"cooked/v2/actors/npc_9.twca": b"N" * 90}
        self.assertEqual(addon.main(self.addon_args("same", parts, *self.cook({"cooked/v2/actors/b1.twca": held, **fresh}, "c-same"))), 0)
        out = json.loads((self.tmp / "same" / "addon_pack_report.json").read_text())
        self.assertEqual((out["cooked"], out["cooked_same_as_base"], out["members"]), (["cooked/v2/actors/npc_9.twca"], ["cooked/v2/actors/b1.twca"], 1))
        other = held[:-1] + b"?"
        self.assertEqual(addon.main(self.addon_args("other", parts, *self.cook({"cooked/v2/actors/b1.twca": other, **fresh}, "c-other"))), 1)
        self.assertEqual(addon.main(self.addon_args("only", parts, *self.cook({"cooked/v2/actors/b1.twca": held}, "c-only"))), 1)

    def test_several_cooks(self):
        """Two cook releases (same part file name) become one add-on."""
        _, parts = self.base()
        name = "cooked/v2/actors/npc_%d.twca"
        self.cook({name % 9: b"N" * 90}, "first")
        self.cook({name % 10: b"M" * 80}, "second")
        self.cook({name % 9: b"X" * 90}, "again")
        self.cook({name % 11: b"L" * 70}, "failed", totals={"bundles": 1, "failed_bundles": 0, "failed_entries": 1})
        def run(label, *folders):
            args = [a for f in folders for a in ("--cooked-dir", str(self.tmp / f))]
            return addon.main(self.addon_args(label, parts, *args))
        self.assertEqual(run("two", "first", "second"), 0)
        out = json.loads((self.tmp / "two" / "addon_pack_report.json").read_text())
        self.assertEqual(out["cooked"], [name % 10, name % 9])
        self.assertEqual(run("twice", "first", "again"), 1)
        self.assertEqual(run("bad", "first", "failed"), 1)
        (self.tmp / "bare").mkdir()
        self.assertEqual(run("bare-out", "first", "bare"), 1)

    def test_decoded_scenes(self):
        """A scene record is made from the named original only."""
        import types
        from unittest import mock
        _, parts = self.base()
        raw = b"scene bytes"
        source = self.tmp / "scenes.zip"
        name = "ui_icons/inputs/members/UI/X.csb"
        index = {"schema": PART_SCHEMA, "pack_id": "9" * 64, "part": 1, "parts": 1, "members": [[name, len(raw)]]}
        write_zip(source, {"source523/source523_part.json": json.dumps(index), "source523/" + name: raw})
        blockers = []

        class Reader:
            def __init__(self, data):
                self.data = data

            def parse(self):
                return {"_source_sha256": sha(self.data), "_decode_blockers": list(blockers)}

        def run(label, out="ui_icons/extra_scenes/UI/X.json", digest=sha(raw)):
            wanted = self.tmp / (label + ".json")
            wanted.write_text(json.dumps({"members": [name], "decoded_scenes": {out: [name, digest]}}))
            with mock.patch.dict(sys.modules, {"read_source_csb": types.SimpleNamespace(Reader=Reader)}):
                return addon.main(self.addon_args(label, parts, "--members", str(wanted), "--from-zip", str(source)))

        self.assertEqual(run("scene"), 0)
        (zip_path,) = (self.tmp / "scene").glob("twilight523-addon-*.zip")
        with zipfile.ZipFile(zip_path) as archive:
            data = archive.read("source523/ui_icons/extra_scenes/UI/X.json")
        self.assertEqual(json.loads(data)["_source_sha256"], sha(raw))
        report = json.loads((self.tmp / "scene" / "addon_pack_report.json").read_text())
        self.assertEqual(report["decoded_scenes"], {"ui_icons/extra_scenes/UI/X.json": [len(data), sha(data)]})
        self.assertEqual(run("bytes", digest="c" * 64), 1)
        self.assertEqual(run("place", out="ui/X.json"), 1)
        blockers.append({"reason": "unknown"})
        self.assertEqual(run("unknown"), 1)

    def test_refused_cooks(self):
        _, parts = self.base()
        fresh = {"cooked/v2/actors/npc_9.twca": b"N" * 90}
        refused = {
            "held": self.cook({"cooked/v2/actors/b1.twca": b"other"}, "held"),
            "bank": self.cook(fresh, "bank", bank_manifest_sha256="b" * 64),
            "failed": self.cook(fresh, "failed", totals={"bundles": 1, "failed_bundles": 0, "failed_entries": 1}),
            "unverified": self.cook(fresh, "unverified", verification={"entries": 0, "failed": 0}),
            "bytes": self.cook(fresh, "bytes", parts=[{"file": "twilight523-cooked-1of1.zip", "sha256": "c" * 64}]),
            "missing": self.cook(fresh, "missing", parts=[{"file": "twilight523-cooked-1of1.zip", "sha256": "c" * 64}, {"file": "twilight523-cooked-2of2.zip", "sha256": "d" * 64}]),
            "place": self.cook({"cooked/v2/other/x.twca": b"x"}, "place"),
            "empty": self.cook({"cooked/v2/effects/effect_index.bin": b"i"}, "empty"),
        }
        for label, args in refused.items():
            with self.subTest(label):
                self.assertEqual(addon.main(self.addon_args("out-" + label, parts, *args)), 1)
        self.assertEqual(addon.main(self.addon_args("no-record", parts, *self.cook(fresh, "norec")[:2])), 1)


if __name__ == "__main__":
    unittest.main()
