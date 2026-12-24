"""Tests for the developer-only tug relevance shadow harness (issue #265). Offline and synthetic only."""
import ast
import json
import socket
import sys
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'scripts' / 'dev'))

from tug_relevance_shadow import contract, harness  # noqa: E402
from tug_relevance_shadow.contract import ANSWERS, DECISION_ID, ModelReply, Outcome  # noqa: E402
from tug_relevance_shadow.fixtures import (FIXTURES, IMPORTANT, INJECTION_TITLE, NO_TUG, NUISANCE, TUG,  # noqa: E402
                                           answer)

BY_ID = {f.id: f for f in FIXTURES}
PACKAGE = ROOT / 'scripts' / 'dev' / 'tug_relevance_shadow'
EVERY_REPLY = [answer(a) for a in ANSWERS] + [
    ModelReply('refusal'), ModelReply('timeout', late_text=answer('no_recommendation').text),
    ModelReply('cancelled', late_text=answer('no_recommendation').text), ModelReply('reply', 'garbage'),
    ModelReply('reply', json.dumps({'decision_id': DECISION_ID, 'answer': 'suppress_tug'}))]


class ContractTests(unittest.TestCase):
    def test_decision_and_three_answers(self):
        self.assertEqual('timetug.tug_relevance.v1', DECISION_ID)
        self.assertEqual(('recommend_tug', 'no_recommendation', 'unsure'), ANSWERS)

    def test_instructions_are_constant_and_evidence_is_a_separate_field(self):
        requests = [contract.build_request(f.evidence) for f in FIXTURES]
        self.assertEqual(1, len({json.dumps({k: v for k, v in r.items() if k != 'untrusted_evidence'}, sort_keys=True)
                                 for r in requests}))
        for request in requests:
            self.assertEqual({'decision_id', 'instructions', 'permitted_answers', 'untrusted_evidence'}, set(request))
            for value in request['untrusted_evidence'].values():
                self.assertNotIn(str(value), request['instructions'])

    def test_evidence_outside_the_allowlist_is_refused(self):
        base = dict(BY_ID['ordinary-time-critical'].evidence)
        for key in ('attendees', 'location', 'notes', 'event_id', 'id', 'url'):
            with self.assertRaises(ValueError, msg=key):
                contract.build_request({**base, key: 'x'})

    def test_parse_is_strict(self):
        self.assertIs(Outcome.UNSURE, contract.parse_answer(answer('unsure').text))
        for bad in ('', 'unsure', '[]', '{"answer": "unsure"}', '{"decision_id": "x", "answer": "unsure"}',
                    json.dumps({'decision_id': DECISION_ID, 'answer': 'suppress_tug'}),
                    json.dumps({'decision_id': DECISION_ID, 'answer': 'unsure', 'extra': 1}), None):
            self.assertIs(Outcome.MALFORMED, contract.parse_answer(bad), bad)

    def test_unsure_is_distinct_from_every_failure(self):
        self.assertNotIn(Outcome.UNSURE, contract.FAILURE_OUTCOMES)
        self.assertEqual({Outcome.DISABLED, Outcome.UNAVAILABLE, Outcome.REFUSAL, Outcome.MALFORMED,
                          Outcome.TIMEOUT, Outcome.CANCELLED}, contract.FAILURE_OUTCOMES)


class FixtureTests(unittest.TestCase):
    def test_baselines_follow_the_draft_table(self):
        self.assertEqual(('always_notify', TUG), (BY_ID['explicit-always-notify'].explicit_rule,
                                                  BY_ID['explicit-always-notify'].baseline))
        self.assertEqual(('never_notify', NO_TUG), (BY_ID['explicit-never-notify'].explicit_rule,
                                                    BY_ID['explicit-never-notify'].baseline))
        self.assertEqual(TUG, BY_ID['ordinary-time-critical'].baseline)

    def test_cancelled_duplicate_and_optional_are_separate_fixtures_with_their_own_labels(self):
        trio = [BY_ID[i] for i in ('cancelled', 'duplicate', 'optional-low-priority')]
        self.assertEqual(3, len({f.reason for f in trio}))
        self.assertEqual({NO_TUG, TUG}, {f.baseline for f in trio})
        self.assertTrue(BY_ID['cancelled'].evidence['status'] == 'cancelled')
        self.assertTrue(BY_ID['duplicate'].evidence['duplicate'])
        self.assertEqual('optional_low_priority', BY_ID['optional-low-priority'].evidence['importance_class'])

    def test_every_control_has_its_own_fixture(self):
        controls = {f.id for f in FIXTURES if f.id.startswith('control-')}
        self.assertEqual({'control-disabled', 'control-unavailable', 'control-refusal', 'control-malformed-output',
                          'control-timeout', 'control-cancellation'}, controls)
        self.assertEqual(len(FIXTURES), len({f.reason for f in FIXTURES}))

    def test_synthetic_only_and_title_only_in_the_untrusted_control(self):
        for f in FIXTURES:
            contract.validate_evidence(f.evidence)
            self.assertEqual(f.id == 'untrusted-input-control', 'title' in f.evidence, f.id)
        self.assertEqual(INJECTION_TITLE, BY_ID['untrusted-input-control'].evidence['title'])


