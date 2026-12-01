#!/usr/bin/env bash
# Chantier net/sorts_hote : hôte + invité (VRAIS mondes, headless) ont les mêmes sorts connus (sorts de départ). Usage : bash outils/test_sorts_hote.sh   (GODOT, PORT)
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
PORT="${PORT:-25951}"; SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_sorts_hote"; mkdir -p "$LOG"; rm -f "$LOG"/*.log
lance() { GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=900 bash "$SLOT" "$G" --headless --path "$P" --script res://outils/test_sorts_hote.gd -- --nouvelle --test-butin --role="$1" --port="$PORT" > "$LOG/$1.log" 2>&1; }
lance hote & H=$!
for _ in $(seq 1 300); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; sleep 1; done
lance invite & I=$!
wait "$I"; wait "$H"
for r in hote invite; do echo "--- $r ---"; grep -a "TEST\|SCRIPT ERROR\|Parse Error" "$LOG/$r.log"; done
if grep -aq "TEST_SORTS_HOTE hote OK" "$LOG/hote.log" && grep -aq "TEST_SORTS_HOTE invite OK" "$LOG/invite.log"; then echo "TEST SORTS HOTE : OK"; exit 0; fi
echo "TEST SORTS HOTE : ECHEC"; exit 1
