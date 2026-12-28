#!/usr/bin/env bash
# Tests scripts/release/dmg-venv.sh with fake python3, pip, dmgbuild and ds_store imports.
set -euo pipefail
# shellcheck source=scripts/dev/test-lib.sh
source "$(dirname "$0")/../../dev/test-lib.sh"
export CALLS="$T/calls" PATH="$T/bin:$PATH"
mkdir -p "$T/bin"
cat > "$T/bin/python3" <<'STUB'
#!/usr/bin/env bash
printf 'python3 %s\n' "$*" >> "$CALLS"
if [ "${1:-}" = -m ] && [ "${2:-}" = venv ] && [ "$#" -eq 3 ]; then
  venv="$3"
  mkdir -p "$venv/bin"
  cat > "$venv/bin/python" <<'PY'
#!/usr/bin/env bash
exit 0
PY
  cat > "$venv/bin/dmgbuild" <<'DMG'
#!/usr/bin/env bash
exit 0
DMG
  cat > "$venv/bin/pip" <<'PIP'
#!/usr/bin/env bash
printf 'pip %s\n' "$*" >> "$CALLS"
[ -z "${FAIL_PIP:-}" ] || exit 1
exit 0
PIP
  chmod +x "$venv/bin/python" "$venv/bin/dmgbuild" "$venv/bin/pip"
  exit 0
fi
echo "unexpected fake python3 call: $*" >&2
exit 99
STUB
chmod +x "$T/bin/python3"
# shellcheck source=scripts/release/dmg-venv.sh
source "$ROOT/scripts/release/dmg-venv.sh"
req="$T/requirements.txt"
printf 'dmgbuild==1.6.3\nds_store==1.3.0\n' > "$req"

# Missing virtualenv: create it and install the pinned requirements.
venv="$(ensure_dmg_venv "$T/venv" "$req")" || fail "fresh install failed"
[ "$venv" = "$T/venv" ] || fail "unexpected venv path: $venv"
grep -qxF "python3 -m venv $T/venv" "$CALLS" || fail "venv was not created"
grep -qxF "pip install --quiet --disable-pip-version-check -r $req" "$CALLS" || fail "requirements were not installed"
cmp -s "$req" "$T/venv/requirements.installed" || fail "installed requirements marker is missing or wrong"
[ -x "$T/venv/bin/dmgbuild" ] || fail "dmgbuild is missing after install"

# An unchanged install is reused without calling a tool.
: > "$CALLS"
venv="$(ensure_dmg_venv "$T/venv" "$req")" || fail "cached lookup failed"
[ "$venv" = "$T/venv" ] || fail "unexpected cached venv path: $venv"
[ ! -s "$CALLS" ] || fail "cached lookup ran a tool: $(cat "$CALLS")"

# A changed pin rebuilds the virtualenv.
printf '# updated\n' >> "$req"
venv="$(ensure_dmg_venv "$T/venv" "$req")" || fail "rebuild failed"
grep -qxF "python3 -m venv $T/venv" "$CALLS" || fail "changed requirements did not rebuild the venv"
cmp -s "$req" "$T/venv/requirements.installed" || fail "changed requirements marker is stale"

# A broken ds_store import also rebuilds.
: > "$CALLS"
printf '#!/usr/bin/env bash\nexit 1\n' > "$T/venv/bin/python"
venv="$(ensure_dmg_venv "$T/venv" "$req")" || fail "rebuild after broken import failed"
grep -qxF "python3 -m venv $T/venv" "$CALLS" || fail "broken ds_store import did not rebuild the venv"
"$T/venv/bin/python" -c 'import ds_store' || fail "rebuilt venv still has a broken python"

# A failed pip install is reported and leaves no installed marker.
rm -rf "$T/venv"
: > "$CALLS"
export FAIL_PIP=1
if ensure_dmg_venv "$T/venv" "$req" >/dev/null 2>&1; then
  fail "failed pip install was reported as success"
fi
unset FAIL_PIP
[ ! -e "$T/venv/requirements.installed" ] || fail "failed install wrote the installed marker"
echo PASS