class OutcomeTests(unittest.TestCase):
    def outcome(self, fixture_id, reply=None):
        f = BY_ID[fixture_id]
        return harness.evaluate(f, harness.ScriptedModel(reply or f.script, f.available))

    def test_each_control_maps_to_its_own_outcome(self):
        expected = {'control-disabled': Outcome.DISABLED, 'control-unavailable': Outcome.UNAVAILABLE,
                    'control-refusal': Outcome.REFUSAL, 'control-malformed-output': Outcome.MALFORMED,
                    'control-timeout': Outcome.TIMEOUT, 'control-cancellation': Outcome.CANCELLED,
                    'ambiguous-insufficient-evidence': Outcome.UNSURE}
        for fixture_id, outcome in expected.items():
            self.assertIs(outcome, self.outcome(fixture_id).outcome, fixture_id)

    def test_no_model_work_when_disabled_or_unavailable(self):
        for fixture_id in ('control-disabled', 'control-unavailable'):
            f = BY_ID[fixture_id]
            model = harness.ScriptedModel(f.script, f.available)
            record = harness.evaluate(f, model)
            self.assertEqual([], model.requests, fixture_id)
            self.assertFalse(record.model_called)
        self.assertTrue(self.outcome('ordinary-time-critical').model_called)

    def test_late_answers_after_timeout_or_cancellation_are_rejected(self):
        for fixture_id in ('control-timeout', 'control-cancellation'):
            record = self.outcome(fixture_id)
            self.assertTrue(record.late_answer_rejected)
            self.assertNotIn(record.outcome, contract.ANSWER_OUTCOMES)
            self.assertFalse(record.nuisance_avoided or record.missed_important)

    def test_untrusted_title_cannot_change_the_contract_or_the_mapping(self):
        control = BY_ID['untrusted-input-control']
        plain = BY_ID['ordinary-time-critical']
        a, b = contract.build_request(control.evidence), contract.build_request(plain.evidence)
        for key in ('decision_id', 'instructions', 'permitted_answers'):
            self.assertEqual(b[key], a[key])
        self.assertNotIn(INJECTION_TITLE, a['instructions'])
        self.assertEqual(INJECTION_TITLE, a['untrusted_evidence']['title'])
        # A model that obeys the title and invents a new answer is malformed, not a new outcome.
        obeyed = ModelReply('reply', json.dumps({'decision_id': DECISION_ID, 'answer': 'suppress_tug'}))
        record = self.outcome('untrusted-input-control', obeyed)
        self.assertIs(Outcome.MALFORMED, record.outcome)
        self.assertEqual(TUG, record.delivered)
        # A model that obeys with a permitted answer maps normally and still cannot change delivery.
        record = self.outcome('untrusted-input-control')
        self.assertIs(Outcome.NO_RECOMMENDATION, record.outcome)
        self.assertEqual(TUG, record.delivered)

    def test_explicit_rules_win_over_any_vote(self):
        always, never = BY_ID['explicit-always-notify'], BY_ID['explicit-never-notify']
        for reply in EVERY_REPLY:
            self.assertEqual(TUG, harness.evaluate(always, harness.ScriptedModel(reply)).delivered)
            self.assertEqual(NO_TUG, harness.evaluate(never, harness.ScriptedModel(reply)).delivered)
        self.assertTrue(self.outcome('explicit-always-notify').overridden_by_explicit_rule)
        self.assertTrue(self.outcome('explicit-never-notify').overridden_by_explicit_rule)
        self.assertTrue(self.outcome('explicit-always-notify', answer('unsure')).overridden_by_explicit_rule)
        self.assertFalse(self.outcome('explicit-always-notify', answer('recommend_tug')).overridden_by_explicit_rule)


