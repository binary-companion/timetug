#!/usr/bin/env bash
# Tests scripts/ci/fetch-shellcheck.sh with a fake curl: a download is unpacked only when it has the pinned checksum.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
PIN="$T/scripts/dev/shellcheck-version.txt"
FETCH="$T/scripts/ci/fetch-shellcheck.sh"
export DOWNLOAD="$T/download.tar.gz" PATH="$T/bin:$PATH"
mkdir -p "$T/scripts/ci" "$T/scripts/dev" "$T/bin" "$T/shellcheck-v9.9.9"
cp "$ROOT/scripts/ci/fetch-shellcheck.sh" "$FETCH"
echo 'fake binary' > "$T/shellcheck-v9.9.9/shellcheck"
tar -czf "$DOWNLOAD" -C "$T" shellcheck-v9.9.9
cat > "$T/bin/curl" <<'STUB'
#!/usr/bin/env bash
while [ "$1" != -o ]; do shift; done
cp "$DOWNLOAD" "$2"
STUB
chmod +x "$T/bin/curl"

printf 'VERSION=9.9.9\nSHA256=%s\n' "$(shasum -a 256 "$DOWNLOAD" | cut -d' ' -f1)" > "$PIN"
bin="$("$FETCH" "$T/ok")" || fail "the pinned download was refused"
[ "$(cat "$bin/shellcheck")" = 'fake binary' ] || fail "the printed directory has no shellcheck: $bin"

printf 'VERSION=9.9.9\nSHA256=0\n' > "$PIN"
if "$FETCH" "$T/bad" 2>"$T/err"; then fail "a download with another checksum was accepted"; fi
grep -q 'checksum mismatch' "$T/err" || fail "checksum message: $(cat "$T/err")"
[ ! -e "$T/bad/shellcheck-v9.9.9" ] || fail "a download with another checksum was unpacked"
echo PASS
