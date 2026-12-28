#!/usr/bin/env bash
# Tests scripts/release/release-notes-html.sh with fake gh and python3 tools.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
SCRIPT="$ROOT/scripts/release/release-notes-html.sh"
export CALLS="$T/calls" PATH="$T/bin:$PATH"
mkdir -p "$T/bin" "$T/work"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "api repos/org/repo/releases/tags/v1.2.3")
    printf 'Release notes body\n'
    ;;
  "api /markdown")
    cat > "$MARKDOWN_INPUT"
    printf '<p>rendered markdown</p>\n'
    ;;
  *)
    echo "unexpected gh call: $*" >&2
    exit 99
    ;;
esac
STUB
cat > "$T/bin/python3" <<'STUB'
#!/usr/bin/env bash
printf 'python3 %s\n' "$*" >> "$CALLS"
cat > "$WRAP_INPUT"
printf '<section>wrapped notes</section>\n'
STUB
chmod +x "$T/bin/gh" "$T/bin/python3"
export GITHUB_REPOSITORY=org/repo
export MARKDOWN_INPUT="$T/markdown.json" WRAP_INPUT="$T/wrap-input"

# A relative output path stays relative to the caller; both tools get the expected input.
out="$(cd "$T/work" && "$SCRIPT" v1.2.3 notes.html)" || fail "release-notes-html failed"
[ -z "$out" ] || fail "unexpected stdout: $out"
[ -f "$T/work/notes.html" ] || fail "notes file was not written in the caller directory"
[ "$(cat "$T/work/notes.html")" = "<section>wrapped notes</section>" ] || fail "notes file content"
grep -qxF "gh api repos/org/repo/releases/tags/v1.2.3 --jq .body" "$CALLS" || fail "release body was not fetched for the tag"
grep -qxF "gh api /markdown --input -" "$CALLS" || fail "markdown rendering was not requested"
grep -qxF "python3 $ROOT/scripts/release/wrap-notes-html.py" "$CALLS" || fail "the wrapper script was not called"
grep -q '"text": "Release notes body"' "$MARKDOWN_INPUT" || fail "markdown input lacks the release body"
grep -q '"mode": "gfm"' "$MARKDOWN_INPUT" || fail "markdown input mode"
grep -q '"context": "org/repo"' "$MARKDOWN_INPUT" || fail "markdown input context"
[ "$(cat "$WRAP_INPUT")" = "<p>rendered markdown</p>" ] || fail "wrapper input: $(cat "$WRAP_INPUT")"

# Missing arguments and a missing repository fail clearly.
if "$SCRIPT" v1.2.3 >/dev/null 2>&1; then fail "missing output path was accepted"; fi
: > "$CALLS"
if out="$(env -u GITHUB_REPOSITORY "$SCRIPT" v1.2.3 "$T/out.html" 2>&1)"; then fail "missing GITHUB_REPOSITORY was accepted"; fi
case "$out" in *"GITHUB_REPOSITORY is required"*) ;; *) fail "missing repository message: $out";; esac
[ ! -s "$CALLS" ] || fail "missing repository still called a tool"
echo PASS
