"""Fixture tests for tools/ci_core_failure_summary.py."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location('summary', Path(__file__).parents[1] / 'tools/ci_core_failure_summary.py')
SUMMARY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SUMMARY)


class CoreFailureSummaryTest(unittest.TestCase):
    def fixture(self, root: Path):
        shard = root / 'core-source523-x-shard-3'
        shard.mkdir()
        (shard / 'a_test.txt').write_text('BOOT_PROGRESS ev=end\nA_FAIL: the bag keeps 2\nA_RESULT {"failures":["the bag keeps 2"]}\n')
        (shard / 'b_test.txt').write_text('B_RESULT {"checks":9,"failures":[]}\nTRAIL end\n')
        (shard / 'c_test.txt').write_text('TRAIL 1 armed\n')
        receipt = {'shard': 3, 'planned': 5, 'completed': [[0, 'ok_test', []], [1, 'd_test', []]],
                   'skipped': [['d_test', 'needs a GL display']],
                   'failures': ['a_test.txt: exit=1, errors=1, completion=False',
                                "Command '['godot', '--script', 'res://tests/b_test.gd']' timed out after 900 seconds",
                                "Command '['godot', '--script', 'res://tests/c_test.gd']' timed out after 900 seconds",
                                'e_test.txt: stalled 60s after SCRIPT ERROR']}
        (shard / 'shard-result.json').write_text(json.dumps(receipt))

    def test_kinds_and_first_lines(self):
        with tempfile.TemporaryDirectory() as d:
            self.fixture(Path(d))
            summary = SUMMARY.summarize(Path(d))
        kinds = {row['check']: row['kind'] for row in summary['rows']}
        self.assertEqual(kinds, {'a_test': 'fail', 'b_test': 'hang_after_result', 'c_test': 'timeout', 'd_test': 'skipped',
                                 'e_test': 'stalled_after_error'})
        first = {row['check']: row['first'] for row in summary['rows']}
        self.assertEqual(first['a_test'][0], 'A_FAIL: the bag keeps 2')
        self.assertEqual((summary['planned'], summary['completed'], summary['shards']), (5, 2, 1))

    def test_a_timeout_reads_the_log_of_its_own_entry(self):
        # A check that runs twice (prepared and empty profile) has two logs.
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / 'b_test.txt').write_text('B_RESULT {"checks":9,"failures":[]}\n')
            (Path(d) / 'b_test__empty_profile.txt').write_text('B_FAIL: still waiting\n')
            message = "Command '['godot', '--script', 'res://tests/b_test.gd']' timed out after 900 seconds (log b_test__empty_profile.txt)"
            (Path(d) / 'shard-result.json').write_text(json.dumps({'shard': 1, 'failures': [message]}))
            row, = SUMMARY.summarize(Path(d))['rows']
        self.assertEqual((row['check'], row['kind'], row['first']), ('b_test', 'timeout', ['B_FAIL: still waiting']))

    def test_markdown_lists_every_non_passing_check(self):
        with tempfile.TemporaryDirectory() as d:
            self.fixture(Path(d))
            text = SUMMARY.markdown(SUMMARY.summarize(Path(d)), 'Pack run')
        for name in ('a_test', 'b_test', 'c_test', 'd_test'):
            self.assertIn('`%s`' % name, text)
        self.assertNotIn('ok_test', text)


if __name__ == '__main__':
    unittest.main()
