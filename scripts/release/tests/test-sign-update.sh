#!/usr/bin/env bash
# Tests scripts/release/sign-update.sh with fake zip, Sparkle tools and sign_update.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
# The script resolves its sibling tools from its own location, so it runs from a copy beside the fakes.
RELEASE="$T/repo/scripts/release"
SCRIPT="$RELEASE/sign-update.sh"
export CALLS="$T/calls" SPARKLE_PRIVATE_KEY="fake-sparkle-key" RUNNER_TEMP="$T/runner"
mkdir -p "$RELEASE" "$RUNNER_TEMP" "$T/tmp"
cp "$ROOT/scripts/release/sign-update.sh" "$SCRIPT"
# Like the real script, it prints the zip path; that line must not reach GITHUB_ENV.
cat > "$RELEASE/make-update-zip.sh" <<'STUB'
#!/usr/bin/env bash
echo "make-update-zip $*" >> "$CALLS"
[ -z "${FAIL_ZIP:-}" ] || exit 1
printf 'fake-zip' > "$2"
echo "$2"
STUB
cat > "$RELEASE/fetch-sparkle-tools.sh" <<'STUB'
#!/usr/bin/env bash
echo "fetch-sparkle-tools" >> "$CALLS"
mkdir -p "$1/bin"
cp "$(dirname "$0")/sign_update" "$1/bin/"
echo "$1/bin"
STUB
cat > "$RELEASE/sign_update" <<'STUB'
#!/usr/bin/env bash
# Called as: sign_update --ed-key-file <key> <zip>
mode="$(stat -c '%a' "$2" 2>/dev/null || stat -f '%Lp' "$2")"
echo "sign_update $1 mode=$mode key=$(cat "$2") zip=$3" >> "$CALLS"
if [ -n "${FAIL_SIG:-}" ]; then echo '<item/>'; else echo '<item sparkle:edSignature="fake-signature-123" length="8"/>'; fi
STUB
chmod +x "$RELEASE"/*
app="$T/TimeTug.app"
zip="$T/TimeTug-1.2.3.zip"
expected_calls="make-update-zip $app $zip
fetch-sparkle-tools
sign_update --ed-key-file mode=600 key=fake-sparkle-key zip=$zip"
expected_env="UPDATE_ZIP=$zip
UPDATE_SIGNATURE=fake-signature-123
UPDATE_LENGTH=8"

# Exactly the three env lines reach stdout, the key file is private, and nothing is left behind. The scratch
# directory goes to RUNNER_TEMP, or to TMPDIR outside GitHub Actions.
out="$("$SCRIPT" "$app" "$zip" 2>/dev/null)" || fail "sign-update failed"
[ "$out" = "$expected_env" ] || fail "unexpected GITHUB_ENV lines: $out"
[ "$(cat "$CALLS")" = "$expected_calls" ] || fail "unexpected tool calls: $(cat "$CALLS")"
[ -z "$(ls -A "$RUNNER_TEMP")" ] || fail "scratch directory was not removed"
out="$(env -u RUNNER_TEMP TMPDIR="$T/tmp" "$SCRIPT" "$app" "$zip" 2>/dev/null)" || fail "sign-update without RUNNER_TEMP failed"
[ "$out" = "$expected_env" ] || fail "unexpected GITHUB_ENV lines without RUNNER_TEMP: $out"
[ -z "$(ls -A "$T/tmp")" ] || fail "scratch directory was not removed from TMPDIR"

# No signature in the sign_update output fails, prints no env lines and removes the key.
: > "$CALLS"
if out="$(FAIL_SIG=1 "$SCRIPT" "$app" "$zip" 2>"$T/err")"; then fail "a missing signature was accepted"; fi
grep -q "could not read edSignature" "$T/err" || fail "missing signature message: $(cat "$T/err")"
[ -z "$out" ] || fail "failed signing printed env lines: $out"
[ "$(cat "$CALLS")" = "$expected_calls" ] || fail "unexpected tool calls before the missing signature: $(cat "$CALLS")"
[ -z "$(ls -A "$RUNNER_TEMP")" ] || fail "key was left after a failed signing"

# A missing key fails before any tool runs.
: > "$CALLS"
if out="$(env -u SPARKLE_PRIVATE_KEY "$SCRIPT" "$app" "$zip" 2>&1)"; then fail "missing SPARKLE_PRIVATE_KEY was accepted"; fi
case "$out" in *"SPARKLE_PRIVATE_KEY is required"*) ;; *) fail "missing key message: $out";; esac
[ ! -s "$CALLS" ] || fail "a missing key still called a tool: $(cat "$CALLS")"

# A failed zip build stops before the Sparkle tools are fetched.
if FAIL_ZIP=1 "$SCRIPT" "$app" "$zip" >/dev/null 2>&1; then fail "failed zip build was accepted"; fi
[ "$(cat "$CALLS")" = "make-update-zip $app $zip" ] || fail "tool calls after a failed zip build: $(cat "$CALLS")"
echo PASS
