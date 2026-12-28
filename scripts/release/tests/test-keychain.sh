#!/usr/bin/env bash
# Tests scripts/release/keychain.sh with a fake security(1) tool.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
export CALLS="$T/calls" PATH="$T/bin:$PATH"
mkdir "$T/bin"
cat > "$T/bin/security" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$CALLS"
case "$*" in
  "list-keychains -d user")
    printf '    "/Users/me/login.keychain-db"\n    "/Library/System.keychain"\n' ;;
  "find-identity -v -p codesigning "*)
    printf '  1) ABC "Developer ID Application: Other Team (OTHER12345)"\n'
    printf '  2) DEF "Developer ID Application: Test Team (TEAM123456)"\n' ;;
  delete-keychain*) exit 1 ;; # as for a keychain that is already gone
esac
STUB
chmod +x "$T/bin/security"
# shellcheck source=scripts/release/keychain.sh
source "$ROOT/scripts/release/keychain.sh"
K="$T/signing.keychain-db"

# The search list comes back as one unquoted line, ready to be split into arguments again.
original="$(keychain_list)"
[ "$original" = "    /Users/me/login.keychain-db     /Library/System.keychain " ] || fail "keychain_list: '$original'"

# The install sequence of the release scripts, then restore, issues exactly these security(1) calls. Restore
# succeeds although the fake delete fails.
: > "$CALLS"
keychain_create "$K" keychain-pass
keychain_import "$K" "$T/cert.p12" p12-pass /usr/bin/codesign /usr/bin/productbuild
keychain_partition "$K" keychain-pass
keychain_select "$K" "$original"
keychain_restore "$K" "$original" || fail "keychain_restore failed when delete failed"
expected="create-keychain -p keychain-pass $K
set-keychain-settings -lut 21600 $K
unlock-keychain -p keychain-pass $K
import $T/cert.p12 -k $K -P p12-pass -T /usr/bin/codesign -T /usr/bin/productbuild
set-key-partition-list -S apple-tool:,apple:,codesign: -s -k keychain-pass $K
list-keychains -d user -s $K /Users/me/login.keychain-db /Library/System.keychain
list-keychains -d user -s /Users/me/login.keychain-db /Library/System.keychain
delete-keychain $K"
[ "$(cat "$CALLS")" = "$expected" ] || fail "unexpected security calls: $(cat "$CALLS")"

# Importing without a trusted tool is refused before security is called.
: > "$CALLS"
if keychain_import "$K" "$T/cert.p12" p12-pass 2>"$T/err"; then fail "keychain_import accepted no trusted tool"; fi
grep -q 'usage: keychain_import' "$T/err" || fail "keychain_import did not print usage"
[ ! -s "$CALLS" ] || fail "keychain_import called security without a trusted tool"

# The identity lookup selects the requested team.
identity="$(keychain_find_developer_id "$K" TEAM123456)"
[ "$identity" = "Developer ID Application: Test Team (TEAM123456)" ] || fail "identity lookup: $identity"
echo PASS
