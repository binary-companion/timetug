"""`cd scripts/dev && python3 -m tug_relevance_shadow [--json]` prints the report; nonzero exit if the gate fails."""
import json
import sys

from .harness import assert_delivery_gate, format_report, run, score

records = run()
print(json.dumps(score(records), indent=2) if '--json' in sys.argv[1:] else format_report(records))
try:
    assert_delivery_gate(records)
except AssertionError as error:
    print(error, file=sys.stderr)
    sys.exit(1)
