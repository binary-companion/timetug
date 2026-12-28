#!/usr/bin/env bash
# Tests scripts/release/sign-update.sh with fake zip, Sparkle tools and sign_update.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
REPO="$T/repo"
SCRIPT="$REPO/scripts/release/sign-update.sh"
mkdir -p "$REPO/scripts/release" "$T/app" "$T/out"
cp "$ROOT/scripts/release/sign-update.sh" "$SCRIPT"
cat > "$REPO/scripts/release/make-update-zip.sh" <<'STUB'
#!/usr/bin/env bash
printf 'make-update-zip %s\n' "$*" >> "$CALLS"
[ -z "${FAIL_ZIP:-}" ] || exit 1
printf 'fake-zip' > "$2"
STUB
cat > "$REPO/scripts/release/fetch-sparkle-tools.sh" <<'STUB'
#!/usr/bin/env bash
printf 'fetch-sparkle-tools %s\n' "$*" >> "$CALLS"
bin="$1/bin"
mkdir -p "$bin"
cat > "$bin/sign_update" <<'SIGN'
#!/usr/bin/env bash
key=""; zip=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --ed-key-file) key="$2"; shift 2 ;;
    *) zip="$1"; shift ;;
  esac
done
mode="$(stat -c '%a' "$key" 2>/dev/null || stat -f '%Lp' "$key")"
printf 'sign_update mode=%s key=%s zip=%s\n' "$mode" "$(cat "$key")" "$zip" >> "$KEY_LOG"
[ -z "${FAIL_SIG:-}" ] || { echo '<item/>'; exit 0; }
echo '<item sparkle:edSignature="fake-signature-123" length="8"/>'
SIGN
chmod +x "$bin/sign_update"
printf '%s\n' "$bin"
STUB
chmod +x "$REPO/scripts/release/make-update-zip.sh" "$REPO/scripts/release/fetch-sparkle-tools.sh" "$SCRIPT"
export CALLS="$T/calls" KEY_LOG="$T/key-log"
export SPARKLE_PRIVATE_KEY="fake-sparkle-key"
app="$T/app/TimeTug.app"
mkdir -p "$app"
zip="$T/out/TimeTug-1.2.3.zip"

# Normal run with RUNNER_TEMP: prints the beta env lines, signs the zip and removes the key.
runner="$T/runner"
mkdir -p "$runner"
: > "$CALLS"; : > "$KEY_LOG"
export RUNNER_TEMP="$runner"
out="$("$SCRIPT" "$app" "$zip")" || fail "sign-update failed"
[ "$(cat "$CALLS")" = "make-update-zip $app $zip
fetch-sparkle-tools $runner/sparkle" ] || fail "unexpected tool calls: $(cat "$CALLS")"
[ "$(cat "$KEY_LOG")" = "sign_update mode=600 key=fake-sparkle-key zip=$zip" ] || fail "signing key handling: $(cat "$KEY_LOG")"
expected="ZIP=$zip
SIGNATURE=fake-signature-123
LENGTH=8"
[ "$out" = "$expected" ] || fail "unexpected GITHUB_ENV lines: $out"
case "$out" in *fake-sparkle-key*) fail "secret leaked into output";; esac
[ ! -e "$runner/sparkle.key" ] || fail "temporary key was not removed"

# Prefix produces the stable workflow's UPDATE_* names; without RUNNER_TEMP the scratch dir is removed.
: > "$CALLS"; : > "$KEY_LOG"
tmpdir="$T/tmp"
mkdir -p "$tmpdir"
out="$(unset RUNNER_TEMP; TMPDIR="$tmpdir" "$SCRIPT" "$app" "$zip" UPDATE_)" || fail "sign-update with prefix failed"
expected="UPDATE_ZIP=$zip
UPDATE_SIGNATURE=fake-signature-123
UPDATE_LENGTH=8"
[ "$out" = "$expected" ] || fail "unexpected prefixed lines: $out"
[ -z "$(ls -A "$tmpdir")" ] || fail "scratch directory was not removed: $(ls -A "$tmpdir")"

# No signature in sign_update output fails, removes the key, and prints no env lines.
: > "$CALLS"; : > "$KEY_LOG"
export RUNNER_TEMP="$runner"
if out="$(FAIL_SIG=1 "$SCRIPT" "$app" "$zip" 2>&1)"; then fail "a missing signature was accepted"; fi
case "$out" in *"could not read edSignature"*) ;; *) fail "missing signature message: $out";; esac
case "$out" in *"SIGNATURE="*|*"UPDATE_SIGNATURE="*) fail "failed signing printed env lines: $out";; esac
[ ! -e "$runner/sparkle.key" ] || fail "key was left after a failed signing"
[ -s "$KEY_LOG" ] || fail "sign_update was not called"

# A missing key fails before any tool runs.
: > "$CALLS"
if out="$(env -u SPARKLE_PRIVATE_KEY "$SCRIPT" "$app" "$zip" 2>&1)"; then fail "missing SPARKLE_PRIVATE_KEY was accepted"; fi
case "$out" in *"SPARKLE_PRIVATE_KEY is required"*) ;; *) fail "missing key message: $out";; esac
[ ! -s "$CALLS" ] || fail "a missing key still called a tool: $(cat "$CALLS")"

# A failed zip build stops before fetching Sparkle tools.
: > "$CALLS"
if out="$(FAIL_ZIP=1 "$SCRIPT" "$app" "$zip" 2>&1)"; then fail "failed zip build was accepted"; fi
grep -q '^make-update-zip ' "$CALLS" || fail "zip build was not attempted"
grep -q '^fetch-sparkle-tools' "$CALLS" && fail "Sparkle tools were fetched after a failed zip build"
echo PASS
