import copy
import json
from pathlib import Path
import struct
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import published_startup as published
import replay_published_startup as replay
import startup_ota as ota
from build_startup_bakes import BUILD_SCHEMA, REQUIRED, write_archive
from test_startup_ota import write_pack


class PublishedArchiveFixture(unittest.TestCase):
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


class PublishedStartupTests(PublishedArchiveFixture):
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

    def test_an_archive_older_than_the_commit_is_refused_with_the_names(self):
        _, indexes = published.published_archives(self.raw, self.root, "startup-523.1187")
        # Only the producer keys moved: the products are the same.
        fresh = {name: {**row, "key": "c" * 64} for name, row in self.rows.items()}
        published.check_archive_is_current(indexes, fresh)
        with self.assertRaisesRegex(ValueError, r"older than this commit: 1 absent \['definitions_New'\], 0 changed"):
            published.check_archive_is_current(indexes, {**fresh, "definitions_New": fresh["optional_fixture"]})
        # selection_proof() lets an optional product differ; this check does not.
        fresh["optional_fixture"] = {**fresh["optional_fixture"], "sha256": "1" * 64}
        published.selection_proof(indexes, fresh)
        with self.assertRaisesRegex(ValueError, r"0 absent \[\], 1 changed \['optional_fixture'\]; .*--allow-older-seed"):
            published.check_archive_is_current(indexes, fresh)

    def test_a_product_this_build_did_not_make_is_refused_with_its_name(self):
        _, indexes = published.published_archives(self.raw, self.root, "startup-523.1187")
        fresh = {name: {**row, "key": "c" * 64} for name, row in self.rows.items() if name != "optional_fixture"}
        # selection_proof() leaves it out without a word.
        self.assertNotIn("optional_fixture", published.selection_proof(indexes, fresh)[self.index["index_sha256"]])
        published.check_archive_is_current(indexes, fresh)
        with self.assertRaisesRegex(ValueError, r"did not make 1 products .*\['optional_fixture'\]; seal again"):
            published.check_build_made_the_archive(indexes, fresh)
        published.check_build_made_the_archive(indexes, fresh, ["optional_fixture"])
        for wrong in ("native_item_templates", "no_such_product"):
            with self.subTest(wrong), self.assertRaisesRegex(ValueError, "still made or are not in the archive"):
                published.check_build_made_the_archive(indexes, fresh, ["optional_fixture", wrong])

    def with_changed(self, payloads, *, base=True):
        """The seed of a base archive and one with only `payloads`; its receipt."""
        entries = {}
        for name, payload in payloads.items():
            path = self.root / ("changed-" + name)
            path.write_bytes(payload)
            entries[name] = ({"key": "e" * 64, "sha256": ota.digest(payload), "bytes": len(payload)}, path)
        position = 2 if base else 1
        changed = write_archive(self.root / f"twilight523-startup-{position:02d}.zip", entries)
        archives = [self.index, changed] if base else [changed]
        return changed["index_sha256"], ota.encode({"schema": BUILD_SCHEMA, "source": self.source, "archives": archives})

    def current(self, **payloads):
        """The products of a commit after the base: other keys, `payloads` changed."""
        rows = {name: {**row, "key": "c" * 64} for name, row in self.rows.items()}
        return rows | {name: {"key": "c" * 64, "sha256": ota.digest(data), "bytes": len(data)} for name, data in payloads.items()}

    def test_a_base_seed_with_its_changed_products_covers_the_commit(self):
        payloads = {"optional_fixture": b"new contents", "definitions_New": b"new product", "native_item_templates": b"new templates"}
        index, raw = self.with_changed(payloads)
        pin, indexes = published.published_archives(raw, self.root, "startup-523.1187")
        fresh = self.current(**payloads)
        published.check_archive_is_current(indexes, fresh)
        proof = published.selection_proof(indexes, fresh)
        self.assertEqual(set(proof[index]), set(payloads))
        self.assertEqual({row["previous_key"] for row in proof[index].values()}, {"e" * 64})
        # A name that only got another key stays in the base; none is listed twice.
        self.assertEqual(set(proof[self.index["index_sha256"]]), self.rows.keys() - payloads.keys())
        self.assertEqual(sum(map(len, proof.values())), len(fresh))
        self.assertEqual([row["index_sha256"] for row in json.loads(pin)["archives"]], [self.index["index_sha256"], index])

    def test_a_base_seed_with_incomplete_or_older_changes_is_refused(self):
        payloads = {"optional_fixture": b"new contents", "definitions_New": b"new product"}
        fresh = self.current(**payloads)
        for label, held, problem in (
                ("changed product left out", {"definitions_New": b"new product"}, r"0 absent \[\], 1 changed \['optional_fixture'\]"),
                ("new product left out", {"optional_fixture": b"new contents"}, r"1 absent \['definitions_New'\], 0 changed"),
                ("older contents", {**payloads, "optional_fixture": b"old contents"}, r"0 absent \[\], 1 changed \['optional_fixture'\]"),
        ):
            with self.subTest(label):
                (self.root / "twilight523-startup-02.zip").unlink(missing_ok=True)
                _, raw = self.with_changed(held)
                _, indexes = published.published_archives(raw, self.root, "startup-523.1187")
                with self.assertRaisesRegex(ValueError, problem):
                    published.check_archive_is_current(indexes, fresh)

    def test_changed_products_that_replace_what_is_already_current_are_refused(self):
        # The later archive wins as a whole, also where the base was right.
        _, raw = self.with_changed({"optional_fixture": b"other contents"})
        _, indexes = published.published_archives(raw, self.root, "startup-523.1187")
        with self.assertRaisesRegex(ValueError, r"1 changed \['optional_fixture'\]"):
            published.check_archive_is_current(indexes, self.current())

    def test_the_same_contents_in_two_archives_are_refused(self):
        _, raw = self.with_changed({"optional_fixture": b"optional_fixture", "definitions_New": b"new product"})
        with self.assertRaisesRegex(ValueError, "overlapping published startup archives: optional_fixture"):
            published.published_archives(raw, self.root, "startup-523.1187")
        # Also when an archive between them holds other contents.
        row = self.rows["optional_fixture"]
        between = {**row, "sha256": "1" * 64}
        with self.assertRaisesRegex(ValueError, "same contents twice"):
            published.merged_archives({"1": {"x": row}, "2": {"x": between}, "3": {"x": row}})

    def test_changed_products_without_their_base_are_refused(self):
        self.archive.unlink()
        _, raw = self.with_changed({"optional_fixture": b"new contents"}, base=False)
        with self.assertRaisesRegex(ValueError, "incomplete or oversized"):
            published.published_archives(raw, self.root, "startup-523.1187")
        # Named in the receipt, but its ZIP is not there.
        self.archive.unlink()
        _, raw = self.with_changed({"optional_fixture": b"new contents"})
        with self.assertRaises(FileNotFoundError):
            published.published_archives(raw, self.root, "startup-523.1187")

    def test_an_archive_whose_products_differ_from_its_index_is_refused(self):
        _, raw = self.with_changed({"optional_fixture": b"new contents"})
        path = self.root / "twilight523-startup-02.zip"
        with ZipFile(path) as zipped:
            good = {name: zipped.read(name) for name in zipped.namelist()}
        member = "data/optional_fixture/0"
        for label, members, problem in (
                ("same", good, ""),
                ("other bytes", {**good, member: b"old contents"}, "product differs from its index: optional_fixture"),
                ("short", {**good, member: b"new"}, "lacks the listed product: optional_fixture"),
                ("missing", {name: data for name, data in good.items() if name != member}, "lacks the listed product: optional_fixture"),
                ("unlisted", {**good, "data/other/0": b"x"}, "does not list"),
        ):
            with self.subTest(label):
                with ZipFile(path, "w") as zipped:
                    for name, data in members.items():
                        zipped.writestr(name, data)
                receipt = json.loads(raw)
                receipt["archives"][1].update(archive_bytes=path.stat().st_size, archive_sha256=ota.sha256(path))
                if problem:
                    with self.assertRaisesRegex(ValueError, problem):
                        published.published_archives(ota.encode(receipt), self.root, "startup-523.1187")
                else:
                    published.published_archives(ota.encode(receipt), self.root, "startup-523.1187")

    def test_the_count_limit_counts_each_name_once(self):
        _, raw = self.with_changed({"optional_fixture": b"new contents"})
        with patch.object(ota, "MAX_FILES", len(self.rows)):
            published.published_archives(raw, self.root, "startup-523.1187")
        with patch.object(ota, "MAX_FILES", len(self.rows) - 1), self.assertRaisesRegex(ValueError, "incomplete or oversized"):
            published.published_archives(raw, self.root, "startup-523.1187")

    def test_replaced_contents_do_not_count_towards_the_size_limit(self):
        _, raw = self.with_changed({"optional_fixture": b"new contents"})
        together = sum(row["bytes"] for name, row in self.rows.items() if name != "optional_fixture") + len(b"new contents")
        with patch.object(ota, "MAX_PAYLOAD", together):
            published.published_archives(raw, self.root, "startup-523.1187")
        with patch.object(ota, "MAX_PAYLOAD", together - 1), self.assertRaisesRegex(ValueError, "incomplete or oversized"):
            published.published_archives(raw, self.root, "startup-523.1187")

    def test_the_receipt_names_the_addon_that_carries_the_archive(self):
        report = {"startup": [self.index["index_sha256"]], "parts": [{"file": "twilight523-addon-0123abcd-1of1.zip"}]}
        addon = published.named_addon("a8", report, self.raw)
        pin, _ = published.published_archives(self.raw, self.root, "startup-523.1187", addon)
        self.assertEqual(json.loads(pin)["addon"], {"name": "a8", "files": ["twilight523-addon-0123abcd-1of1.zip"]})
        with self.assertRaisesRegex(ValueError, "does not carry"):
            published.named_addon("a8", {**report, "startup": ["0" * 64]}, self.raw)
        for name, parts in (("A 8", report["parts"]), ("a8", []), ("a8", [{"file": "../other.zip"}]), ("a8", report["parts"] * 2)):
            with self.assertRaisesRegex(ValueError, "invalid startup add-on name"):
                published.named_addon(name, {**report, "parts": parts}, self.raw)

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


    def test_final_overlay_ignores_only_the_order_of_godot_caches(self):
        # 523 reseal 2026-12-08: staging the proof reordered these two caches.
        classes = [b'"class": &"A",\n"path": "res://a.gd"', b'"class": &"B",\n"path": "res://b.gd"',
                   b'"class": &"C",\n"path": "res://c.gd"']
        uids = [(11, b"res://a.gd"), (-7, b"res://b.tscn"), (5, b"res://c.png")]

        def class_cache(rows):
            return b"list=[{\n" + b"\n}, {\n".join(rows) + b"\n}]\n"

        def uid_cache(rows):
            return struct.pack("<I", len(rows)) + b"".join(struct.pack("<qi", uid, len(path)) + path for uid, path in rows)

        def pack(cls, uid, extra=None):
            members = {"scripts/runtime.gdc": b"runtime", ota.ORDER_FREE[0]: cls, ota.ORDER_FREE[1]: uid, **(extra or {})}
            return ota.Pack({name: (len(data), ota.digest(data)) for name, data in members.items()}, dict(members))

        pin, proof = b"released archives", b"independent proof"
        plain = pack(class_cache(classes), uid_cache(uids))
        seeded = {ota.SEED: pin, ota.PROOF: proof}
        reordered = pack(class_cache(classes[::-1]), uid_cache(uids[1:] + uids[:1]), seeded)
        self.assertNotEqual(reordered.members[ota.ORDER_FREE[0]], plain.members[ota.ORDER_FREE[0]])
        self.assertNotEqual(reordered.members[ota.ORDER_FREE[1]], plain.members[ota.ORDER_FREE[1]])
        published.verify_final(plain, reordered, pin, proof)
        ota.verify_included(plain, pack(class_cache(classes[::-1]), uid_cache(uids[::-1]), {ota.PROOF: proof}), proof)
        changed_class = classes[:2] + [b'"class": &"C",\n"path": "res://other.gd"']
        for label, final in (
                ("class entry", pack(class_cache(changed_class[::-1]), uid_cache(uids), seeded)),
                ("missing class", pack(class_cache(classes[:2]), uid_cache(uids), seeded)),
                ("duplicate class", pack(class_cache(classes + classes[:1]), uid_cache(uids), seeded)),
                ("uid value", pack(class_cache(classes), uid_cache([(12, b"res://a.gd")] + uids[1:]), seeded)),
                ("uid path", pack(class_cache(classes), uid_cache(uids[:2] + [(5, b"res://d.png")]), seeded)),
                ("other member", pack(class_cache(classes), uid_cache(uids), {**seeded, "scripts/runtime.gdc": b"changed"})),
                ("truncated uid", pack(class_cache(classes), uid_cache(uids)[:-1], seeded)),
        ):
            with self.subTest(label), self.assertRaises(ValueError):
                published.verify_final(plain, final, pin, proof)
        with self.assertRaisesRegex(ValueError, "exactly the verified proof"):
            ota.verify_included(plain, pack(class_cache(changed_class), uid_cache(uids), {ota.PROOF: proof}), proof)
        unread = ota.Pack(dict(reordered.members), {name: data for name, data in reordered.metadata.items() if name not in ota.ORDER_FREE})
        with self.assertRaisesRegex(ValueError, "was not read"):
            published.verify_final(plain, unread, pin, proof)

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


