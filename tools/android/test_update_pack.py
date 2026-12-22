"""Fixture tests for the over-the-air update identity (no Godot needed)."""
from dataclasses import replace
import hashlib
import json
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

import playtest_version_order as order
import update_pack


class UpdatePackTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / ".godot").mkdir()
        (self.root / "scripts/boot").mkdir(parents=True)
        (self.root / "project.godot").write_text('[application]\nconfig/version="523.1"\nrun/max_fps=30\n')
        (self.root / ".godot/global_script_class_cache.cfg").write_text("list=[]\n")
        (self.root / "scripts/boot/updater.gd").write_text("extends Node\n")

    def tearDown(self):
        self.temp.cleanup()

    def key(self):
        return update_pack.compat_key(self.root, "4.7.2.stable.official")

    def test_version_line_does_not_change_the_key(self):
        first = self.key()
        (self.root / "project.godot").write_text('[application]\nconfig/version="523.99"\nrun/max_fps=30\n')
        self.assertEqual(first, self.key())

    def test_settings_classes_updater_and_engine_change_the_key(self):
        first = self.key()
        for name, text in [("project.godot", '[application]\nrun/max_fps=60\n'), (".godot/global_script_class_cache.cfg", "list=[{}]\n"), ("scripts/boot/updater.gd", "extends Node\n#x\n")]:
            original = (self.root / name).read_text()
            (self.root / name).write_text(text)
            self.assertNotEqual(first, self.key(), name)
            (self.root / name).write_text(original)
        self.assertNotEqual(first, update_pack.compat_key(self.root, "4.8.stable"))

    def test_missing_input_refuses(self):
        (self.root / ".godot/global_script_class_cache.cfg").unlink()
        with self.assertRaises(SystemExit):
            self.key()

    def test_build_info_and_feed(self):
        update_pack.main(["--root", str(self.root), "build-info", "--version-code", "7", "--version-name", "523.7", "--commit", "abc", "--godot-version", "4.7.2"])
        info = json.loads((self.root / "build_info.json").read_text())
        self.assertEqual((info["version_code"], info["version_name"], info["commit"]), (7, "523.7", "abc"))
        pack = self.root / "x.pck"
        pack.write_bytes(b"pack-bytes")
        out = self.root / "update.json"
        update_pack.main(["--root", str(self.root), "feed", "--pack", str(pack), "--base-url", "https://h/r/", "--apk-url", "https://h/a.apk", "--output", str(out)])
        record = json.loads(out.read_text())
        self.assertEqual(record["file"], "twilight-update-7.pck")
        self.assertEqual(record["url"], "https://h/r/twilight-update-7.pck")
        self.assertEqual(record["size"], 10)
        self.assertEqual(record["sha256"], hashlib.sha256(b"pack-bytes").hexdigest())
        self.assertEqual(record["compat_key"], info["compat_key"])
        self.assertEqual(record["apk_url"], "https://h/a.apk")
        self.assertNotIn("new_apk_line", record)
        update_pack.main(["--root", str(self.root), "feed", "--pack", str(pack), "--base-url", "https://h/r/", "--apk-url", "https://h/a.apk",
                          "--unsealed", "--new-apk-line", "--output", str(out)])
        record = json.loads(out.read_text())
        self.assertIs(record["new_apk_line"], True)
        self.assertIs(record["sealed"], False)

    def test_version_code_must_be_positive(self):
        with self.assertRaises(SystemExit):
            update_pack.main(["--root", str(self.root), "build-info", "--version-code", "0", "--version-name", "x", "--commit", "c", "--godot-version", "4"])


