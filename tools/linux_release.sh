#!/bin/sh
# Builds ADAM for Linux (x86-64): a zip for Lite and one for Pro (modelled on tools/mac_release.sh).
# Run it on an Ubuntu (or similar) machine with GameMaker LTS 2026's Linux runtime and a signed-in
# GameMaker user folder, from a copy of the `linux` branch:
#
#   sh tools/linux_release.sh            both editions (release: dev tools off, webhook filled in)
#   sh tools/linux_release.sh lite       just one (lite | pro)
#   sh tools/linux_release.sh dev        a Pro test build with the dev tools on and no webhook
#
# Each edition is built from a copy of the project, so the repo is never touched: in the copy
# ADAM_PRO (scr_licence) is set to the edition, ADAM_DEV_TOOLS (scr_adf) to false, the webhook
# secret is filled in from $WEBHOOK_FILE, and the execute_shell_simple extension uses the Linux
# library (tools/linux/execute_shell_simple_linux.cpp, built here with g++) instead of the
# Windows DLL - it starts FS-UAE. Then Igor (VM, Linux Package).
# The version is option_linux_version in options/linux/options_linux.yy (set here from ADAM_VERSION).
# Output: ~/ADAM_builds/RELEASE_<ver>/ADAM_<ver>_LITE|PRO_Linux.zip (+ _build.log)
#
# Needs: g++, python3, unzip; GameMaker LTS 2026 signed in on this machine. FS-UAE is not
# bundled: players install it (sudo apt install fs-uae); ADAM finds it in /usr/bin and friends.

set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RT="${GM_RUNTIME:-$HOME/.local/share/GameMakerStudio2-LTS2026/Cache/runtimes/runtime-2026.1.1.30}"
GMUSER="${GM_USER:-$(ls -d "$HOME/.config/GameMakerStudio2-LTS2026"/*_* 2>/dev/null | grep -v unknownUser | head -1)}"
WEBHOOK_FILE="${WEBHOOK_FILE:-$HOME/.adam_private/scr_webhook_secret.gml}"
IGOR="$RT/bin/igor/linux/x64/Igor"

APPVER=$(sed -n -E 's/^#macro ADAM_VERSION "([^"]+)".*/\1/p' "$ROOT/scripts/scr_about/scr_about.gml")
OUT="${OUT_DIR:-$HOME/ADAM_builds/RELEASE_$APPVER}"

DEV=0
case "$1" in
    "") EDITIONS="lite pro" ;;
    lite|pro) EDITIONS="$1" ;;
    dev) EDITIONS="pro"; DEV=1 ;;
    *) echo "usage: sh tools/linux_release.sh [lite|pro|dev]"; exit 1 ;;
esac

fail() { echo "linux_release: $*" >&2; exit 1; }
step() { echo; echo "==== $*"; }

[ -x "$IGOR" ] || fail "no Igor in $RT (set GM_RUNTIME)"
[ -n "$GMUSER" ] && [ -d "$GMUSER" ] || fail "no GameMaker user folder (sign in to GameMaker, or set GM_USER)"
command -v g++ > /dev/null || fail "g++ is needed for the FS-UAE launcher library"
if [ "$DEV" = 0 ]; then
    [ -f "$WEBHOOK_FILE" ] || fail "no webhook secret at $WEBHOOK_FILE (set WEBHOOK_FILE)"
    grep -q '^#macro ADAM_WEBHOOK_URL "https://' "$WEBHOOK_FILE" || fail "$WEBHOOK_FILE has no webhook URL"
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/adam_linux.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"
echo "ADAM $APPVER for Linux: $EDITIONS -> $OUT"

step "FS-UAE launcher library"
g++ -O2 -fPIC -shared -static-libgcc -static-libstdc++ -o "$WORK/libexecute_shell_simple_ext.so" \
    "$ROOT/tools/linux/execute_shell_simple_linux.cpp" || fail "could not build the launcher library"
nm -D "$WORK/libexecute_shell_simple_ext.so" | grep -q execute_shell_simple_raw_2 || fail "the launcher library lacks its functions"