class PublicationGuardTests(PublishedArchiveFixture):
    def setUp(self):
        super().setUp()
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=Fixture", "-c", "user.email=fixture@example.com",
                        "commit", "-qm", "Fixture", "--allow-empty"], check=True)
        self.commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=self.root, text=True).strip()
        self.url = "https://github.com/example/game/releases/download/playtest-latest"
        plain = ReplayPublishedStartupTests().pack(1200, commit=self.commit)
        raw_pin, indexes = published.published_archives(self.raw, self.root, "startup-523.1187")
        selection = published.selection_proof(indexes, self.rows)
        self.ticket = {
            "schema": replay.SCHEMA,
            "source_tree_sha256": replay.source_tree(self.root),
            "runtime_sha256": replay.runtime_identity(plain),
            "verified_pck_sha256": "e" * 64,
            "reference": ota.pack_build(plain),
            "pin": json.loads(raw_pin),
            "proof": {
                "schema": published.SCHEMA,
                "pin_sha256": ota.digest(raw_pin),
                "engine": "4.7.2-stable (official)|" + "1" * 40,
                "build_sha256": ota.digest(plain.metadata[ota.BUILD_INFO]),
                "sources": {self.source: selection, "f" * 64: selection},
            },
            "producer_import": '[remap]\nuid="uid://fixed"\n',
        }
        self.plain = plain.metadata
        self.members = {**self.plain, ota.SEED: raw_pin, ota.PROOF: ota.encode(self.ticket["proof"])}
        self.feed_fields = {"schema": "twilight-update-feed-v1", **ota.pack_build(plain),
                            "file": "twilight-update-1200.pck", "url": self.url + "/twilight-update-1200.pck",
                            "sealed": True}
        self.update = self.root / "twilight-update.pck"
        self.feed = self.root / "update.json"
        self.ticket_path = self.root / replay.TICKET
        self.ticket_path.parent.mkdir(parents=True)
        self.ticket_path.write_bytes(ota.encode(self.ticket))

    def write_release(self, members, **feed_changes):
        write_pack(self.update, members)
        self.feed.write_bytes(ota.encode({**self.feed_fields, "size": self.update.stat().st_size,
                                          "sha256": ota.sha256(self.update), **feed_changes}))

    def verify_release(self, *, commit=None, apks=()):
        replay.verify_publication(self.root, self.update, self.feed, commit or self.commit, self.url, apks)

    def test_downloaded_artifacts_match_both_approved_selections(self):
        self.write_release(self.members)
        self.verify_release()
        apk = self.root / "game.apk"
        apk_members = {name: data for name, data in self.members.items()
                       if name.startswith(("scripts/", "data/")) or name in (ota.BUILD_INFO, ota.SEED)}
        with ZipFile(apk, "w") as zipped:
            for name, data in {**apk_members, replay.APK_PROOF: self.members[ota.PROOF]}.items():
                zipped.writestr("assets/" + name, data)
        self.verify_release(apks=[apk])
        with ZipFile(apk, "w") as zipped:
            for name, data in apk_members.items():
                zipped.writestr("assets/" + name, data)
        with self.assertRaisesRegex(ValueError, "APK is missing reviewed startup inputs"):
            self.verify_release(apks=[apk])

    def test_blocks_ordinary_or_stale_approval_even_with_valid_feed(self):
        for members, reason in (
            (self.plain, "missing its reviewed startup approval"),
            ({**self.members, ota.PROOF: b"{}"}, "does not match the reviewed handoff"),
            ({**self.members, "scripts/item.producer.gdc": b"unchanged runtime c0de"}, "differs from the verified startup handoff"),
        ):
            with self.subTest(reason=reason):
                self.write_release(members)
                with self.assertRaisesRegex(ValueError, reason):
                    self.verify_release()
        self.write_release(self.members)
        self.ticket["proof"]["sources"].pop("f" * 64)
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        with self.assertRaisesRegex(ValueError, "both reviewed startup source selections"):
            self.verify_release()

    def single_selection(self, bindings):
        self.ticket["proof"]["sources"].pop("f" * 64)
        if bindings is not None:
            self.ticket["proof"][published.BINDINGS] = bindings
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        self.write_release({**self.members, ota.PROOF: ota.encode(self.ticket["proof"])})

    def test_ticket_with_an_addon_name(self):
        def renamed(addon):
            pin = {**self.ticket["pin"], "addon": addon}
            return {**self.ticket, "pin": pin, "proof": {**self.ticket["proof"], "pin_sha256": ota.digest(ota.encode(pin))}}
        replay.validate_ticket(self.ticket)
        replay.validate_ticket(renamed({"name": "a8", "files": ["twilight523-addon-0123abcd-1of1.zip"]}))
        for addon in ({"name": "a8"}, {"name": "a8", "files": ["x.exe"]}, None):
            with self.assertRaisesRegex(ValueError, "invalid startup add-on name"):
                replay.validate_ticket(renamed(addon))

    def test_one_selection_publishes_when_pack_and_addon_keys_are_equal(self):
        self.single_selection({"pack": self.source, "pack_with_addons": self.source})
        self.verify_release()
        self.assertEqual(replay.ticket_from(self.root)["proof"][published.BINDINGS]["pack"], self.source)

    def test_one_selection_is_refused_unless_its_binding_is_proved(self):
        for bindings in (None, {"pack": self.source, "pack_with_addons": "f" * 64},
                         {"pack": "f" * 64, "pack_with_addons": "f" * 64},
                         {"pack": self.source, "pack_with_addons": self.source, "extra": self.source}):
            with self.subTest(bindings=bindings):
                self.setUp()
                self.single_selection(bindings)
                with self.assertRaisesRegex(ValueError, "both reviewed startup source selections"):
                    self.verify_release()

    def test_two_selections_do_not_take_a_binding(self):
        self.ticket["proof"][published.BINDINGS] = {"pack": self.source, "pack_with_addons": self.source}
        self.ticket_path.write_bytes(ota.encode(self.ticket))
        self.write_release({**self.members, ota.PROOF: ota.encode(self.ticket["proof"])})
        with self.assertRaisesRegex(ValueError, "both reviewed startup source selections"):
            self.verify_release()

    def test_sealed_publication_requires_the_sealed_feed_marker(self):
        for marker in (False, None):
            with self.subTest(marker=marker):
                self.write_release(self.members, sealed=marker)
                with self.assertRaisesRegex(ValueError, "mark the reviewed OTA as sealed"):
                    self.verify_release()

    def test_blocks_mismatched_feed_and_checkout(self):
        for key, value in (("sha256", "0" * 64), ("size", 1), ("commit", "0" * 40),
                           ("file", "other.pck"), ("url", "https://example.com/other.pck")):
            with self.subTest(key=key):
                self.write_release(self.members, **{key: value})
                with self.assertRaisesRegex(ValueError, "feed does not match"):
                    self.verify_release()
        self.write_release(self.members)
        with self.assertRaisesRegex(ValueError, "checkout does not match the workflow commit"):
            self.verify_release(commit="0" * 40)
        (self.root / "runtime.gd").write_text("extends Node\n")
        subprocess.run(["git", "add", "runtime.gd"], cwd=self.root, check=True)
        subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.com",
                        "commit", "-qm", "Change runtime"], cwd=self.root, check=True)
        new_head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=self.root, text=True).strip()
        with self.assertRaisesRegex(ValueError, "checkout does not match the reviewed startup handoff"):
            self.verify_release(commit=new_head)


