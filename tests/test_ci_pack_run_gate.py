"""The daily original-pack run: once a day, and only when main has changed."""
import datetime
import importlib.util
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).parents[1]
SPEC = importlib.util.spec_from_file_location('ci_pack_run_gate', ROOT / 'tools/ci_pack_run_gate.py')
GATE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GATE)
NOW = datetime.datetime(2026, 12, 22, 12, tzinfo=datetime.timezone.utc)


def run(number, hours, conclusion, event='schedule'):
    created = (NOW - datetime.timedelta(hours=hours)).strftime('%Y-%m-%dT%H:%M:%SZ')
    return {'id': number, 'created_at': created, 'conclusion': conclusion, 'event': event}


def full(result):
    return [{'name': 'Pack run gate', 'conclusion': 'success'}, {'name': GATE.PLAN, 'conclusion': 'success'},
            {'name': GATE.FULL_RESULT, 'conclusion': result}]


SKIPPED = [{'name': 'Pack run gate', 'conclusion': 'success'}, {'name': GATE.PLAN, 'conclusion': 'skipped'},
           {'name': GATE.FULL_RESULT, 'conclusion': 'skipped'}]
PARTIAL = [{'name': 'Partial pack run gate (일부)', 'conclusion': 'success'},
           {'name': 'Partial pack checks (일부, not the full pack run)', 'conclusion': 'success'}]


class PackRunGateTest(unittest.TestCase):
    def decide(self, recent, same, jobs):
        return GATE.decide(recent, same, jobs.__getitem__, 99, NOW)[0]

    def test_unchanged_commit_that_passed_is_not_run_again(self):
        old = run(1, 30, 'success')
        self.assertFalse(self.decide([old], [old], {1: full('success')}))
        # A new merge: no run of this commit.
        self.assertTrue(self.decide([old], [], {1: full('success')}))

    def test_failed_or_cancelled_commit_is_run_again(self):
        for conclusion in ('failure', 'cancelled'):
            with self.subTest(conclusion):
                old = run(1, 30, conclusion)
                self.assertTrue(self.decide([old], [old], {1: full('failure')}))

    def test_at_most_one_full_run_in_twenty_hours(self):
        for conclusion in ('success', 'failure', None):
            with self.subTest(conclusion):
                self.assertFalse(self.decide([run(1, 5, conclusion)], [], {1: full(conclusion)}))
        # A cancelled run gave no answer: the next slot runs.
        self.assertTrue(self.decide([run(1, 5, 'cancelled')], [], {1: full('cancelled')}))
        # A run that has not listed its plan job yet is on its way.
        self.assertFalse(self.decide([run(1, 0, None)], [], {1: [{'name': 'Pack run gate'}]}))

    def test_runs_without_a_full_result_never_count(self):
        for jobs, event in ((SKIPPED, 'schedule'), (PARTIAL, 'workflow_dispatch'), (full('success'), 'pull_request')):
            with self.subTest(event):
                other = run(1, 5, 'success', event)
                self.assertTrue(self.decide([other], [other], {1: jobs}))

    def test_own_run_is_ignored(self):
        own = run(99, 0, None)
        self.assertTrue(self.decide([own], [own], {99: full(None)}))

    def test_job_names_match_the_workflow(self):
        text = (ROOT / '.github/workflows' / GATE.WORKFLOW).read_text()
        for name in (GATE.PLAN, GATE.FULL_RESULT):
            self.assertRegex(text, rf"(?m)^    name: \$\{{\{{ inputs\.checks && 'Partial pack [^']*' \|\| '{re.escape(name)}' \}}\}}$")

    def test_a_skipped_slot_with_unevaluated_job_names_never_counts(self):
        # The jobs GitHub listed for the skipped slot 51449133549: from
        # 2026-12-22 on each such slot counted as a full run for the next one,
        # so the daily run never started again.
        listed = [{'name': 'Pack run gate', 'conclusion': 'success'},
                  {'name': "inputs.checks && 'Partial pack run plan (일부)' || 'Pack run plan'", 'conclusion': 'skipped'},
                  {'name': "${{ ((inputs.checks && 'Partial pack shard (일부)') || 'Pack shard') }} ${{ matrix.shard }}", 'conclusion': 'skipped'},
                  {'name': "inputs.checks && 'Partial pack checks (일부, not the full pack run)' || 'Core with original 523 pack'", 'conclusion': 'skipped'}]
        self.assertFalse(GATE.is_full({'event': 'schedule'}, listed))
        self.assertFalse(GATE.succeeded(listed))
        # The names above are the ones the workflow gives.
        text = (ROOT / '.github/workflows/core-source523-pack.yml').read_text(encoding='utf-8')
        for job in (listed[1], listed[3]):
            self.assertIn('name: ${{ %s }}' % job['name'], text)

    def test_usage_trace_runs_only_its_plan_on_pull_requests(self):
        text = (ROOT / '.github/workflows/pack-usage-trace.yml').read_text().split('\njobs:\n', 1)[1]
        jobs = dict(re.findall(r'^  (\w+):\n(.*?)(?=^  \w+:\n|\Z)', text, re.M | re.S))
        self.assertEqual(sorted(jobs), ['checks', 'plan', 'result', 'scenarios'])
        for name, body in jobs.items():
            condition = re.search(r'^    if: (.*)$', body, re.M)
            self.assertEqual("github.event_name != 'pull_request'" in (condition.group(1) if condition else ''), name != 'plan', name)


if __name__ == '__main__':
    unittest.main()
