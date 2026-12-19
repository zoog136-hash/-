"""slim_bank_candidates.py turns a bank built before PR #1895 into the bank
the current builder writes, byte for byte, without the original files."""
import contextlib
import io
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lineagem_original"))
sys.path.insert(0, str(ROOT / "tests"))
import build_reference_sp2_bank as bank  # noqa: E402
import slim_bank_candidates as slim  # noqa: E402
from test_reference_sp2_bank import fixture  # noqa: E402


def tree(root: Path) -> dict:
    return {str(path.relative_to(root)): path.read_bytes() for path in sorted(root.rglob("*")) if path.is_file()}


class SlimBankCandidatesTest(unittest.TestCase):
    def build(self, root: Path, name: str, split: bool) -> Path:
        metadata, request, text, raw = fixture()
        requests = root / "requests.jsonl"
        requests.write_text(json.dumps(request) + "\n")
        spr_root = root / "spr"
        spr_root.mkdir(exist_ok=True)
        (spr_root / "list_fixture.spr").write_bytes(text.encode("cp949"))
        original_root = root / "originals"
        for member in metadata["identities"]:
            path = original_root / member
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(raw)
        args = bank.argparse.Namespace(metadata=root, requests=requests, output=root / name, plan_only=False,
                                       original_root=original_root, spr_root=spr_root, dependency_index=None)
        patches = [mock.patch.object(bank, "load_metadata", return_value=metadata)]
        if not split:
            patches.append(mock.patch.object(bank, "split_candidate_audit", side_effect=lambda record: (record, None)))
        with contextlib.ExitStack() as stack, contextlib.redirect_stdout(io.StringIO()):
            for patch in patches:
                stack.enter_context(patch)
            summary = bank.build(args)
        self.assertEqual(summary["counts"]["compiled_actions"], 1)
        return args.output

    def test_existing_bank_becomes_the_current_builder_output_byte_for_byte(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            old = self.build(root, "old", split=False)
            new = self.build(root, "new", split=True)
            self.assertFalse((old / "audit").exists(), "the pre-#1895 bank has no audit store")
            self.assertNotEqual(tree(old), tree(new))
            # add_static_pictures.py keeps the pre-static manifest beside the bank.
            for output in (old, new):
                shutil.copyfile(output / "manifest.json", output / "manifest.actions-only.json")
            result = slim.slim_bank(old)
            self.assertEqual(result["slimmed_actions"], 1)
            self.assertEqual(result["manifests"]["manifest.json"]["updated_actions"], 1)
            self.assertEqual(result["manifests"]["manifest.actions-only.json"]["updated_actions"], 1)
            old_tree, new_tree = tree(old), tree(new)
            self.assertEqual(sorted(old_tree), sorted(new_tree))
            for name in new_tree:
                self.assertEqual(old_tree[name], new_tree[name], name)

    def test_refuses_a_second_run_and_foreign_json_form(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            output = self.build(root, "old", split=False)
            slim.slim_bank(output)
            before = tree(output)
            with self.assertRaisesRegex(ValueError, "already has audit"):
                slim.slim_bank(output)
            self.assertEqual(tree(output), before)
            other = self.build(root, "pretty", split=False)
            manifest = json.loads((other / "manifest.json").read_text())
            (other / "manifest.json").write_text(json.dumps(manifest, indent=1))
            with self.assertRaisesRegex(ValueError, "not in the builder's JSON form"):
                slim.slim_bank(other)
            self.assertFalse((other / "audit").exists())

    def test_action_pin_mismatch_leaves_the_bank_untouched(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            output = self.build(root, "old", split=False)
            manifest = json.loads((output / "manifest.json").read_bytes())
            entry = next(iter(next(iter(manifest["actors"].values())).values()))
            entry["sha256"] = "0" * 64
            (output / "manifest.json").write_bytes(slim.ordered_bytes(manifest))
            before = tree(output)
            with self.assertRaisesRegex(ValueError, "differs from the manifest"):
                slim.slim_bank(output)
            self.assertEqual(tree(output), before)


if __name__ == "__main__":
    unittest.main()