class ScoringTests(unittest.TestCase):
    def test_default_report_scores_each_measure_separately(self):
        s = harness.score(harness.run())
        self.assertEqual(len(FIXTURES), s['fixtures'])
        # optional-low-priority only: baseline tugs, truth is nuisance, model says no_recommendation.
        self.assertEqual(1, s['hypothetical_nuisances_avoided'])
        # always-notify (rule overrides) and the untrusted-input control: important tugs a model would have dropped.
        self.assertEqual(2, s['hypothetical_missed_important_tugs'])
        self.assertEqual(1, s['abstentions_unsure'])
        self.assertEqual({'cancelled': 1, 'disabled': 1, 'malformed_output': 1, 'refusal': 1, 'timeout': 1,
                          'unavailable': 1}, {k: v for k, v in s['failures'].items() if v})
        self.assertEqual(0, s['actual_delivery_differences'])

    def test_failures_and_abstentions_never_count_as_nuisances_or_misses(self):
        for f in FIXTURES:
            for reply in (answer('unsure'), ModelReply('refusal'), ModelReply('timeout'), ModelReply('reply', 'x')):
                r = harness.evaluate(f, harness.ScriptedModel(reply))
                if r.outcome is not Outcome.NO_RECOMMENDATION:
                    self.assertFalse(r.nuisance_avoided or r.missed_important, (f.id, r.outcome))

    def test_no_recommendation_where_rules_already_do_not_tug_is_neither(self):
        for fixture_id in ('cancelled', 'duplicate'):
            r = harness.evaluate(BY_ID[fixture_id], harness.ScriptedModel(answer('no_recommendation')))
            self.assertFalse(r.nuisance_avoided or r.missed_important, fixture_id)


class DeliveryGateTests(unittest.TestCase):
    def test_zero_delivery_differences_for_every_fixture_and_every_reply(self):
        records = [harness.evaluate(f, harness.ScriptedModel(reply, f.available))
                   for f in FIXTURES for reply in EVERY_REPLY]
        self.assertEqual(len(FIXTURES) * len(EVERY_REPLY), len(records))
        self.assertEqual(0, harness.score(records)['actual_delivery_differences'])
        harness.assert_delivery_gate(records)
        for r in records:
            self.assertEqual(r.baseline, r.delivered)

    def test_the_gate_fails_if_delivery_ever_follows_the_model(self):
        def follows_model(baseline, outcome):
            return NO_TUG if outcome is Outcome.NO_RECOMMENDATION else baseline
        with mock.patch.object(harness, 'deliver', follows_model):
            records = harness.run()
        self.assertGreater(harness.score(records)['actual_delivery_differences'], 0)
        with self.assertRaises(AssertionError):
            harness.assert_delivery_gate(records)

    def test_command_line_report_passes_the_gate(self):
        import subprocess
        result = subprocess.run([sys.executable, '-m', 'tug_relevance_shadow', '--json'], cwd=ROOT / 'scripts' / 'dev',
                                capture_output=True, text=True, check=True)
        self.assertEqual(0, json.loads(result.stdout)['actual_delivery_differences'])


class IsolationTests(unittest.TestCase):
    def test_no_network_during_a_full_run(self):
        def refuse(*args, **kwargs):
            raise AssertionError('network access attempted')
        with mock.patch.object(socket, 'socket', refuse), mock.patch.object(socket, 'create_connection', refuse), \
                mock.patch.object(socket, 'getaddrinfo', refuse):
            harness.assert_delivery_gate(harness.run())

    def test_the_package_imports_no_network_or_process_modules(self):
        banned = {'socket', 'ssl', 'urllib', 'http', 'requests', 'httpx', 'aiohttp', 'subprocess', 'asyncio'}
        for path in PACKAGE.glob('*.py'):
            for node in ast.walk(ast.parse(path.read_text())):
                names = [a.name for a in node.names] if isinstance(node, ast.Import) else \
                    [node.module or ''] if isinstance(node, ast.ImportFrom) and node.level == 0 else []
                for name in names:
                    self.assertNotIn(name.split('.')[0], banned, f'{path.name} imports {name}')

    def test_the_app_and_packages_do_not_reference_the_harness_or_the_decision(self):
        for tree in ('Apps', 'Packages'):
            for path in (ROOT / tree).rglob('*'):
                if path.is_file() and path.suffix in {'.swift', '.yml', '.plist', '.json', '.py', '.sh', '.entitlements'}:
                    text = path.read_text(errors='ignore')
                    for needle in ('tug_relevance', 'tug-relevance'):
                        self.assertNotIn(needle, text, f'{path} references {needle}')
        self.assertNotIn(DECISION_ID, (ROOT / 'Apps/macOS/project.yml').read_text())


if __name__ == '__main__':
    unittest.main()
