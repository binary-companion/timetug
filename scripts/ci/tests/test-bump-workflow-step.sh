#!/usr/bin/env bash
# Tests the step behaviour of .github/workflows/bump-dependencies.yml (workflow shape is checked only by
# scripts/ci/tests/check-workflow-contracts.py): runs its "Skip new major versions" step against the real
# scripts/ci/bump-major-guard.sh and its "Move the pin" step against the real scripts/ci/bump-pin.sh (so the
# steps must use their current command lines), then runs its "Open the pull request" step against stub `git`
# and `gh` and asserts which pull requests it opens and closes. Since phase 6 only timetug-shared is bumped; a
# calendar-connectors dispatch ends with a notice, not a failure. The steps are extracted from the workflow and
# executed, so the real text is what is tested.
# PYTHON selects the interpreter that has PyYAML (default python3).
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
WORKFLOW="$ROOT/.github/workflows/bump-dependencies.yml"
PYTHON="${PYTHON:-python3}"
for tool in jq perl base64; do
  command -v "$tool" >/dev/null 2>&1 || { echo "FAIL: $tool is required" >&2; exit 2; }
done
"$PYTHON" -c 'import yaml' 2>/dev/null || { echo "FAIL: PyYAML is required (pip install -r scripts/ci/requirements-test.txt)" >&2; exit 2; }
mkdir -p "$T/bin"

# --- the guard, move and open steps extracted ---
"$PYTHON" - "$WORKFLOW" "$T/open.sh" "$T/move.sh" "$T/guard.sh" <<'PY'
import sys, yaml
workflow, open_target, move_target, guard_target = sys.argv[1:]
steps = yaml.safe_load(open(workflow))['jobs']['bump']['steps']
by_name = {step.get('name'): step for step in steps}
guard = next(step for step in steps if step.get('id') == 'guard')
open(open_target, 'w').write(by_name['Open the pull request']['run'])
open(move_target, 'w').write(by_name['Move the pin']['run'])
open(guard_target, 'w').write(guard['run'])
PY

# --- stubs ---
cat > "$T/bin/git" <<'SCRIPT'
#!/usr/bin/env bash
echo "git $*" >> "$CALLS"
case "$1" in
  diff) [ "${DIFF_CLEAN:-0}" = 1 ] && exit 0 || exit 1;;
  ls-remote) [ "${BRANCH_EXISTS:-0}" = 1 ] && exit 0 || exit 2;;