class UnsealedPublicationTests(PublicationGuardTests):
    """Development builds publish the ordinary OTA when the ticket is stale."""

    def setUp(self):
        super().setUp()
        self.ordinary = {**self.plain, ota.PIN: b"{}\n"}

    def write_unsealed(self, members, **feed_changes):
        self.write_release(members, **{"sealed": False, **feed_changes})

    def verify_unsealed(self, *, commit=None, apks=()):
        replay.verify_unsealed(self.root, self.update, self.feed, commit or self.commit, self.url, apks)

    def apk(self, members, extra=None):
        apk = self.root / "unsealed.apk"
        apk.unlink(missing_ok=True)
        with ZipFile(apk, "w") as zipped:
            for name, data in members.items():
                if name.startswith(("scripts/", "data/")) or name in (ota.BUILD_INFO, ota.SEED):
                    zipped.writestr("assets/" + name, data)
            for name, data in (extra or {}).items():
                zipped.writestr("assets/" + name, data)
        return apk

    def test_ordinary_ota_of_this_commit_is_published_unsealed(self):
        self.write_unsealed(self.ordinary)
        self.verify_unsealed(apks=[self.apk(self.ordinary)])
        self.assertEqual(replay.seal_state(self.root), "published")
        (self.root / "runtime.gd").write_text("extends Node\n")
        subprocess.run(["git", "add", "runtime.gd"], cwd=self.root, check=True)
        subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.com",
                        "commit", "-qm", "Change runtime"], cwd=self.root, check=True)
        self.assertTrue(replay.seal_state(self.root).startswith("unsealed: "))

    def test_unsealed_publication_keeps_the_remaining_checks(self):
        for members, reason in (
            (self.members, "ordinary export without startup approval"),
            ({**self.ordinary, ota.PROOF: self.members[ota.PROOF]}, "ordinary export without startup approval"),
            ({**self.ordinary, ota.SEED: self.members[ota.SEED]}, "ordinary export without startup approval"),
            (self.plain, "seed pin and no startup proof"),
        ):
            with self.subTest(reason=reason):
                self.write_unsealed(members)
                with self.assertRaisesRegex(ValueError, reason):
                    self.verify_unsealed()
        other = ReplayPublishedStartupTests().pack(1200, commit="0" * 40)
        self.write_unsealed({**other.metadata, ota.PIN: b"{}\n"}, commit="0" * 40)
        with self.assertRaisesRegex(ValueError, "not built from the workflow commit"):
            self.verify_unsealed()
        for key, value in (("sealed", True), ("sha256", "0" * 64), ("size", 1), ("commit", "0" * 40),
                           ("file", "other.pck"), ("url", "https://example.com/other.pck")):
            with self.subTest(key=key):
                self.write_unsealed(self.ordinary, **{key: value})
                with self.assertRaisesRegex(ValueError, "feed does not match the exact unsealed OTA"):
                    self.verify_unsealed()
        self.write_unsealed(self.ordinary)
        with self.assertRaisesRegex(ValueError, "checkout does not match the workflow commit"):
            self.verify_unsealed(commit="0" * 40)
        with self.assertRaisesRegex(ValueError, "unsealed APK includes a startup approval"):
            self.verify_unsealed(apks=[self.apk(self.ordinary, {replay.APK_PROOF: self.members[ota.PROOF]})])
        changed = {**self.ordinary, "scripts/item.producer.gdc": b"other runtime code"}
        with self.assertRaisesRegex(ValueError, "APK producer member differs"):
            self.verify_unsealed(apks=[self.apk(changed)])

    def use_pack(self, code, compat):
        pack = ReplayPublishedStartupTests().pack(code, commit=self.commit, compat=compat)
        self.feed_fields.update(ota.pack_build(pack), file=f"twilight-update-{code}.pck",
                                url=f"{self.url}/twilight-update-{code}.pck")
        return {**pack.metadata, ota.PIN: b"{}\n"}

    def test_unsealed_ota_is_newly_stamped(self):
        self.write_unsealed(self.use_pack(1199, "d" * 64))
        with self.assertRaisesRegex(ValueError, "newly stamped"):
            self.verify_unsealed()

    def test_changed_compatibility_key_publishes_a_marked_new_apk_line(self):
        members = self.use_pack(1201, "c" * 64)
        apk_url = "https://example.com/TWILIGHT.apk"
        self.write_unsealed(members, apk_url=apk_url, new_apk_line=True)
        self.verify_unsealed()
        self.assertEqual(replay.apk_line(self.root, self.update), "new")
        for changes, reason in (({"apk_url": apk_url}, "mark a new APK line"),
                                ({"apk_url": apk_url, "new_apk_line": False}, "mark a new APK line"),
                                ({"new_apk_line": True}, "must link its APK"),
                                ({"apk_url": "http://example.com/a.apk", "new_apk_line": True}, "must link its APK")):
            with self.subTest(changes=changes):
                self.write_unsealed(members, **changes)
                with self.assertRaisesRegex(ValueError, reason):
                    self.verify_unsealed()

    def test_same_apk_line_must_not_claim_a_new_line(self):
        self.write_unsealed(self.ordinary)
        self.assertEqual(replay.apk_line(self.root, self.update), "same")
        self.write_unsealed(self.ordinary, new_apk_line=True)
        with self.assertRaisesRegex(ValueError, "mark a new APK line"):
            self.verify_unsealed()


