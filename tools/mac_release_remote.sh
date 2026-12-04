#!/usr/bin/env bash
# From Windows (Git Bash): exports the committed mac branch to the Mac's ~/ADAM_build, runs
# tools/mac_release.sh there in a Terminal window of the logged-in session (codesign,
# notarytool and App Oven need the unlocked login keychain, which plain SSH does not have; see
# mac_terminal_run.sh), and copies the release back.
#
#   bash tools/mac_release_remote.sh            # Lite and Pro
#   bash tools/mac_release_remote.sh lite       # or: pro (as tools/mac_release.sh)
#
# Sync: ~/ADAM_build is not a git clone but an export of the branch (git archive), with the
# commit in .source_commit; it is replaced by a fresh export of the committed mac branch here,
# so uncommitted work is not sent. The webhook secret stays on the Mac (~/.adam_private).
# Back here: the release files go to LOCAL_OUT (default: ../ADAM_builds/macOS_<ver>).
# Settings: MAC_HOST (default: mac), REMOTE_DIR (default: ~/ADAM_build), BRANCH (mac).
set -eu

case "${1:-}" in ""|lite|pro) ;; *) echo "usage: bash tools/mac_release_remote.sh [lite|pro]" >&2; exit 1 ;; esac

REPO="$(cd "$(dirname "$0")/.." && pwd)"
MAC_HOST="${MAC_HOST:-mac}"
REMOTE_DIR="${REMOTE_DIR:-~/ADAM_build}"
BRANCH="${BRANCH:-mac}"

fail() { echo "mac_release_remote: $*" >&2; exit 1; }
r() { ssh -o BatchMode=yes -o ConnectTimeout=15 "$MAC_HOST" "$@"; }

r true || fail "cannot reach $MAC_HOST over SSH"
[ -z "$(git -C "$REPO" status --porcelain --untracked-files=no)" ] \
    || echo "note: uncommitted changes here are not sent; the Mac builds the committed $BRANCH"
commit="$(git -C "$REPO" rev-parse --short=7 "$BRANCH")"
VER="$(git -C "$REPO" show "$BRANCH:options/mac/options_mac.yy" | sed -n -E 's/.*"option_mac_version":"([^"]+)".*/\1/p')"
[ -n "$VER" ] || fail "no option_mac_version in $BRANCH"
OUT="gamemakerstudio2/GM_MAC/ADAM/RELEASE_$VER"
LOCAL_OUT="${LOCAL_OUT:-$REPO/../ADAM_builds/macOS_$VER}"

echo "== Exporting $BRANCH ($commit) to $MAC_HOST:$REMOTE_DIR"
git -C "$REPO" archive --format=tar "$BRANCH" \
    | r "rm -rf $REMOTE_DIR.new && mkdir -p $REMOTE_DIR.new && tar -xf - -C $REMOTE_DIR.new && echo $commit > $REMOTE_DIR.new/.source_commit && rm -rf $REMOTE_DIR && mv $REMOTE_DIR.new $REMOTE_DIR" \
    || fail "could not copy the project to $MAC_HOST"

echo "== Building ADAM $VER on $MAC_HOST"
bash "$REPO/tools/mac_terminal_run.sh" --host "$MAC_HOST" --name adam_mac_release --timeout 5400 -- \
    "cd $REMOTE_DIR && sh tools/mac_release.sh ${1:-}" \
    || fail "the release on $MAC_HOST failed (log: $MAC_HOST:/tmp/adam_mac_release.log)"

echo "== Copying ~/$OUT to $LOCAL_OUT"
mkdir -p "$LOCAL_OUT"
scp -q "$MAC_HOST:$OUT/*" "$LOCAL_OUT/"
ls -l "$LOCAL_OUT"
