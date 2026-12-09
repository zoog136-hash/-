"""Private-source compiler checks; set TWILIGHT_SOURCE523_ZIP to run them."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('inventory_builder', ROOT/'tools/build_inventory_automation523.py')
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)
SOURCE = Path(os.environ.get('TWILIGHT_SOURCE523_ZIP', '/nonexistent/private-source523.zip'))

@unittest.skipUnless(SOURCE.is_file(), 'verified private source ZIP required')
class Inventory523CompilerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.prices = ROOT/'data/automation/inventory523_prices.json'
        cls.document = builder.compile_pack(SOURCE, cls.prices)

    def test_full_source_counts_and_original_identity_only(self):
        self.assertEqual(self.document['schema'], 'twilight-inventory523-v2')
        self.assertEqual(self.document['counts'], {'storage_rows':84,'sell_rows':25,'items':80,'confirmed_prices':11,'virtual_selectors':4,'test_items':5})
        self.assertEqual(self.document['items']['767']['price']['adena'], 20000)
        # Items are identified by their original ItemClass ID only: no join to
        # the Inven-scraped catalog_v19 (not an original) remains.
        for item in self.document['items'].values():
            self.assertNotIn('binding', item)
            self.assertNotIn('binding_pending', item)
            self.assertEqual(str(item['id']), str(int(item['id'])))
        text = json.dumps(self.document, ensure_ascii=False)
        self.assertNotIn('inven.co.kr', text)
        self.assertNotIn('"source": "inven"', text)

    def test_virtual_selectors_do_not_hide_real_test_item(self):
        for item_id in ('45011','45021','45031','45041'):
            self.assertTrue(self.document['items'][item_id]['virtual'])
        fragment = self.document['items']['8271']
        self.assertTrue(fragment['test_item'])
        self.assertFalse(fragment['virtual'])

    def test_deterministic_pack_matches_runtime_pin(self):
        with tempfile.TemporaryDirectory() as folder:
            result = builder.write_pack(self.document, Path(folder))
            second = builder.write_pack(copy.deepcopy(self.document), Path(folder)/'second')
            self.assertEqual(result, second)
            runtime = (ROOT/'scripts/warehouse/inventory_source523.gd').read_text()
            self.assertIn(result['payload_sha256'], runtime)
            self.assertIn(result['zip_sha256'], runtime)
            self.assertIn(str(result['payload_bytes']), runtime)
            self.assertIn(str(result['zip_bytes']), runtime)

    def test_corrupt_source_rejected_before_parse(self):
        with tempfile.TemporaryDirectory() as folder:
            damaged = Path(folder)/'source.zip'
            damaged.write_bytes(b'not the authorized original')
            with self.assertRaisesRegex(ValueError, 'unsupported source bytes'):
                builder.compile_pack(damaged, self.prices)

    def test_corroborated_prices_cannot_disagree_with_original(self):
        policies = json.loads(self.prices.read_text())
        policies['prices']['767']['adena'] = 1
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/'prices.json'
            path.write_text(json.dumps(policies))
            with self.assertRaisesRegex(ValueError, 'source/public price disagreement: 767'):
                builder.compile_pack(SOURCE, path)

    def test_price_outside_native_selection_rejected(self):
        policies = json.loads(self.prices.read_text())
        policies['prices']['999999999'] = {'adena':1}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/'prices.json'
            path.write_text(json.dumps(policies))
            with self.assertRaisesRegex(ValueError, 'outside native sell selection'):
                builder.compile_pack(SOURCE, path)

if __name__ == '__main__':
    unittest.main()