class ReplayPublishedStartupTests(unittest.TestCase):
    def pack(self, code, *, uid=1, option=b"expected", imported_uid="old", producer_uid="fixed", compat="d" * 64,
             commit=None):
        version = f"523.{code}"
        text = version.encode()
        value = struct.pack("<II", 4, len(text)) + text + bytes(-len(text) % 4)

        def field(data):
            return struct.pack("<I", len(data)) + data

        build = ota.encode({"schema": "twilight-build-info-v1", "version_code": code,
                            "version_name": version, "commit": commit or f"{code:040x}", "compat_key": compat})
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

    def test_class_cache_order_is_free_but_its_entries_are_not(self):
        def classes(rows):
            return b"list=[{\n" + b"\n}, {\n".join(rows) + b"\n}]\n"

        def with_classes(pack, data):
            metadata = {**pack.metadata, ota.ORDER_FREE[0]: data}
            return ota.Pack({name: (len(value), ota.digest(value)) for name, value in metadata.items()}, metadata)

        rows = [b'"class": &"A",\n"path": "res://a.gd"', b'"class": &"B",\n"path": "res://b.gd"',
                b'"class": &"C",\n"path": "res://c.gd"']
        original = with_classes(self.pack(1191), classes(rows))
        reordered = with_classes(self.pack(1560), classes(rows[::-1]))
        self.assertNotEqual(original.members[ota.ORDER_FREE[0]], reordered.members[ota.ORDER_FREE[0]])
        self.assertEqual(replay.runtime_identity(original), replay.runtime_identity(reordered))
        changed = with_classes(self.pack(1560), classes(rows[:2] + [b'"class": &"C",\n"path": "res://other.gd"']))
        self.assertNotEqual(replay.runtime_identity(original), replay.runtime_identity(changed))
        missing = with_classes(self.pack(1560), classes(rows[:2]))
        self.assertNotEqual(replay.runtime_identity(original), replay.runtime_identity(missing))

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