class PlaytestVersionOrderTest(unittest.TestCase):
    def setUp(self):
        self.raw = json.dumps({"schema": "twilight-update-feed-v1", "version_code": 1225, "version_name": "523.1225",
                               "commit": "a" * 40, "compat_key": "b" * 64, "file": "twilight-update-1225.pck",
                               "size": 100, "sha256": "d" * 64}).encode()
        self.current = order.read_feed(self.raw)
        self.feed = {"name": "update.json", "state": "uploaded", "id": 71, "size": len(self.raw),
                     "digest": "sha256:" + hashlib.sha256(self.raw).hexdigest()}
        self.pack = {"name": self.current.name, "state": "uploaded", "size": self.current.size,
                     "digest": "sha256:" + self.current.sha}
        self.release = {"tag_name": order.TAG, "draft": False, "assets": [self.feed, self.pack]}

    def at_version(self, version):
        return replace(self.current, version=version, name=f"twilight-update-{version}.pck")

    def test_completion_order_cannot_downgrade_live_feed(self):
        get_asset = Mock(return_value=self.raw)
        self.assertEqual(order.publication_order(self.at_version(1224), self.release, get_asset), "superseded")
        self.assertEqual(order.publication_order(self.at_version(1226), self.release, get_asset), "advance")
        self.assertEqual(get_asset.call_args_list, [call(71), call(71)])

    def test_repeat_is_idempotent_but_same_version_different_bytes_fail(self):
        get_asset = Mock(return_value=self.raw)
        self.assertEqual(order.publication_order(self.current, self.release, get_asset), "already_current")
        with self.assertRaisesRegex(ValueError, "already uses different PCK bytes"):
            order.publication_order(replace(self.current, sha="e" * 64), self.release, get_asset)

    def test_stale_asset_response_and_inconsistent_live_pack_fail_closed(self):
        with self.assertRaisesRegex(ValueError, "feed does not match its release asset"):
            order.publication_order(self.at_version(1226), self.release, lambda _id: self.raw.replace(b'"a', b'"c'))
        for assets in ([self.feed], [self.feed, {**self.pack, "digest": "sha256:" + "0" * 64}]):
            with self.subTest(assets=assets), self.assertRaisesRegex(ValueError, "does not match its PCK release asset"):
                order.publication_order(self.at_version(1226), {**self.release, "assets": assets}, Mock(return_value=self.raw))

    def test_interrupted_first_publish_can_finish_without_overwriting_a_newer_pack(self):
        get_asset = Mock()
        without_feed = {**self.release, "assets": [self.pack]}
        self.assertEqual(order.publication_order(self.current, None, get_asset), "create")
        self.assertEqual(order.publication_order(self.current, {**self.release, "assets": []}, get_asset), "advance")
        self.assertEqual(order.publication_order(self.at_version(1224), without_feed, get_asset), "superseded")
        self.assertEqual(order.publication_order(self.current, without_feed, get_asset), "resume")
        self.assertEqual(order.publication_order(self.at_version(1226), without_feed, get_asset), "advance")
        with self.assertRaisesRegex(ValueError, "already uses different PCK bytes"):
            order.publication_order(replace(self.current, sha="e" * 64), without_feed, get_asset)
        get_asset.assert_not_called()

    def test_older_feed_resumes_an_uploaded_matching_pack(self):
        candidate = self.at_version(1226)
        staged = {**self.pack, "name": candidate.name}
        get_asset = Mock(return_value=self.raw)
        release = {**self.release, "assets": [*self.release["assets"], staged]}
        self.assertEqual(order.publication_order(candidate, release, get_asset), "resume")
        with self.assertRaisesRegex(ValueError, "already uses different PCK bytes"):
            order.publication_order(replace(candidate, sha="e" * 64), release, get_asset)
        self.assertEqual(order.publication_order(self.current, release, get_asset), "already_current")

    def feed_bytes(self, version, **fields):
        return json.dumps({**json.loads(self.raw), "version_code": version, "version_name": f"523.{version}",
                           "file": f"twilight-update-{version}.pck", **fields}).encode()

    def live(self, **fields):
        """The public release while its feed names version 1225 with these fields."""
        raw = self.feed_bytes(1225, **fields)
        feed = {**self.feed, "size": len(raw), "digest": "sha256:" + hashlib.sha256(raw).hexdigest()}
        return {**self.release, "assets": [feed, self.pack]}, Mock(return_value=raw)

    def test_only_a_sealed_build_with_a_new_ticket_reaches_players(self):
        old = Mock(return_value=b"old ticket")
        sealed = self.feed_bytes(1226, sealed=True)
        release, get_asset = self.live(sealed=True)
        self.assertEqual(order.player_action(sealed, b"new ticket", release, get_asset, old), "advance")
        old.assert_called_once_with("a" * 40)
        self.assertEqual(order.player_action(sealed, b"old ticket", release, get_asset, old), "held_same_ticket")
        # Phones that took an unsealed build get the next sealed one, whatever its ticket.
        release, get_asset = self.live(sealed=False)
        for ticket in (b"new ticket", b"old ticket"):
            self.assertEqual(order.player_action(sealed, ticket, release, get_asset, old), "advance")
        # A new APK line is published the same way; updater.gd then asks for its APK.
        self.assertEqual(order.player_action(self.feed_bytes(1226, sealed=True, compat_key="c" * 64), b"new ticket",
                                             release, get_asset, old), "advance")

    def test_unsealed_builds_never_reach_players(self):
        never = Mock()
        for fields in ({"sealed": False}, {}, {"sealed": "true"}, {"sealed": 1},
                       {"sealed": False, "new_apk_line": True, "compat_key": "c" * 64}):
            for release in (None, {**self.release, "assets": []}, self.release):
                with self.subTest(fields=fields, release=release):
                    self.assertEqual(order.player_action(self.feed_bytes(1226, **fields), b"new ticket", release,
                                                         never, never), "held_unsealed")
        never.assert_not_called()

    def test_sealed_publication_keeps_the_order_and_restart_rules(self):
        same = Mock(return_value=b"ticket")
        release, get_asset = self.live(sealed=True)
        self.assertEqual(order.player_action(self.feed_bytes(1224, sealed=True), b"ticket", release, get_asset, same), "superseded")
        # Running the publish job again after the feed went out finishes it.
        self.assertEqual(order.player_action(self.feed_bytes(1225, sealed=True), b"ticket", release, get_asset, same), "already_current")
        same.assert_not_called()
        staged = {**release, "assets": [*release["assets"], {**self.pack, "name": "twilight-update-1226.pck"}]}
        sealed = self.feed_bytes(1226, sealed=True)
        self.assertEqual(order.player_action(sealed, b"new ticket", staged, get_asset, same), "resume")
        for empty in (None, {**self.release, "assets": []}):
            self.assertIn(order.player_action(sealed, b"ticket", empty, Mock(), same), {"create", "advance"})
        # An unreadable published ticket stops the publication.
        with self.assertRaises(subprocess.CalledProcessError):
            order.player_action(sealed, b"ticket", release, get_asset, Mock(side_effect=subprocess.CalledProcessError(1, "gh")))

    def test_workflow_publishes_on_no_held_action(self):
        text = (Path(__file__).resolve().parents[2] / ".github/workflows/twilight-android-playtest-apk.yml").read_text()
        condition = text.split("- name: Publish to playtest-latest\n", 1)[1].split("        env:\n", 1)[0]
        self.assertEqual(re.findall(r"action == '(\w+)'", condition), ["create", "advance", "resume", "already_current"])
        # Every write to the public release is in that one step.
        self.assertEqual(text.count("gh release "), text.split("- name: Publish to playtest-latest\n", 1)[1].count("gh release "))

    def test_release_lookup_distinguishes_not_found_from_api_errors(self):
        def response(status, returncode, body):
            stdout = f"HTTP/2.0 {status} result\r\n\r\n".encode() + json.dumps(body).encode()
            return subprocess.CompletedProcess([], returncode, stdout=stdout)

        with patch.object(order.subprocess, "run", return_value=response(200, 0, self.release)):
            self.assertEqual(order.read_release("owner/repo"), self.release)
        with patch.object(order.subprocess, "run", return_value=response(404, 1, {"message": "Not Found"})):
            self.assertIsNone(order.read_release("owner/repo"))
        for status in (403, 429, 503):
            with patch.object(order.subprocess, "run", return_value=response(status, 1, {"message": "failed"})):
                with self.assertRaisesRegex(ValueError, f"HTTP {status}"):
                    order.read_release("owner/repo")


if __name__ == "__main__":
    unittest.main()
