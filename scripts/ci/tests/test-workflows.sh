#!/usr/bin/env bash
# Loads every .github/workflows/*.yml and runs `bash -n` on each `run:` block.
# Includes a negative check proving that a broken workflow is rejected. Workflow structure rules live in
# scripts/ci/tests/check-workflow-contracts.py; its mutation checks stay here to prove the rules reject each way
# of widening the bump workflow.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
cd "$ROOT"
if ! python3 -c 'import yaml' 2>/dev/null; then
  echo "FAIL: PyYAML is required (pip install -r scripts/ci/requirements-test.txt)" >&2
  exit 2
fi
CHECK="$T/check.py"; TMP="$T/work"; mkdir -p "$TMP"
cat > "$CHECK" <<'PY'
import re, subprocess, sys, yaml
bad = 0
for path in sys.argv[1:]:
    try:
        doc = yaml.safe_load(open(path))
    except Exception as e:
        print(f"FAIL {path}: yaml error: {e}"); bad += 1; continue
    jobs = doc.get("jobs") if isinstance(doc, dict) else None
    if not jobs:
        print(f"FAIL {path}: no jobs"); bad += 1; continue
    for jname, job in jobs.items():
        for i, step in enumerate(job.get("steps", [])):
            run = step.get("run")
            if run is None:
                continue
            script = re.sub(r"\$\{\{.*?\}\}", "EXPR", run, flags=re.S)
            r = subprocess.run(["bash", "-n"], input=script, text=True, capture_output=True)
            if r.returncode:
                print(f"FAIL {path} job {jname} step {step.get('name', i)}: {r.stderr.strip()}"); bad += 1
sys.exit(1 if bad else 0)
PY
python3 "$CHECK" .github/workflows/*.yml || fail "workflows invalid"
# Negative checks: a broken run block and broken yaml must both be rejected.
printf 'jobs:\n  j:\n    steps:\n      - run: |\n          if then fi (\n' > "$TMP/bad-run.yml"
printf 'jobs: [unclosed\n' > "$TMP/bad-yaml.yml"
python3 "$CHECK" "$TMP/bad-run.yml" >/dev/null && fail "broken run block accepted"
python3 "$CHECK" "$TMP/bad-yaml.yml" >/dev/null && fail "broken yaml accepted"
python3 scripts/ci/tests/check-workflow-contracts.py || fail "workflow contracts failed"
# The contracts of the bump workflow must reject each way of widening it: a tree whose copy is mutated fails.
mkdir -p "$TMP/contracts/.github" "$TMP/contracts/Packages"
cp -R .github/workflows "$TMP/contracts/.github/workflows"
for package in Packages/*/; do mkdir -p "$TMP/contracts/$package"; done
BUMP="$TMP/contracts/.github/workflows/bump-dependencies.yml"
cp "$BUMP" "$TMP/bump.orig"
contracts_reject() { # contracts_reject <what the mutated workflow does> <text to replace> <replacement>
  cp "$TMP/bump.orig" "$BUMP"
  python3 -c '
import sys
path, old, new = sys.argv[1:]
text = open(path).read()
assert old in text, "mutation target not found: " + old
open(path, "w").write(text.replace(old, new, 1))
' "$BUMP" "$2" "$3"
  if WORKFLOW_CONTRACTS_ROOT="$TMP/contracts" python3 scripts/ci/tests/check-workflow-contracts.py >/dev/null 2>&1; then
    fail "contracts accepted a bump workflow that $1"
  fi
}
WORKFLOW_CONTRACTS_ROOT="$TMP/contracts" python3 scripts/ci/tests/check-workflow-contracts.py >/dev/null ||
  fail "contracts rejected an unmodified copy of the workflows"
contracts_reject 'reacts to another event type' 'types: [library-released]' 'types: [library-released, other]'
contracts_reject 'is scoped to another repository' 'repositories: timetug
' 'repositories: timetug,timetug-shared
'
contracts_reject 'asks for another token permission' 'permission-pull-requests: write' 'permission-pull-requests: write
          permission-workflows: write'
contracts_reject 'accepts a third library from the payload' '"timetug-shared"]' '"timetug-shared","other"]'
contracts_reject 'accepts any payload library' "|| contains(fromJSON('[\"calendar-connectors\",\"timetug-shared\"]'), github.event.client_payload.library)" "|| true"
contracts_reject 'offers calendar-connectors by hand' '          - timetug-shared' '          - calendar-connectors
          - timetug-shared'
contracts_reject 'fails a calendar-connectors dispatch instead of ending with a notice' 'calendar-connectors)
' 'calendar-connectors-gone)
'
contracts_reject 'offers a third library by hand' '          - timetug-shared' '          - timetug-shared
          - other'
contracts_reject 'merges' 'git push origin "$branch"' 'git push origin "$branch"; gh pr merge "$branch" --squash'
contracts_reject 'shares one queue between the libraries' 'group: bump-${{ github.event.client_payload.library || inputs.library }}' 'group: bump-all'
contracts_reject 'does not check the library itself' '            timetug-shared) ;;' '            *) ;;'
contracts_reject 'still reads the connector version from the tag' 'scripts/ci/bump-pin.sh "$LIBRARY" "$VERSION"' 'scripts/ci/resolved-version.py x y'
echo "PASS"
