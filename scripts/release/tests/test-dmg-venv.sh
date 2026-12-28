#!/usr/bin/env bash
# Tests scripts/release/dmg-venv.sh with a fake python3 that creates a virtualenv of fake tools.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
export CALLS="$T/calls" PATH="$T/bin:$PATH"
mkdir "$T/bin"
cat > "$T/bin/python3" <<'STUB'
#!/usr/bin/env bash
# Called as: python3 -m venv <dir>
echo "python3 $*" >> "$CALLS"
mkdir -p "$3/bin"
for tool in python dmgbuild; do printf '#!/usr/bin/env bash\n' > "$3/bin/$tool"; done
cat > "$3/bin/pip" <<'PIP'
#!/usr/bin/env bash
echo "pip $*" >> "$CALLS"
[ -z "${FAIL_PIP:-}" ]
PIP
chmod +x "$3/bin/"*
STUB
chmod +x "$T/bin/python3"
# shellcheck source=scripts/release/dmg-venv.sh
source "$ROOT/scripts/release/dmg-venv.sh"
venv="$T/venv"
req="$T/requirements.txt"
echo 'dmgbuild==1.6.3' > "$req"

expect_install() { # expect_install <case>: the venv is created, the pins installed and recorded
  : > "$CALLS"
  ensure_dmg_venv "$venv" "$req" || fail "$1: failed"
  [ "$(cat "$CALLS")" = "python3 -m venv $venv
pip install --quiet --disable-pip-version-check -r $req" ] || fail "$1: unexpected calls: $(cat "$CALLS")"
  cmp -s "$req" "$venv/requirements.installed" || fail "$1: installed requirements are not recorded"
}

expect_install "missing virtualenv"

: > "$CALLS"
ensure_dmg_venv "$venv" "$req" || fail "cached lookup failed"
[ ! -s "$CALLS" ] || fail "cached lookup ran a tool: $(cat "$CALLS")"

echo '# updated' >> "$req"
expect_install "changed requirements"

printf '#!/usr/bin/env bash\nexit 1\n' > "$venv/bin/python"
expect_install "broken ds_store import"

# A failed pip install names the Python it used and leaves no record, so the next run installs again.
rm -rf "$venv"
if FAIL_PIP=1 ensure_dmg_venv "$venv" "$req" 2>"$T/err"; then fail "failed pip install was reported as success"; fi
grep -qF "could not install $req with $T/bin/python3" "$T/err" || fail "failed install message: $(cat "$T/err")"
[ ! -e "$venv/requirements.installed" ] || fail "failed install recorded its requirements"
expect_install "retry after a failed install"
echo PASS
