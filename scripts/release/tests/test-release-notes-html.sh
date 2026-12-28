#!/usr/bin/env bash
# Tests scripts/release/release-notes-html.sh with a fake gh and the real wrap-notes-html.py.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
SCRIPT="$ROOT/scripts/release/release-notes-html.sh"
export CALLS="$T/calls" MARKDOWN_INPUT="$T/markdown.json" GITHUB_REPOSITORY=org/repo PATH="$T/bin:$PATH"
mkdir "$T/bin" "$T/work"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "gh $*" >> "$CALLS"
case "$*" in
  "api repos/org/repo/releases/tags/v1.2.3 --jq .body") echo 'Release notes body' ;;
  "api /markdown --input -") cat > "$MARKDOWN_INPUT"; echo '<p>rendered markdown</p>' ;;
  *) echo "unexpected gh call: $*" >&2; exit 99 ;;
esac
STUB
chmod +x "$T/bin/gh"

# The tag's notes are rendered and wrapped in a document; a relative output path stays relative to the caller.
out="$(cd "$T/work" && "$SCRIPT" v1.2.3 notes.html)" || fail "release-notes-html failed"
[ -z "$out" ] || fail "unexpected stdout: $out"
jq -e '. == {text: "Release notes body", mode: "gfm", context: "org/repo"}' "$MARKDOWN_INPUT" >/dev/null ||
  fail "markdown input: $(cat "$MARKDOWN_INPUT")"
grep -qxF '<p>rendered markdown</p>' "$T/work/notes.html" || fail "the rendered notes are missing"
grep -qxF '<!DOCTYPE html>' "$T/work/notes.html" || fail "the notes are not wrapped in a document"

# Missing arguments and a missing repository fail clearly, before gh is called.
: > "$CALLS"
if out="$("$SCRIPT" v1.2.3 2>&1)"; then fail "missing output path was accepted"; fi
case "$out" in usage:*) ;; *) fail "missing output path message: $out";; esac
if out="$(env -u GITHUB_REPOSITORY "$SCRIPT" v1.2.3 "$T/out.html" 2>&1)"; then fail "missing GITHUB_REPOSITORY was accepted"; fi
case "$out" in *"GITHUB_REPOSITORY is required"*) ;; *) fail "missing repository message: $out";; esac
[ ! -s "$CALLS" ] || fail "a usage error still called gh"
echo PASS
