"""Run fixtures through the decision offline, score hypothetical effects, and enforce the delivery gate."""
from dataclasses import dataclass
from typing import Optional

from .contract import ABSTENTION, FAILURE_OUTCOMES, ModelReply, Outcome, build_request, map_reply
from .fixtures import FIXTURES, IMPORTANT, NUISANCE, TUG, Fixture


class ScriptedModel:
    """Offline stand-in for a model. It returns a canned reply and records every request it receives."""

    def __init__(self, reply: ModelReply, available: bool = True):
        self.reply, self._available, self.requests = reply, available, []

    def is_available(self):
        return self._available

    def evaluate(self, request):
        self.requests.append(request)
        return self.reply


@dataclass(frozen=True)
class Record:
    fixture: str
    reason: str
    baseline: str
    outcome: Outcome
    delivered: str
    model_called: bool
    late_answer_rejected: bool
    # Hypothetical effects only: none of them is ever applied to delivery.
    nuisance_avoided: bool
    missed_important: bool
    overridden_by_explicit_rule: bool

    @property
    def delivery_differs(self):
        return self.delivered != self.baseline


def deliver(baseline: str, outcome: Outcome) -> str:
    """Actual delivery in this phase: the existing rules decide. The shadow outcome has no say."""
    return baseline


def evaluate(fixture: Fixture, model: Optional[ScriptedModel] = None) -> Record:
    model = model or ScriptedModel(fixture.script, fixture.available)
    called_before = len(model.requests)
    if not fixture.enabled:
        outcome = Outcome.DISABLED
    elif not model.is_available():
        outcome = Outcome.UNAVAILABLE
    else:
        reply = model.evaluate(build_request(fixture.evidence))
        outcome = map_reply(reply)  # a late_text on a timeout or cancellation is never read
    suppress = outcome is Outcome.NO_RECOMMENDATION and fixture.baseline == TUG
    return Record(
        fixture=fixture.id, reason=fixture.reason, baseline=fixture.baseline, outcome=outcome,
        delivered=deliver(fixture.baseline, outcome), model_called=len(model.requests) > called_before,
        late_answer_rejected=outcome in (Outcome.TIMEOUT, Outcome.CANCELLED) and model.reply.late_text is not None,
        nuisance_avoided=suppress and fixture.truth == NUISANCE,
        missed_important=suppress and fixture.truth == IMPORTANT,
        overridden_by_explicit_rule=fixture.explicit_rule != 'none' and (
            (fixture.explicit_rule == 'always_notify' and outcome in (Outcome.NO_RECOMMENDATION, Outcome.UNSURE))
            or (fixture.explicit_rule == 'never_notify' and outcome is Outcome.RECOMMEND_TUG)),
    )


def run(fixtures=FIXTURES):
    return [evaluate(f) for f in fixtures]


def score(records):
    """Separate counts: nuisances avoided, missed important tugs, abstentions, and each failure kind."""
    failures = {o.value: sum(r.outcome is o for r in records) for o in sorted(FAILURE_OUTCOMES, key=lambda o: o.value)}
    return {
        'fixtures': len(records),
        'hypothetical_nuisances_avoided': sum(r.nuisance_avoided for r in records),
        'hypothetical_missed_important_tugs': sum(r.missed_important for r in records),
        'abstentions_unsure': sum(r.outcome is ABSTENTION for r in records),
        'failures': failures,
        'answers_overridden_by_explicit_rule': sum(r.overridden_by_explicit_rule for r in records),
        'actual_delivery_differences': sum(r.delivery_differs for r in records),
    }


def assert_delivery_gate(records):
    """Hard gate: shadow evaluation must not change any actual delivery versus rules-only."""
    differing = [r.fixture for r in records if r.delivery_differs]
    if differing:
        raise AssertionError(f'delivery differs from rules-only for: {differing}')


def format_report(records):
    lines = ['tug relevance shadow report (synthetic fixtures, offline, no delivery effect)', '']
    for r in records:
        lines.append(f'{r.fixture:34} baseline={r.baseline:7} outcome={r.outcome.value:18} delivered={r.delivered}')
    lines.append('')
    for key, value in score(records).items():
        lines.append(f'{key}: {value}')
    return '\n'.join(lines)
