"""Scheduling regression tests with GitHub-shaped data, no pack or network."""
from datetime import datetime, timedelta, timezone
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

SPEC = importlib.util.spec_from_file_location('gate', Path(__file__).parents[1] / 'tools/ci_source523_gate.py')
GATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATE)
NOW = datetime(2026, 12, 14, 23, 20, 12, tzinfo=timezone.utc)


def run(run_id, age=1, conclusion='success', status='completed'):
    return {'id': run_id, 'created_at': (NOW - timedelta(hours=age)).isoformat(),
            'conclusion': conclusion, 'status': status}


def job(name, conclusion):
    return {'name': name, 'conclusion': conclusion}


GATE_ONLY = [job('Pack run gate', 'success'), job('Pack run plan', 'skipped'),
             job('Pack shard ${{ matrix.shard }}', 'skipped'), job('Core with original 523 pack', 'skipped')]


class FakeGitHub:
    def __init__(self, runs, jobs=None):
        self.runs = runs
        self.jobs = jobs or {}
        self.calls = []

    def __call__(self, endpoint):
        self.calls.append(endpoint)
        url = urlsplit(endpoint)
        query = parse_qs(url.query)
        page = int(query['page'][0])
        if url.path.endswith('/jobs'):
            field, values = 'jobs', self.jobs[int(url.path.split('/')[-2])]
        else:
            assert query['branch'] == ['main']
            assert query['created'] == ['>' + (NOW - GATE.WINDOW).isoformat()]
            field, values = 'workflow_runs', self.runs
        return {field: values[(page - 1) * 100:page * 100]}


class Source523PackGateTest(unittest.TestCase):
    def test_successful_gate_only_runs_do_not_extend_cooldown(self):
        # Actual 2026-12-14 runs #39 and #40: both workflow-success,
        # but gate-success and all pack jobs skipped. The old predicate
        # counted both and skipped #41, renewing the same error every 6 h.
        recent = [run(49270589190, age=12.35), run(49232880329, age=16.18)]
        self.assertEqual(sum(r['conclusion'] not in ('cancelled', 'skipped') for r in recent), 2)
        api = FakeGitHub(recent, {r['id']: GATE_ONLY for r in recent})
        self.assertIsNone(GATE.blocking_run('zoog136-hash/-', 49418241840, NOW, api))

    def test_non_cancelled_pack_attempts_keep_the_cooldown(self):
        for conclusion in ('success', 'failure', 'timed_out'):
            with self.subTest(conclusion=conclusion):
                api = FakeGitHub([run(1, conclusion=conclusion)],
                                 {1: [job('Pack run gate', 'success'), job('Pack run plan', conclusion)]})
                self.assertEqual(GATE.blocking_run('owner/repo', 2, NOW, api), 1)

    def test_active_workflows_reserve_a_slot(self):
        for status in ('queued', 'in_progress'):
            with self.subTest(status=status):
                api = FakeGitHub([run(1, conclusion=None, status=status)])
                self.assertEqual(GATE.blocking_run('owner/repo', 2, NOW, api), 1)
                self.assertEqual(len(api.calls), 1)

    def test_old_current_cancelled_and_skipped_runs_do_not_block(self):
        api = FakeGitHub([run(1, age=20), run(2, age=21), run(3, conclusion='cancelled'),
                          run(4, conclusion='skipped'), run(5), run(6, age=-1)])
        self.assertIsNone(GATE.blocking_run('owner/repo', 5, NOW, api))
        self.assertEqual(len(api.calls), 1)

    def test_a_real_pack_attempt_behind_gate_only_runs_is_found(self):
        api = FakeGitHub([run(1), run(2)], {1: GATE_ONLY, 2: [job('Pack shard 3', 'success')]})
        self.assertEqual(GATE.blocking_run('owner/repo', 3, NOW, api), 2)

    def test_runs_and_jobs_are_paginated(self):
        recent = [run(n, conclusion='cancelled') for n in range(1, 101)] + [run(101)]
        jobs = [job('unrelated', 'success') for _ in range(100)] + [job('Pack run plan', 'success')]
        api = FakeGitHub(recent, {101: jobs})
        self.assertEqual(GATE.blocking_run('owner/repo', 102, NOW, api), 101)
        self.assertEqual(sum('page=2' in call for call in api.calls), 2)

    def test_manual_and_pull_request_runs_bypass_history(self):
        for event in ('workflow_dispatch', 'pull_request'):
            with self.subTest(event=event), tempfile.TemporaryDirectory() as d:
                output = Path(d) / 'output'
                output.write_text('existing=value\n')
                with patch.dict(os.environ, {'GITHUB_OUTPUT': str(output)}), \
                        patch.object(GATE, 'blocking_run', side_effect=AssertionError('must not query history')):
                    GATE.main(['--event', event, '--repository', 'owner/repo', '--run-id', '1'])
                self.assertEqual(output.read_text(), 'existing=value\nrun=true\n')

    def test_api_errors_or_malformed_history_never_allow_an_unverified_run(self):
        for error in (subprocess.CalledProcessError(1, ['gh', 'api']), json.JSONDecodeError('invalid', '', 0),
                      KeyError('workflow_runs')):
            with self.subTest(error=type(error).__name__), tempfile.TemporaryDirectory() as d:
                output = Path(d) / 'output'
                with patch.dict(os.environ, {'GITHUB_OUTPUT': str(output)}), \
                        patch.object(GATE, 'blocking_run', side_effect=error):
                    with self.assertRaises(type(error)):
                        GATE.main(['--event', 'schedule', '--repository', 'owner/repo', '--run-id', '1'])
                self.assertFalse(output.exists())


if __name__ == '__main__':
    unittest.main()
