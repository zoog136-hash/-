#!/usr/bin/env python3
import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools" / "android"))
import compare_bake_keys as tool  # noqa: E402


def write_store(root: Path, models: dict) -> Path:
    bake = root / "godot" / "app_userdata" / "Project" / tool.BAKE_DIR
    bake.mkdir(parents=True)
    for name, (key, digest) in models.items():
        (bake / (name + ".json")).write_text(json.dumps({"key": key, "sha256": digest, "bytes": 1}))
    (bake / "notes.json").write_text("[]")
    (bake / "broken.json").write_text("{")
    return root


class CompareBakeKeysTest(unittest.TestCase):
    def test_classifies_each_model(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = write_store(Path(tmp) / "base", {
                "same": ("k1", "s1"), "stale": ("k2", "s2"), "rekeyed": ("k3", "s3"),
                "changed": ("k4", "s4"), "gone": ("k5", "s5")})
            head = write_store(Path(tmp) / "head", {
                "same": ("k1", "s1"), "stale": ("k2", "OTHER"), "rekeyed": ("k3b", "s3"),
                "changed": ("k4b", "s4b"), "new": ("k6", "s6")})
            result = tool.compare(tool.read_store(base), tool.read_store(head))
            self.assertEqual(result, {"stale": ["stale"], "rekeyed_same_bytes": ["rekeyed"],
                                      "changed": ["changed"], "only_base": ["gone"], "only_head": ["new"]})
            out = io.StringIO()
            with redirect_stdout(out):
                self.assertEqual(tool.main([str(base), str(head)]), 1)
            self.assertIn("STALE (same key, other bytes): stale", out.getvalue())

    def test_clean_pair_passes_and_accepts_bake_dir(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = write_store(Path(tmp) / "base", {"a": ("k", "s"), "b": ("k2", "s2")})
            head = write_store(Path(tmp) / "head", {"a": ("k", "s"), "b": ("k3", "s3")})
            out = io.StringIO()
            with redirect_stdout(out):
                code = tool.main([str(tool.bake_dir(base)), str(head), "--json"])
            self.assertEqual(code, 0)
            self.assertEqual(json.loads(out.getvalue())["changed"], ["b"])

    def test_empty_store_is_an_error(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = write_store(Path(tmp) / "base", {"a": ("k", "s")})
            empty = Path(tmp) / "empty"
            empty.mkdir()
            self.assertEqual(tool.main([str(base), str(empty)]), 2)


if __name__ == "__main__":
    unittest.main()
