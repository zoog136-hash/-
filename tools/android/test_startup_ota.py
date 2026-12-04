"""Synthetic AndroidUpdatePack fixtures for release-only startup proof staging."""
from contextlib import redirect_stdout
import hashlib
from io import StringIO
import json
import os
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import startup_ota as ota
from build_startup_bakes import BAKE_SCHEMA, BUILD_SCHEMA, REQUIRED


def write_pack(path, members):
    base = 112
    payload = bytearray()
    entries = bytearray(ota.INT32.pack(len(members)))
    for name, value in sorted(members.items()):
        raw = name.encode()
        padded = raw + b"\0" * (-len(raw) % 4)
        entries += ota.INT32.pack(len(padded)) + padded
        entries += ota.PACK_ENTRY.pack(len(payload), len(value), hashlib.md5(value, usedforsecurity=False).digest(), 0)
        payload += value
    header = ota.PACK_HEADER.pack(b"GDPC", 4, 4, 7, 2, 2, base, base + len(payload))
    path.write_bytes(header.ljust(base, b"\0") + payload + entries)


class StartupOtaTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.ticket_path = self.root / "ticket.json"
        self.final = self.root / "out.pck"
        self.previous = {"version_code": 945, "version_name": "523.945", "commit": "a" * 40, "compat_key": "b" * 64}
        self.info = {**self.previous, "version_code": 946, "version_name": "523.946", "commit": "c" * 40}
        self.runtime = {
            "scripts/boot/startup_bake_pack.gdc": b"compiled script",
            "data/original.json": b"{}",
            ota.PROJECT: b"project settings",
            ota.PIN: b'{"index_sha256":"unchanged"}',
            ota.SEED: b"{}\n",
            ota.BUILD_INFO: ota.encode({"schema": "twilight-build-info-v1", **self.info}),
        }
        self.plain = self.root / "baseline.pck"
        write_pack(self.plain, self.runtime)
        self.proof = {
            "schema": ota.REUSE_SCHEMA, "source": "d" * 64,
            "engine": "4.7.2-stable (official)|" + "e" * 40,
            "index_sha256": "", "files": {
                "equipment_rules": {"previous_key": "f" * 64, "key": "1" * 64, "sha256": "2" * 64, "bytes": 61},
            },
        }
        self.ticket = {
            "schema": ota.SCHEMA, "previous": {**self.previous, "pck_sha256": "3" * 64},
            "candidate": ota.runtime_identity(ota.read_pack(self.plain)),
            "proof_sha256": ota.digest(ota.encode(self.proof)), "proof": self.proof,
        }

    def exporter(self, modify_selected=False):
        def exporter(root, godot, target, *, ordinary):
            members = self.runtime.copy()
            path = root / ota.PROOF
            if path.exists():
                members[ota.PROOF] = path.read_bytes()
                if modify_selected:
                    members["data/original.json"] = b'{"changed":true}'
            write_pack(target, members)
        return exporter

    def export(self, modify_selected=False):
        with patch.object(ota, "export_godot", side_effect=self.exporter(modify_selected)):
            return ota.export_ota(self.root, "godot", self.final, self.ticket_path)

    def test_includes_exact_approved_json_and_preserves_members(self):
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        status = self.export()
        self.assertEqual(status["status"], "included")
        self.assertEqual(status["previous_version"], "523.945")
        self.assertEqual(status["proof_sha256"], self.ticket["proof_sha256"])
        self.assertEqual(ota.read_pack(self.final).metadata[ota.PROOF], ota.encode(self.proof))
        self.assertFalse((self.root / ota.PROOF).exists())

    def test_missing_and_stale_ticket_keep_identical_plain_bytes(self):
        self.assertEqual(self.export()["status"], "omitted")
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())
        self.ticket["candidate"]["content_sha256"] = "0" * 64
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        result = self.export()
        self.assertEqual(result["status"], "rejected")
        self.assertIn("candidate PCK contents differ", result["reason"])
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_wrong_hash_or_changed_export_falls_back_to_plain(self):
        self.ticket["proof_sha256"] = "0" * 64
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        self.assertIn("proof SHA-256 does not match", self.export()["reason"])
        self.ticket["proof_sha256"] = ota.digest(ota.encode(self.proof))
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        self.assertIn("exactly the verified proof", self.export(modify_selected=True)["reason"])
        self.assertFalse((self.root / ota.PROOF).exists())
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_release_feed_uses_the_actual_previous_pck_version_and_hash(self):
        pck = self.root / "official.pck"
        manifest = {"schema": "twilight-build-info-v1", **self.previous}
        write_pack(pck, {**self.runtime, ota.BUILD_INFO: ota.encode(manifest)})
        feed = self.root / "update.json"
        record = {"schema": "twilight-update-feed-v1", **self.previous, "sha256": ota.sha256(pck),
                  "size": pck.stat().st_size}
        feed.write_bytes(ota.encode(record))
        self.assertEqual(ota.official_identity(feed, pck)["version_code"], 945)
        record["sha256"] = "0" * 64
        feed.write_bytes(ota.encode(record))
        with self.assertRaisesRegex(ValueError, "official feed"):
            ota.official_identity(feed, pck)
        record.update(sha256=ota.sha256(pck), version_code=944, version_name="523.944")
        feed.write_bytes(ota.encode(record))
        with self.assertRaisesRegex(ValueError, "build identity"):
            ota.official_identity(feed, pck)

    def test_prepare_and_export_ticket_with_only_native_item_templates(self):
        scene = ".godot/exported/133200997/export-" + "1" * 32 + "-Main.scn"
        uid_cache = ".godot/uid_cache.bin"
        self.runtime.update({scene: b"first scene", uid_cache: b"first uid"})
        write_pack(self.plain, self.runtime)
        pck = self.root / "official.pck"
        write_pack(pck, {**self.runtime, ota.BUILD_INFO: ota.encode({"schema": "twilight-build-info-v1", **self.previous})})
        feed = self.root / "update.json"
        feed.write_bytes(ota.encode({"schema": "twilight-update-feed-v1", **self.previous,
                                     "sha256": ota.sha256(pck), "size": pck.stat().st_size}))
        caches = [self.root / "old-cache", self.root / "new-cache"]
        template = b"same native templates"
        for cache, key in zip(caches, ("f" * 64, "1" * 64)):
            cache.mkdir()
            (cache / "native_item_templates.bin").write_bytes(template)
            (cache / "native_item_templates.json").write_bytes(ota.encode({
                "schema": BAKE_SCHEMA, "key": key, "bytes": len(template), "sha256": ota.digest(template),
            }))
        status = ota.make_ticket(SimpleNamespace(
            previous_feed=feed, previous_pack=pck, candidate_pack=self.plain,
            previous_cache=caches[0], candidate_cache=caches[1], previous_source=self.proof["source"],
            candidate_source=self.proof["source"], engine=self.proof["engine"], output=self.ticket_path,
            native_item_templates_only=True,
        ))
        self.assertEqual(status["entries"], 1)
        self.runtime.update({scene: b"other scene", uid_cache: b"other uid"})
        different_import = self.root / "other-import.pck"
        write_pack(different_import, self.runtime)
        self.assertNotEqual(ota.runtime_identity(ota.read_pack(different_import)),
                            ota.runtime_identity(ota.read_pack(self.plain)))
        self.assertEqual(self.export()["status"], "included")
        proof = json.loads(ota.read_pack(self.final).metadata[ota.PROOF])
        self.assertEqual(set(proof["files"]), {"native_item_templates"})
        self.assertEqual(proof["files"]["native_item_templates"]["sha256"], ota.digest(template))
        self.assertEqual(self.export(modify_selected=True)["status"], "rejected")
        self.runtime["data/original.json"] = b"[]"
        self.assertIn("candidate PCK contents differ", self.export()["reason"])
        self.runtime["data/original.json"] = b"{}"
        self.runtime[scene] = b"different length"
        self.assertIn("candidate PCK contents differ", self.export()["reason"])

    def test_changed_runtime_member_or_compat_key_invalidates_ticket(self):
        for name, value in (
            ("data/original.json", b"changed data"),
            (ota.BUILD_INFO, ota.encode({"schema": "twilight-build-info-v1", **self.info, "compat_key": "0" * 64})),
        ):
            with self.subTest(name=name):
                write_pack(self.final, {**self.runtime, name: value})
                with self.assertRaises(ValueError):
                    ota.validate_ticket(self.ticket, ota.read_pack(self.final))
        write_pack(self.final, {**self.runtime, ota.BUILD_INFO: ota.encode({
            "schema": "twilight-build-info-v1", **self.info, "version_code": 947, "version_name": "523.947",
        })})
        self.assertEqual(ota.validate_ticket(self.ticket, ota.read_pack(self.final)), ota.encode(self.proof))

    def item_template_fixture(self):
        old_file = self.root / "previous.pck"
        self.runtime.update({
            "scripts/ui/renewal_hud.gdc": b"new UI",
            "scripts/quests/source_dummy523.gdc": b"exclusions",
            ".godot/uid_cache.bin": b"uids",
        })
        write_pack(self.plain, self.runtime)
        old = {**self.runtime, "scripts/ui/renewal_hud.gdc": b"old UI",
               ota.BUILD_INFO: ota.encode({"schema": "twilight-build-info-v1", **self.previous})}
        write_pack(old_file, old)
        old_feed = self.root / "previous-feed.json"
        old_feed.write_bytes(ota.encode({"schema": "twilight-update-feed-v1", **self.previous,
                                        "sha256": ota.sha256(old_file), "size": old_file.stat().st_size}))
        shell_file = self.root / "shell.pck"
        shell_build = {**self.previous, "version_code": 943, "version_name": "523.943"}
        write_pack(shell_file, {**old, "data/shell_only.json": b"{}",
                                ota.BUILD_INFO: ota.encode({"schema": "twilight-build-info-v1", **shell_build})})
        shell = ota.read_pack(shell_file)
        source = self.root / "original-selection"
        source.mkdir()
        (source / "source.zip").write_bytes(b"original")
        (source / "source523_pack.json").write_bytes(ota.encode({
            "tables": {"path": "source.zip", "sha256": ota.sha256(source / "source.zip")},
        }))
        original = ota.template_original_key(source)
        payload = b"native templates"
        caches = [self.root / "old-templates", self.root / "new-templates"]
        for cache, pack in zip(caches, (old_file, self.plain)):
            cache.mkdir()
            (cache / "native_item_templates.json").write_bytes(ota.encode({
                "schema": BAKE_SCHEMA, "key": ota.template_runtime_key(shell.members | ota.read_pack(pack).members, original),
                "bytes": len(payload), "sha256": ota.digest(payload),
            }))
            (cache / "native_item_templates.bin").write_bytes(payload)
        args = SimpleNamespace(previous_feed=old_feed, previous_pack=old_file, candidate_pack=self.plain,
                               base_pack=shell_file, source523_pack=source, source=self.proof["source"],
                               output=self.ticket_path)
        return args, caches

    def two_template_predecessors(self):
        args, caches = self.item_template_fixture()
        args.earlier_feed = self.root / "earlier-feed.json"
        args.earlier_pack = self.root / "earlier.pck"
        info = {**self.previous, "version_code": 944, "version_name": "523.944", "commit": "f" * 40}
        write_pack(args.earlier_pack, {**self.runtime, "scripts/ui/renewal_hud.gdc": b"earlier UI",
                                      ota.BUILD_INFO: ota.encode({"schema": "twilight-build-info-v1", **info})})
        args.earlier_feed.write_bytes(ota.encode({
            "schema": "twilight-update-feed-v1", **info,
            "sha256": ota.sha256(args.earlier_pack), "size": args.earlier_pack.stat().st_size,
        }))
        compiled = {944: self.root / "earlier-cache", 945: caches[0], 946: caches[1]}
        compiled[944].mkdir()
        name = "native_item_templates"
        shutil.copyfile(caches[0] / (name + ".bin"), compiled[944] / (name + ".bin"))
        row = json.loads((caches[0] / (name + ".json")).read_bytes())
        members = ota.read_pack(args.base_pack).members | ota.read_pack(args.earlier_pack).members
        row["key"] = ota.template_runtime_key(members, ota.template_original_key(args.source523_pack))
        (compiled[944] / (name + ".json")).write_bytes(ota.encode(row))

        def compile_cache(options, candidate, source, work):
            self.assertEqual(options.previous_pack, args.base_pack)
            self.assertEqual(source, args.source)
            self.assertFalse(any(work.iterdir()))
            return compiled[ota.pack_build(candidate)["version_code"]], self.proof["engine"], 50

        return args, compiled, compile_cache

    def test_two_predecessors_require_independently_verified_equal_bytes(self):
        args, caches, compile_cache = self.two_template_predecessors()
        with patch.object(ota, "compile_startup_cache", side_effect=compile_cache) as compiler:
            ota.make_template_ticket(args)
        self.assertEqual(compiler.call_count, 3)
        ticket = ota.ticket_from_file(args.output)
        self.assertEqual(ticket["proof"]["schema"], ota.ITEM_TEMPLATE_REUSE_SCHEMA)
        self.assertEqual(ticket["earlier"], ota.official_identity(args.earlier_feed, args.earlier_pack))
        self.assertEqual(ticket["proof"]["build_sha256"], ota.digest(self.runtime[ota.BUILD_INFO]))
        row = ticket["proof"]["files"]["native_item_templates"]
        self.assertEqual(row["earlier_key"], json.loads((caches[944] / "native_item_templates.json").read_bytes())["key"])
        self.assertEqual(len({row["previous_key"], row["earlier_key"], row["key"]}), 3)
        self.assertEqual(self.export()["status"], "included")
        verify = SimpleNamespace(**{**vars(args), "ticket": args.output, "plain": self.plain, "pack": self.final})
        self.assertEqual(ota.verify_ota(verify)["status"], "verified")
        verify.earlier_feed, verify.earlier_pack = None, None
        with self.assertRaisesRegex(ValueError, "additional release does not match"):
            ota.verify_ota(verify)

        row["earlier_key"] = row["previous_key"]
        with self.assertRaisesRegex(ValueError, "invalid startup proof row"):
            ota.proof_bytes(ticket["proof"])

    def test_two_predecessors_do_not_approve_same_size_changed_output(self):
        args, caches, compile_cache = self.two_template_predecessors()
        path = caches[944] / "native_item_templates.bin"
        path.write_bytes(path.read_bytes().upper())
        pointer = path.with_suffix(".json")
        pointer.write_bytes(ota.encode({**json.loads(pointer.read_bytes()), "sha256": ota.sha256(path)}))
        with patch.object(ota, "compile_startup_cache", side_effect=compile_cache), self.assertRaisesRegex(
                ValueError, "did not produce identical item template bytes"):
            ota.make_template_ticket(args)
        self.assertFalse(args.output.exists())

    def test_private_release_can_prove_templates_with_no_previous_seed(self):
        args, caches = self.item_template_fixture()
        boots = []

        def compile_cache(options, candidate, source, work):
            self.assertEqual(source, args.source)
            self.assertFalse(any(work.iterdir()))
            self.assertEqual(options.previous_pack, args.base_pack)
            previous = options.candidate_pack == args.previous_pack
            boots.append(work)
            self.assertEqual(ota.pack_build(candidate), self.previous if previous else self.info)
            if not previous:
                self.assertNotEqual(boots[0], work)
            return caches[not previous], self.proof["engine"], 50

        with patch.object(ota, "compile_startup_cache", side_effect=compile_cache):
            status = self.release(args, templates_only=True)
        self.assertEqual(status["status"], "included")
        self.assertEqual(status["entries"], 1)
        self.assertEqual(len(boots), 2)
        final = ota.read_pack(self.final)
        self.assertEqual(final.metadata[ota.SEED], b"{}\n")
        self.assertEqual(set(json.loads(final.metadata[ota.PROOF])["files"]), {"native_item_templates"})

    def test_exact_item_template_ticket_rejects_any_changed_candidate_member(self):
        args, caches = self.item_template_fixture()
        versions = [(p, self.proof["engine"], 50) for p in caches]
        with patch.object(ota, "compile_startup_cache", side_effect=versions):
            ota.make_template_ticket(args)
        ticket = ota.ticket_from_file(args.output)
        self.assertEqual(ticket["scope"], ota.EXACT_ITEM_TEMPLATE_SCOPE)
        for name, new in (("scripts/ui/renewal_hud.gdc", b"Old uI"),
                          ("scripts/quests/source_dummy523.gdc", b"Exclusions"),
                          (".godot/uid_cache.bin", b"UIDs"),
                          (ota.BUILD_INFO, self.runtime[ota.BUILD_INFO].replace(b"c" * 40, b"d" * 40))):
            with self.subTest(name=name):
                self.assertEqual(len(new), len(self.runtime[name]))
                write_pack(self.final, {**self.runtime, name: new})
                with self.assertRaisesRegex(ValueError, "candidate PCK contents differ"):
                    ota.validate_ticket(ticket, ota.read_pack(self.final))

    def test_rejects_same_size_item_bytes_and_stale_producer_key(self):
        args, caches = self.item_template_fixture()
        candidate = caches[1] / "native_item_templates.bin"
        expected = candidate.read_bytes()
        variants = [(p, self.proof["engine"], 50) for p in caches]
        candidate.write_bytes(expected.upper())
        with patch.object(ota, "compile_startup_cache", side_effect=variants), self.assertRaisesRegex(
                ValueError, "bytes do not match"):
            ota.make_template_ticket(args)
        meta = caches[1] / "native_item_templates.json"
        measured = json.loads(meta.read_bytes())
        meta.write_bytes(ota.encode({**measured, "sha256": ota.sha256(candidate)}))
        with patch.object(ota, "compile_startup_cache", side_effect=variants), self.assertRaisesRegex(
                ValueError, "identical native item template bytes"):
            ota.make_template_ticket(args)
        candidate.write_bytes(expected)
        meta.write_bytes(ota.encode({**measured, "key": "0" * 64}))
        with patch.object(ota, "compile_startup_cache", side_effect=variants), self.assertRaisesRegex(
                ValueError, "does not match the scripts and data"):
            ota.make_template_ticket(args)
        tables = args.source523_pack / "source.zip"
        tables.write_bytes(tables.read_bytes().upper())
        with patch.object(ota, "compile_startup_cache") as compile_cache, self.assertRaisesRegex(
                ValueError, "do not match the selected archive"):
            ota.make_template_ticket(args)
        compile_cache.assert_not_called()
        self.assertFalse(args.output.exists())

    def installed_fixture(self, *, corrupt_first=False):
        source = "d" * 64
        installed = self.root / "selection"
        cache = self.root / "cache"
        cache.mkdir()
        archives = []
        names = sorted(REQUIRED)
        for index, group in enumerate((names[::2], names[1::2])):
            rows = {}
            for name in group:
                body = name.encode()
                meta = {"key": "1" * 64, "sha256": ota.digest(body), "bytes": len(body)}
                old_key = "2" * 64 if index == 0 else meta["key"]
                rows[name] = {**meta, "key": old_key}
                (cache / (name + ".bin")).write_bytes(body)
                (cache / (name + ".json")).write_bytes(ota.encode({"schema": BAKE_SCHEMA, **meta}))
            manifest = ota.encode({"schema": "twilight.current523.startup-bakes.v1", "files": rows})
            index_sha = ota.digest(manifest)
            shard = installed / "startup_bakes" / index_sha
            shard.mkdir(parents=True)
            (shard / "startup_bakes.json").write_bytes(manifest)
            for name in rows:
                # Same size, different bytes are ineligible even with a pinned index.
                body = b"x" * len(name) if corrupt_first and name == names[0] else name.encode()
                (shard / (name + ".bin")).write_bytes(body)
            archives.append({"archive_sha256": str(index) * 64, "index_sha256": index_sha, "archive_bytes": 100})
        previous_members = {**self.runtime,
                            ota.BUILD_INFO: ota.encode({"schema": "twilight-build-info-v1", **self.previous}),
                            ota.SEED: ota.encode({"schema": BUILD_SCHEMA, "source": source, "archives": archives})}
        previous = self.root / "previous.pck"
        write_pack(previous, previous_members)
        feed = self.root / "feed.json"
        feed.write_bytes(ota.encode({"schema": "twilight-update-feed-v1", **self.previous,
                                     "size": previous.stat().st_size, "sha256": ota.sha256(previous)}))
        args = SimpleNamespace(previous_feed=feed, previous_pack=previous, previous_install=installed,
                               candidate_pack=self.plain, source=source, output=self.ticket_path)
        return args, cache, previous_members

    def test_installed_proof_binds_the_previous_pin_and_exact_candidate(self):
        args, cache, previous_members = self.installed_fixture(corrupt_first=True)
        with patch.object(ota, "compile_ota_cache", return_value=(cache, self.proof["engine"], 50)) as compile_cache:
            self.assertEqual(ota.make_installed_ticket(args)["entries"], len(REQUIRED) - 1)
            with self.assertRaisesRegex(ValueError, "current original selection"):
                ota.make_installed_ticket(SimpleNamespace(**{**vars(args), "source": "0" * 64}))
            compile_cache.assert_called_once()
        self.assertEqual(self.export()["status"], "included")
        final = ota.read_pack(self.final)
        self.assertEqual(final.metadata[ota.SEED], b"{}\n")
        receipt = json.loads(final.metadata[ota.PROOF])
        rows = {name: row for group in receipt["indexes"].values() for name, row in group.items()}
        self.assertNotIn(min(REQUIRED), rows)
        self.assertTrue(any(row["key"] == row["previous_key"] for row in rows.values()))
        self.assertTrue(any(row["key"] != row["previous_key"] for row in rows.values()))
        verify_args = SimpleNamespace(ticket=self.ticket_path, plain=self.plain, pack=self.final,
                                      previous_feed=args.previous_feed, previous_pack=args.previous_pack)
        self.assertEqual(ota.verify_ota(verify_args)["status"], "verified")
        wrong = self.root / "wrong-previous.pck"
        write_pack(wrong, {**previous_members, "data/original.json": b"[]"})
        with self.assertRaisesRegex(ValueError, "official feed"):
            ota.verify_ota(SimpleNamespace(**{**vars(verify_args), "previous_pack": wrong}))
        self.runtime[ota.BUILD_INFO] = ota.encode({"schema": "twilight-build-info-v1", **self.info,
                                                  "version_code": 947, "version_name": "523.947"})
        self.assertIn("exact ordinary OTA build", self.export()["reason"])
        self.assertNotIn(ota.PROOF, ota.read_pack(self.final).members)

    def release(self, inputs=None, *, change_export=False, templates_only=False):
        checkout = self.root / "checkout"
        checkout.mkdir(exist_ok=True)
        status = self.root / "status.json"
        cmd = ["release", "--root", str(checkout), "--output", str(self.final), "--status", str(status)]
        if inputs is not None:
            sources = self.root / "original-selection"
            sources.mkdir(exist_ok=True)
            cmd += ["--previous-feed", str(inputs.previous_feed), "--previous-pack", str(inputs.previous_pack),
                    "--source523-pack", str(sources), "--source", inputs.source]
            cmd += (["--prove-item-templates", "--base-pack", str(inputs.base_pack)] if templates_only
                    else ["--previous-install", str(inputs.previous_install)])
        with patch.object(ota, "export_godot", side_effect=self.exporter(change_export)) as exporter, redirect_stdout(StringIO()):
            self.assertEqual(ota.main(cmd), 0)
        self.assertTrue(all(call.kwargs["ordinary"] for call in exporter.call_args_list))
        receipt = json.loads(status.read_bytes())
        self.assertEqual(receipt["pck_sha256"], ota.sha256(self.final))
        self.assertEqual(receipt["pck_bytes"], self.final.stat().st_size)
        self.assertEqual(receipt["plain_pck_sha256"], ota.sha256(self.plain))
        self.assertFalse((checkout / ota.PROOF).exists())
        self.assertEqual(exporter.call_count, 2 if receipt["status"] == "included" or change_export else 1)
        return receipt

    def test_public_release_ignores_the_checked_in_ticket(self):
        checked_in = self.root / "checkout" / ota.DEFAULT_TICKET
        checked_in.parent.mkdir(parents=True)
        checked_in.write_bytes(ota.encode(self.ticket))
        with patch.object(ota, "compile_ota_cache") as compile_cache:
            receipt = self.release()
        compile_cache.assert_not_called()
        self.assertEqual(receipt["reason"], "private_inputs_missing")
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_ordinary_export_does_not_inherit_a_private_seed_pin(self):
        with patch.dict(os.environ, {ota.SEED_PIN_ENV: "private-pin.json"}):
            with patch.object(ota.subprocess, "run") as run:
                ota.export_godot(self.root, "godot", self.final, ordinary=True)
                self.assertNotIn(ota.SEED_PIN_ENV, run.call_args.kwargs["env"])
                ota.export_godot(self.root, "godot", self.final, ordinary=False)
                self.assertEqual(run.call_args.kwargs["env"][ota.SEED_PIN_ENV], "private-pin.json")

    def test_invalid_original_selection_keeps_the_plain_ota(self):
        args, _, _ = self.installed_fixture()
        original = self.root / "original-selection"
        original.mkdir()
        (original / "source523_pack.json").write_text("{}")
        with patch.object(ota, "run_startup_tool") as run_godot:
            receipt = self.release(args)
        run_godot.assert_not_called()
        self.assertEqual(receipt["stage"], "prepare_private_proof")
        self.assertEqual(receipt["reason"], "invalid original resource selection descriptor")
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_release_makes_a_fresh_proof_from_each_exact_candidate(self):
        args, cache, _ = self.installed_fixture()

        def compile_candidate(options, candidate, source, work):
            self.assertEqual(options.candidate_pack.read_bytes(), self.plain.read_bytes())
            self.assertEqual(ota.pack_build(candidate), self.info)
            self.assertEqual(source, args.source)
            self.assertFalse(work.is_relative_to(self.root / "checkout"))
            return cache, self.proof["engine"], 50

        with patch.object(ota, "compile_ota_cache", side_effect=compile_candidate) as compile_cache:
            first = self.release(args)
            self.assertEqual(first["status"], "included")
            self.assertEqual(first["entries"], len(REQUIRED))
            self.assertEqual(first["unseeded_headless_first_move_ms"], 50)
            final = ota.read_pack(self.final)
            proof = final.metadata[ota.PROOF]
            self.assertEqual(first["proof_sha256"], ota.digest(proof))
            self.assertEqual(json.loads(proof)["build_sha256"], ota.digest(self.runtime[ota.BUILD_INFO]))
            ota.verify_included(ota.read_pack(self.plain), final, proof)
            self.info.update(version_code=947, version_name="523.947")
            self.runtime[ota.BUILD_INFO] = ota.encode({"schema": "twilight-build-info-v1", **self.info})
            write_pack(self.plain, self.runtime)
            second = self.release(args)
            self.assertEqual(second["status"], "included")
            self.assertNotEqual(second["proof_sha256"], first["proof_sha256"])
            self.assertEqual(compile_cache.call_count, 2)

    def test_missing_or_modified_predecessor_keeps_the_plain_ota(self):
        args, _, previous_members = self.installed_fixture()
        with patch.object(ota, "compile_ota_cache") as compile_cache:
            args.previous_pack.unlink()
            receipt = self.release(args)
            self.assertEqual(receipt["missing_inputs"], ["previous_pack"])
            write_pack(args.previous_pack, {**previous_members, "data/original.json": b"[]"})
            receipt = self.release(args)
        compile_cache.assert_not_called()
        self.assertEqual(receipt["stage"], "prepare_private_proof")
        self.assertIn("official feed", receipt["reason"])
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_modified_or_missing_seed_rejects_the_whole_fresh_proof(self):
        args, cache, _ = self.installed_fixture(corrupt_first=True)
        with patch.object(ota, "compile_ota_cache", return_value=(cache, self.proof["engine"], 50)):
            receipt = self.release(args)
            self.assertIn("payload does not match", receipt["reason"])
            self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())
            for manifest in args.previous_install.glob("startup_bakes/*/startup_bakes.json"):
                manifest.unlink()
            receipt = self.release(args)
            self.assertIn("pinned installed startup shard is missing", receipt["reason"])
            self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_changed_proof_export_falls_back_to_the_verified_plain_bytes(self):
        args, cache, _ = self.installed_fixture()
        with patch.object(ota, "compile_ota_cache", return_value=(cache, self.proof["engine"], 50)):
            receipt = self.release(args, change_export=True)
        self.assertEqual(receipt["stage"], "verify_final_ota")
        self.assertEqual(receipt["status"], "rejected")
        self.assertEqual(self.final.read_bytes(), self.plain.read_bytes())

    def test_corrupt_pck_fails_member_scan(self):
        data = bytearray(self.plain.read_bytes())
        data[112] ^= 1
        self.final.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "corrupt Godot PCK member"):
            ota.read_pack(self.final)


if __name__ == "__main__":
    unittest.main()
