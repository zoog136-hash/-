import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
import bake_producer_impact as impact  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..")


class BakeProducerImpactTest(unittest.TestCase):
    def setUp(self):
        with open(os.path.join(ROOT, impact.PRODUCERS), encoding="utf-8") as stream:
            producers = stream.read()
        with open(os.path.join(ROOT, impact.RULES), encoding="utf-8") as stream:
            rules = stream.read()
        self.inputs = impact.sealed_inputs(producers, rules)

    def test_template_projection_is_flagged(self):
        hits = impact.impact(["scripts/loot/current523_native_item_projection.gd"], self.inputs)
        self.assertIn("native_item_templates", hits["scripts/loot/current523_native_item_projection.gd"])

    def test_equipment_rules_code_is_flagged(self):
        hits = impact.impact(["scripts/crafting/patch523_rules.gd"], self.inputs)
        self.assertIn("equipment_rules", hits["scripts/crafting/patch523_rules.gd"])

    def test_declarations_are_flagged(self):
        self.assertIn(impact.PRODUCERS, impact.impact([impact.PRODUCERS], self.inputs))

    def test_unrelated_files_are_not_flagged(self):
        self.assertEqual(impact.impact(["docs/README.md", "tests/x.gd", "scripts/ui/renewal_hud.gd"], self.inputs), {})

    def test_every_listed_input_exists(self):
        missing = [path for path in self.inputs if not os.path.exists(os.path.join(ROOT, path))]
        self.assertEqual(missing, [])


class CodeKeyImpactTest(unittest.TestCase):
    def scan(self, sources, producers=""):
        return impact.code_key_inputs(sorted(sources), sources.get, producers)

    def test_literal_const_alias_and_multiline_arguments(self):
        sources = {
            "scripts/a.gd": 'const BAKE_CODE: Array[String] = ["res://scripts/a.gd",\n\t"res://scripts/x.gd"]\n'
                            'const P := "res://scripts/p.gd"\n'
                            'const INDEX = preload("res://scripts/b.gd")\n'
                            'func k():\n\tBAKE.code_key(BAKE_CODE)\n\tBAKE.code_key([P])\n\tBAKE.code_key(INDEX.CODE)\n'
                            '\tBAKE.code_key(["res://scripts/l.gd",\n\t\t"res://scripts/m.gd"])\n',
            "scripts/b.gd": 'const CODE: Array[String] = ["res://scripts/b.gd"]\n',
        }
        keys, unresolved = self.scan(sources)
        self.assertEqual(unresolved, [])
        self.assertEqual(keys["scripts/x.gd"], ["scripts/a.gd:6"])
        self.assertEqual(keys["scripts/p.gd"], ["scripts/a.gd:7"])
        self.assertEqual(keys["scripts/b.gd"], ["scripts/a.gd:8"])
        self.assertEqual(keys["scripts/m.gd"], ["scripts/a.gd:9"])

    def test_unresolvable_argument_is_reported_not_guessed(self):
        keys, unresolved = self.scan({"scripts/a.gd": 'func k():\n\tBAKE.code_key(MISSING)\n'})
        self.assertEqual((keys, unresolved), ({}, ["scripts/a.gd:2"]))

    def test_global_key_and_comments_are_skipped(self):
        keys, unresolved = self.scan({"scripts/a.gd": '## BAKE.code_key(BAKE_CODE) was used\nfunc g():\n\tcode_key(Array(files))\n'})
        self.assertEqual((keys, unresolved), ({}, []))

    def test_producer_files_are_key_inputs(self):
        producers = '"demo": {"files": ["res://scripts/demo.gd"], "x": 1}'
        keys, _ = self.scan({}, producers)
        self.assertEqual(keys["scripts/demo.gd"], ["producer demo"])

    def test_repository_scan_resolves_every_call_and_flags_the_ui_loading_key(self):
        import subprocess
        files = [f for f in subprocess.check_output(["git", "-C", ROOT, "ls-files", "scripts"], text=True).split() if f.endswith(".gd")]
        read = lambda p: impact._read(os.path.join(ROOT, p))
        keys, unresolved = impact.code_key_inputs(files, read, read(impact.PRODUCERS))
        self.assertEqual(unresolved, [])
        # The original UI bake key hashes source_pack_manifest.gd (called from
        # source_pack.gd). Since C-3 the boot loading scope is the declared
        # producer source_loading_scope_producer.gd; source_pack.gd's own bytes
        # are no longer a key input, so edits there keep every bake.
        self.assertTrue(any(w.startswith("scripts/ui/original_ui/source_pack.gd:") for w in keys["scripts/ui/original_ui/source_pack_manifest.gd"]))
        self.assertIn("scripts/ui/original_ui/source_loading_scope_producer.gd", keys)
        self.assertNotIn("scripts/ui/original_ui/source_pack.gd", keys)
        missing = [p for p in keys if not os.path.exists(os.path.join(ROOT, p))]
        self.assertEqual(missing, [])


class RecordWriterTest(unittest.TestCase):
    def writers(self, text):
        return impact.record_writers(["scripts/a.gd"], {"scripts/a.gd": text}.get)

    def test_writes_are_found(self):
        text = ('func f(world):\n'
                '\tworld.item_db.append({"name":"x"})\n'
                '\tworld.catalog_db["아이템"].append(r)\n'
                '\titem_db = []\n'
                '\titem_db[3]["name"] = "y"\n'
                '\tworld.catalog_db.erase("아이템")\n')
        self.assertEqual(self.writers(text), {"scripts/a.gd": [2, 3, 4, 5, 6]})

    def test_reads_are_not_writes(self):
        text = ('func f(world):\n'
                '\tvar rows = world.item_db\n'
                '\tif world.item_db.size() == 0: return\n'
                '\tfor r in item_db.filter(func(x): return x.weight >= 1): pass\n'
                '\tvar n = catalog_db["아이템"].size()\n'
                '\t# world.item_db.append(x) in a comment\n'
                '\titem_db_cache = {}\n')
        self.assertEqual(self.writers(text), {})

    def test_the_1546_tower_item_is_a_weight_input(self):
        # #1546 renamed the item local_tower_host.gd appends to item_db; the
        # world_initial_item_weights bytes changed while the report said none.
        import subprocess
        files = [f for f in subprocess.check_output(["git", "-C", ROOT, "ls-files", "scripts"], text=True).split() if f.endswith(".gd")]
        inputs = impact.record_inputs(files, lambda p: impact._read(os.path.join(ROOT, p)))
        self.assertEqual(inputs["scripts/dungeons/local_tower_host.gd"], [impact.RECORD_MODEL])
        self.assertIn("scripts/world.gd", inputs)
        self.assertNotIn("scripts/ui/renewal_hud.gd", inputs)


if __name__ == "__main__":
    unittest.main()
