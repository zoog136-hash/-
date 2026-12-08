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


if __name__ == "__main__":
    unittest.main()