class SelectionBindingTests(unittest.TestCase):
    def setUp(self):
        workspace = TemporaryDirectory()
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        self.descriptor = {"pack_id": "1" * 64, "tables": {"sha256": "A" * 64},
                           "bank": {"manifest_sha256": "2" * 64}, "ui": {"manifest_sha256": "3" * 64},
                           "lobby": {"manifest_sha256": "4" * 64}}
        (self.root / "source523_pack.json").write_text(json.dumps(self.descriptor))

    def key(self, sections):
        pins = {"tables": "a" * 64, **sections}
        return ota.digest(json.dumps(pins, sort_keys=True, separators=(",", ":")).encode())

    def test_key_matches_the_game_and_skips_presentation_sections(self):
        expected = self.key({"bank": "2" * 64, "ui": "3" * 64})
        self.assertEqual(published.selection_bindings(self.root), {"pack": expected, "pack_with_addons": expected})
        self.assertEqual(published.proof_bindings({expected: self.root})["pack"], expected)
        self.assertIsNone(published.proof_bindings({expected: self.root, "f" * 64: self.root}))

    def test_an_addon_that_changes_a_section_needs_both_selections(self):
        (self.root / "source523_addons.json").write_text(json.dumps(
            {"ui": {"pack_id": "1" * 64, "manifest_sha256": "5" * 64}}))
        bindings = published.selection_bindings(self.root)
        self.assertEqual(bindings["pack_with_addons"], self.key({"bank": "2" * 64, "ui": "5" * 64}))
        self.assertNotEqual(bindings["pack"], bindings["pack_with_addons"])
        for source in bindings.values():
            with self.assertRaisesRegex(ValueError, "give both selections"):
                published.proof_bindings({source: self.root})

    def test_an_addon_for_another_pack_does_not_change_the_key(self):
        (self.root / "source523_addons.json").write_text(json.dumps(
            {"ui": {"pack_id": "9" * 64, "manifest_sha256": "5" * 64}}))
        bindings = published.selection_bindings(self.root)
        self.assertEqual(bindings["pack"], bindings["pack_with_addons"])