esac
exit 0
SCRIPT
# `gh pr list --head X` matches the head branch name of every pull request, forks included, like the real one.
cat > "$T/bin/gh" <<'SCRIPT'
#!/usr/bin/env bash
echo "gh $*" >> "$CALLS"
case "$1 $2" in
  "pr list")
    head=""; expr="."; state=""
    args=("$@")
    for ((i = 0; i < ${#args[@]}; i++)); do
      [ "${args[i]}" = --head ] && head="${args[i+1]}"
      [ "${args[i]}" = --jq ] && expr="${args[i+1]}"
      [ "${args[i]}" = --state ] && state="${args[i+1]}"
    done
    # Closed and merged pull requests are not in the fixture; an explicit --state open is what the workflow
    # must ask for, so a lookup without it is an error here.
    [ "$state" = open ] || { echo "stub gh: pr list without --state open" >&2; exit 98; }
    jq -c --arg head "$head" 'map(select($head == "" or .headRefName == $head))' "$PRS" | jq -r "$expr";;
  "pr create")
    args=("$@")
    for ((i = 0; i < ${#args[@]}; i++)); do
      [ "${args[i]}" = --title ] && echo "${args[i+1]}" > "$CREATED.title"
      [ "${args[i]}" = --body-file ] && cp "${args[i+1]}" "$CREATED.body"
    done
    echo "https://github.com/binary-companion/timetug/pull/99";;
  "pr close")
    case " ${FAIL_CLOSE:-} " in *" $3 "*) echo "could not close $3" >&2; exit 1;; esac;;
  "release view") echo "release notes of $5";;
  *) echo "stub gh: unexpected call: $*" >&2; exit 99;;
esac
exit 0
SCRIPT
chmod +x "$T/bin/git" "$T/bin/gh"
no_forbidden_calls() { # after every run: the workflow never merges, labels or starts workflows
  if grep -Eq 'pr merge|--auto|--admin|--label|--add-label|pr edit|workflow run' "$T/calls"; then
    fail "a forbidden gh call was made: $(grep -E 'pr merge|--auto|--admin|--label|--add-label|pr edit|workflow run' "$T/calls")"
  fi
}

# --- the "Skip new major versions" and "Move the pin" steps, in a tree with the real scripts ---
# pin_in <file> <project.yml key> prints the exactVersion of that entry.
pin_in() { perl -0ne 'print $1 if m{^[ \t]+'"$2"':[ \t]*\n[ \t]+url:[^\n]*\n[ \t]+exactVersion:[ \t]*([0-9.]+)}m' "$1"; }
set_pin() {
  KEY="$2" NEW="$3" perl -0pi -e 's{(^[ \t]+\Q$ENV{KEY}\E:[ \t]*\n[ \t]+url:[^\n]*\n[ \t]+exactVersion:[ \t]*)[0-9.]+}{$1$ENV{NEW}}m' "$1"
}
TS=TimeTugShared
# A project.yml pinned at <shared>; the real file supplies everything else.
fresh_tree() {
  rm -rf "$T/move"
  mkdir -p "$T/move/scripts/ci" "$T/move/Apps/macOS"
  cp "$ROOT/scripts/ci/bump-pin.sh" "$ROOT/scripts/ci/bump-major-guard.sh" "$ROOT/scripts/ci/library-pin.sh" "$T/move/scripts/ci/"
  cp "$ROOT/Apps/macOS/project.yml" "$T/move/Apps/macOS/"
  set_pin "$T/move/Apps/macOS/project.yml" $TS "$1"
  [ "$(pin_in "$T/move/Apps/macOS/project.yml" $TS)" = "$1" ] || fail "fixture: shared pin is not $1"
  grep -q CalendarConnectors "$T/move/Apps/macOS/project.yml" && fail "fixture: project.yml still has a CalendarConnectors entry"
  cp "$T/move/Apps/macOS/project.yml" "$T/move.original"
}
untouched() { cmp -s "$T/move/Apps/macOS/project.yml" "$T/move.original"; }
ts_pin() { pin_in "$T/move/Apps/macOS/project.yml" $TS; }
# move <library> <version>: sets STATUS; output in $T/move.out, calls in $T/calls.
move() {
  : > "$T/calls"
  STATUS=0
  (cd "$T/move" && CALLS="$T/calls" LIBRARY="$1" VERSION="$2" GH_TOKEN=unused \
     RUNNER_TEMP="$T" PATH="$T/bin:$PATH" bash "$T/move.sh") > "$T/move.out" 2>&1 || STATUS=$?
  no_forbidden_calls
}
# guard <library> <version>: sets STATUS and DECISION (the step output); the message is in $T/guard.out.
guard() {
  : > "$T/calls"; : > "$T/guard_output"
  STATUS=0
  (cd "$T/move" && LIBRARY="$1" VERSION="$2" GITHUB_OUTPUT="$T/guard_output" PATH="$T/bin:$PATH" bash "$T/guard.sh") \
    > "$T/guard.out" 2>&1 || STATUS=$?
  DECISION="$(sed -n 's/^decision=//p' "$T/guard_output")"
}

# The guard: 2.x flows, a future major is held, a calendar-connectors dispatch ends with a notice (exit 0).
fresh_tree 2.1.1
guard timetug-shared 2.1.2
[ "$STATUS" = 0 ] && [ "$DECISION" = proceed ] || fail "guard: timetug-shared 2.1.2 gave '$DECISION' (status $STATUS)"
guard timetug-shared 2.9.0
[ "$STATUS" = 0 ] && [ "$DECISION" = proceed ] || fail "guard: timetug-shared 2.9.0 gave '$DECISION'"
guard timetug-shared 3.0.0
[ "$STATUS" = 0 ] && [ "$DECISION" = skip ] || fail "guard: timetug-shared 3.0.0 gave '$DECISION'"
grep -q '::notice::' "$T/guard.out" || fail 'guard: a held major version left no notice'
for version in 1.2.0 2.0.0 3.1.0; do
  guard calendar-connectors "$version"
  [ "$STATUS" = 0 ] || fail "guard: a calendar-connectors $version dispatch must end successfully, got $STATUS: $(cat "$T/guard.out")"
  [ "$DECISION" = skip ] || fail "guard: a calendar-connectors $version dispatch gave '$DECISION', expected skip"
  grep -q '::notice::.*phase 6' "$T/guard.out" || fail "guard: a calendar-connectors dispatch left no notice naming phase 6: $(cat "$T/guard.out")"
done
guard other-lib 1.0.0
[ "$STATUS" != 0 ] || fail 'guard: an unknown library was accepted'

# timetug-shared moves the pin, and nothing is read from anywhere else.
fresh_tree 2.1.1
move timetug-shared 2.2.0
[ "$STATUS" = 0 ] || fail "moving timetug-shared failed: $(cat "$T/move.out")"
[ "$(ts_pin)" = 2.2.0 ] || fail 'the Move the pin step did not move the timetug-shared pin'
grep -q 'gh ' "$T/calls" && fail "the Move the pin step called gh: $(cat "$T/calls")"

# A downgrade of the library is refused and leaves the file; the same version is a no-op.
fresh_tree 2.1.5
move timetug-shared 2.1.4
[ "$STATUS" != 0 ] && untouched || fail 'a downgrade of timetug-shared was accepted'
fresh_tree 2.1.1
move timetug-shared 2.1.1
[ "$STATUS" = 0 ] && untouched || fail 'the version that is already pinned was not a no-op'

# calendar-connectors is refused by the step itself (the guard ends that dispatch before this step; a manual
# run of the step must not move anything).
fresh_tree 2.1.1
move calendar-connectors 1.2.0
[ "$STATUS" != 0 ] && untouched || fail 'the Move the pin step accepted calendar-connectors'
grep -q '::error::' "$T/move.out" || fail 'calendar-connectors was refused without the step own ::error::'

# A hostile or unknown library and a hostile or malformed version are refused by the step itself, before any
# git call or file change; the message is the step's own.
fresh_tree 2.1.1
for hostile in '' other Timetug-Shared 'timetug-shared ' 'timetug-shared/../x' 'timetug' 'calendar-connectors-evil' \
               '$(touch /tmp/x)' "timetug-shared
calendar-connectors"; do
  move "$hostile" 2.2.0
  [ "$STATUS" != 0 ] || fail "the library '$hostile' was accepted"
  untouched || fail "the library '$hostile' modified the file"
  grep -q '::error::' "$T/move.out" || fail "the library '$hostile' was refused without the step's own ::error::"
done
for hostile in '../../../repos/other/x' '1.0' 'v2.2.0' '2.2.0-rc1' '2.2.1234567890123' "2.2.0
2.2.1" '' '2.2.0 --jq .' '$(touch /tmp/x)' '99999999999999999999.0.0' '02.0.0' 'refs/tags/2.2.0'; do
  move timetug-shared "$hostile"
  [ "$STATUS" != 0 ] || fail "the version '$hostile' was accepted"
  untouched || fail "the version '$hostile' modified the file"
  grep -q '::error::' "$T/move.out" || fail "the version '$hostile' was refused without the step's own ::error::"
done

# --- the "Open the pull request" step against stub git and gh ---
pr() { printf '{"number":%s,"headRefName":"%s","isCrossRepository":%s}' "$1" "$2" "${3:-false}"; }
# run <library> <version> <extra pull requests as json objects, or empty>; the pull requests are in $PRS_JSON
# (a json list body); RECORDED may be set in the environment. Sets STATUS, CLOSED (sorted numbers) and CALLS.
run() {
  local library="$1" version="$2" extra="${3:-}"
  printf '[%s%s]\n' "$PRS_JSON" "${extra:+,$extra}" > "$T/prs.json"
  : > "$T/calls"; rm -f "$T/created.title" "$T/created.body"
  STATUS=0
  CALLS="$T/calls" PRS="$T/prs.json" CREATED="$T/created" RUNNER_TEMP="$T" LIBRARY="$library" VERSION="$version" \
    PATH="$T/bin:$PATH" bash "$T/open.sh" > "$T/out" 2>&1 || STATUS=$?
  CLOSED="$({ grep '^gh pr close ' "$T/calls" || true; } | awk '{print $4}' | sort -n | tr '\n' ' ' | sed 's/ $//')"
  no_forbidden_calls
}
called() { grep -q -- "$1" "$T/calls"; }

# The supersede matrix for timetug-shared: only its own older bump pull requests are closed; older
# calendar-connectors bump pull requests (from before phase 6) are never touched.
# shellcheck disable=SC2086  # the branch names in $P and $O have no spaces
matrix() {
  local library="$1" P="bump/$1" O="bump/$2" saved
  PRS_JSON="$(pr 10 $P-1.0.2),$(pr 11 $P-1.0.9),$(pr 12 $P-1.0.10),$(pr 13 $P-1.0.3),\
$(pr 14 feature/other),$(pr 15 $P-1.0.3-rc1),$(pr 16 x$P-1.0.1),$(pr 17 $P-1.0.1 true),$(pr 18 $P-1.0.0),\
$(pr 19 $O-1.0.0),$(pr 20 $O-0.0.1)"
  saved="$PRS_JSON"

  # 1.0.3 with the same-repository 1.0.3 pull request open: nothing is created; 1.0.2 and 1.0.0 are superseded;
  # 1.0.9, 1.0.10, the equal 1.0.3, the rc, the unrelated, the prefixed-name, the cross-repository one and the
  # other library's are not.
  run "$library" 1.0.3
  [ "$STATUS" = 0 ] || fail "$library 1.0.3 with an open pull request exited $STATUS: $(cat "$T/out")"
  [ "$CLOSED" = "10 18" ] || fail "$library 1.0.3 closed '$CLOSED', expected '10 18'"
  called 'gh pr create' && fail "$library: an open same-repository pull request still got a new one"
  called 'git push' && fail "$library: an open same-repository pull request still got a push"
  called 'gh pr close 10 --comment Superseded by #13 --delete-branch' || fail "$library: close did not name the open pull request #13"

  # 1.0.10 compares numerically: 1.0.9, 1.0.3, 1.0.2 and 1.0.0 are lower; the equal 1.0.10 is not closed.
  run "$library" 1.0.10
  [ "$STATUS" = 0 ] || fail "$library 1.0.10 exited $STATUS: $(cat "$T/out")"
  [ "$CLOSED" = "10 11 13 18" ] || fail "$library 1.0.10 closed '$CLOSED', expected '10 11 13 18'"

  # 1.0.3 without its own pull request: the branch and the pull request are created, then the older ones closed.
  PRS_JSON="$(pr 10 $P-1.0.2),$(pr 11 $P-1.0.9),$(pr 14 feature/other),$(pr 15 $P-1.0.3-rc1),\
$(pr 16 x$P-1.0.1),$(pr 17 $P-1.0.1 true),$(pr 18 $P-1.0.0),$(pr 19 $O-1.0.0)"
  run "$library" 1.0.3
  [ "$STATUS" = 0 ] || fail "$library 1.0.3 without a pull request exited $STATUS: $(cat "$T/out")"
  called "git push origin $P-1.0.3" || fail "$library: branch was not pushed"
  called "gh pr create --base master --head $P-1.0.3" || fail "$library: pull request was not created"
  [ "$CLOSED" = "10 18" ] || fail "$library 1.0.3 (new) closed '$CLOSED', expected '10 18'"
  called 'Superseded by #99' || fail "$library: close did not name the new pull request #99"
  # What the pull request carries: branch, commit, bot identity, title, release notes; no label, no reviewer.
  called "git switch -c $P-1.0.3" || fail "$library: the branch was not created from the working tree"
  called "git commit --signoff -am Bump $library to 1.0.3" || fail "$library: the commit is not signed off as 'Bump $library to 1.0.3'"
  called 'git config user.name timetug-bot\[bot\]' || fail "$library: the commit author name is not the bot"
  called 'git config user.email 342080999+timetug-bot\[bot\]@users.noreply.github.com' || fail "$library: the commit author email is not the bot"
  [ "$(cat "$T/created.title")" = "Bump $library to 1.0.3" ] || fail "$library: the title is '$(cat "$T/created.title")'"
  grep -q "release notes of binary-companion/$library" "$T/created.body" || fail "$library: the body lacks the release notes of the library"
  grep -q 'Opened by timetug-bot' "$T/created.body" || fail "$library: the body lacks the bot line"
  grep -q 'calendar-connectors' "$T/created.body" && fail "$library: the body still mentions a connector pin"
  called "gh release view 1.0.3 --repo binary-companion/$library" || fail "$library: the notes were not read from the library"
  grep -Eq '^gh pr create.*--(label|reviewer|assignee|draft)' "$T/calls" && fail "$library: the pull request was labelled, assigned or drafted"

  # (d) A fork's pull request with the new branch name must not count as the pull request for the branch.
  run "$library" 1.0.5 "$(pr 30 $P-1.0.5 true)"
  [ "$STATUS" = 0 ] || fail "$library: cross-repository head exited $STATUS: $(cat "$T/out")"
  called "git push origin $P-1.0.5" || fail "$library: a cross-repository pull request suppressed the push"
  called "gh pr create --base master --head $P-1.0.5" || fail "$library: a cross-repository pull request suppressed the create"
  [ "$CLOSED" = "10 18" ] || fail "$library 1.0.5 closed '$CLOSED', expected '10 18' (1.0.9 is higher)"

  # (d) A fork's pull request with a lower matching head is never closed, whatever its number.
  PRS_JSON="$saved"
  run "$library" 1.0.10 "$(pr 31 $P-1.0.4 true)"
  case " $CLOSED " in *" 31 "*|*" 17 "*) fail "$library: a cross-repository pull request was closed: '$CLOSED'";; esac

  # The branch exists on the remote but has no open pull request: open it from that branch, push nothing.
  PRS_JSON="$(pr 10 $P-1.0.2)"
  BRANCH_EXISTS=1 run "$library" 1.0.5
  [ "$STATUS" = 0 ] || fail "$library: existing branch exited $STATUS: $(cat "$T/out")"
  called 'git push' && fail "$library: an existing branch was pushed again"
  called "gh pr create --base master --head $P-1.0.5" || fail "$library: existing branch got no pull request"
  unset BRANCH_EXISTS

  # One failing close does not stop the others, and the step still fails.
  PRS_JSON="$saved"
  FAIL_CLOSE=10 run "$library" 1.0.10
  [ "$STATUS" != 0 ] || fail "$library: a failed close did not fail the step"
  [ "$CLOSED" = "10 11 13 18" ] || fail "$library: after a failed close the attempts were '$CLOSED', expected '10 11 13 18'"
  grep -q '::warning::could not close #10' "$T/out" || fail "$library: a failed close left no warning"
  unset FAIL_CLOSE

  # No change in the working tree: the step does nothing.
  DIFF_CLEAN=1 run "$library" 1.0.10
  [ "$STATUS" = 0 ] && [ -z "$CLOSED" ] || fail "$library: a clean tree opened or closed something"
  called 'gh pr' && fail "$library: a clean tree called gh pr"
  called 'git push' && fail "$library: a clean tree pushed"
  unset DIFF_CLEAN
}
matrix timetug-shared calendar-connectors
echo PASS