for ed in $EDITIONS; do
    if [ "$ed" = pro ]; then ED=PRO; EDNAME=Pro; PRO=1; else ED=LITE; EDNAME=Lite; PRO=0; fi
    base="ADAM_${APPVER}_${ED}_Linux"
    [ "$DEV" = 1 ] && base="ADAM_${APPVER}_DEV_Linux"
    w="$WORK/$ed"
    mkdir -p "$w/tmp" "$w/cache" "$w/out"

    step "$EDNAME: build"
    cp -a "$ROOT" "$w/src"
    rm -rf "$w/src/.git"
    s="$w/src/scripts"
    sed -i -E "s/^#macro ADAM_PRO [01]/#macro ADAM_PRO $PRO/" "$s/scr_licence/scr_licence.gml"
    grep -q "^#macro ADAM_PRO $PRO" "$s/scr_licence/scr_licence.gml" || fail "could not set the edition"
    if [ "$DEV" = 0 ]; then
        sed -i -E "s/^#macro ADAM_DEV_TOOLS true/#macro ADAM_DEV_TOOLS false/" "$s/scr_adf/scr_adf.gml"
        grep -q "^#macro ADAM_DEV_TOOLS false" "$s/scr_adf/scr_adf.gml" || fail "could not turn the dev tools off"
        cp "$WEBHOOK_FILE" "$s/scr_webhook_secret/scr_webhook_secret.gml"
    fi
    cp "$WORK/libexecute_shell_simple_ext.so" "$w/src/extensions/execute_shell_simple_ext/"
    python3 - "$w/src" "$APPVER" <<'PY'
import re, sys
from pathlib import Path
src, ver = Path(sys.argv[1]), sys.argv[2]
# the extension: the Linux library in place of the Windows DLL (and no x64 DLL proxy)
p = src / 'extensions/execute_shell_simple_ext/execute_shell_simple_ext.yy'
t = p.read_text()
assert t.count('"filename":"execute_shell_simple_ext.dll"') == 1, 'extension file entry not found'
t = t.replace('"filename":"execute_shell_simple_ext.dll"', '"filename":"libexecute_shell_simple_ext.so"')
t = t.replace('"origname":"extensions\\\\execute_shell_simple_ext.dll"', '"origname":"extensions\\\\libexecute_shell_simple_ext.so"')
t, n = re.subn(r'"ProxyFiles":\[\s*\{"\$GMProxyFile".*?\},\s*\]', '"ProxyFiles":[]', t, count=1, flags=re.S)
assert n == 1, 'DLL proxy entry not found'
p.write_text(t)
# Linux options: the version, no file sandbox (projects, imports and FS-UAE live anywhere), a resizable window
o = src / 'options/linux/options_linux.yy'
t = o.read_text()
t = re.sub(r'"option_linux_version":"[^"]*"', '"option_linux_version":"%s.0"' % ver, t)
t = t.replace('"option_linux_disable_sandbox":false', '"option_linux_disable_sandbox":true')
t = t.replace('"option_linux_resize_window":false', '"option_linux_resize_window":true')
assert '"option_linux_disable_sandbox":true' in t
o.write_text(t)
PY
    cd "$w"
    rc=0
    "$IGOR" -j=8 --project="$w/src/ADAM.yyp" --user="$GMUSER" --runtimePath="$RT" \
        --temp="$w/tmp" --cache="$w/cache" --of="$w/out" --tf="$w/$base.zip" \
        --runtime=VM -- Linux Package > "$OUT/${base}_build.log" 2>&1 || rc=$?
    cd "$ROOT"
    if [ "$rc" != 0 ] || [ ! -s "$w/$base.zip" ]; then
        tail -40 "$OUT/${base}_build.log"
        fail "the GameMaker build failed (log: $OUT/${base}_build.log)"
    fi
    unzip -l "$w/$base.zip" | grep -q "assets/libexecute_shell_simple_ext.so" || fail "the launcher library is missing from the zip"
    unzip -l "$w/$base.zip" | grep -q "assets/engine/engine.bin" || fail "engine/engine.bin is missing from the zip"
    cp "$w/$base.zip" "$OUT/"
    echo "made: $OUT/$base.zip"
done
