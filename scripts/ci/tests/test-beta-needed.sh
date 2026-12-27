#!/usr/bin/env bash
# Tests scripts/ci/beta-needed.py (does a commit change anything the app is built from, compared with the last
# published beta?) against throwaway repositories, and that beta.yml obeys its answer.
set -euo pipefail
cd "$(dirname "$0")/../../.."
ROOT="$PWD"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

n=0
new_repo() {
  n=$((n + 1)); R="$T/repo$n"; mkdir -p "$R"; git -C "$R" init -q -b master
  change Apps/macOS/Sources/App.swift
}
change() { # change <path>...: appends to each file and commits
  local path
  for path in "$@"; do mkdir -p "$R/$(dirname "$path")"; echo changed >> "$R/$path"; done
  git -C "$R" add -A; git -C "$R" commit -q -m "$*"
}
beta() { git -C "$R" tag "beta-$1"; }
expect() { # expect <case> <build|skip>
  local got
  got="$(cd "$R" && python3 "$ROOT/scripts/ci/beta-needed.py" "$(git rev-parse HEAD)")" || fail "$1: script failed"
  [ "$got" = "$2" ] || fail "$1: '$got', wanted '$2'"
}

# Nothing that ships: skipped.
for path in README.md docs/release.md docs/img/shot.png site/public/privacy.html AGENTS.md .agents/skills/x/SKILL.md \
  artwork/icon.png Apps/macOS/Tests/ATests.swift Packages/EventKitSource/Tests/BTests.swift \
  scripts/ci/tests/test-x.sh scripts/release/tests/test-y.sh scripts/dev/tests/test_z.py \
  .github/workflows/ci.yml .github/workflows/firebase-hosting-merge.yml .github/dependabot.yml; do
  new_repo; beta 20260101000000; change "$path"; expect "$path" skip
done
# Build inputs, and anything not listed: built.
for path in Apps/macOS/project.yml Apps/macOS/Sources/App.swift Apps/macOS/Resources/help.md \
  Packages/EventKitSource/Sources/B.swift Packages/EventKitSource/Package.swift scripts/ci/build-release.sh \
  scripts/dev/link-signing.sh scripts/release/sign-app.sh .github/workflows/beta.yml something-new.txt; do
  new_repo; beta 20260101000000; change "$path"; expect "$path" build
done
new_repo; beta 20260101000000; change docs/a.md Apps/macOS/Sources/App.swift; expect "docs and code together" build
# An app change whose beta never ran is still picked up by the docs push that follows it.
new_repo; beta 20260101000000; change Apps/macOS/Sources/App.swift; change docs/a.md; expect "unreleased app change" build
# The NEWEST beta is the base.
new_repo; beta 20260101000000; change Apps/macOS/Sources/App.swift; beta 20260102000000; change docs/a.md
expect "newest beta" skip
# No beta yet, or a re-run on the commit the last beta was built from: build.
new_repo; change docs/a.md; expect "no beta yet" build
new_repo; beta 20260101000000; expect "nothing changed since the beta" build
# A rename out of the app counts as an app change.
new_repo; change Apps/macOS/Sources/Old.swift; beta 20260101000000
mkdir -p "$R/docs"; git -C "$R" mv Apps/macOS/Sources/Old.swift docs/old.swift; git -C "$R" commit -q -m mv
expect "rename out of the app" build

# The workflow runs the script, and a "skip" turns signing (and so every later step) off.
grep -q 'python3 scripts/ci/beta-needed.py "$HEAD_SHA"' .github/workflows/beta.yml ||
  fail "beta.yml does not run beta-needed.py"
grep -q 'APP_CHANGED: ${{ steps.changes.outputs.build }}' .github/workflows/beta.yml ||
  fail "beta.yml does not pass the answer to the signing gate"
grep -q '\[ "$APP_CHANGED" != true \]' .github/workflows/beta.yml || fail "beta.yml does not stop on an unchanged app"
echo PASS
