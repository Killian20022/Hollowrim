#!/usr/bin/env bash
# Audit (tests réseau, LOT_N) : lots G et D en coop, monde réel des deux côtés. 2 Godot HEADLESS (hôte + invité).
#   bash outils/test_gel_depouilles_coop.sh   (GODOT, PORT, GODOT_MAX>=2, TMPDIR)
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"; SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_gel_depouilles_coop"; mkdir -p "$LOG"; rm -f "$LOG"/*.log
lance() { GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=900 bash "$SLOT" "$G" --headless --path "$P" --script res://outils/test_gel_depouilles_coop.gd -- --nouvelle --role="$1" --port="$PORT" > "$LOG/$1.log" 2>&1; }
lance hote & H=$!
for _ in $(seq 1 400); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; sleep 1; done
lance invite & I=$!
wait "$I"; wait "$H"
for r in hote invite; do echo "--- $r ---"; grep -a "TEST\|SCRIPT ERROR\|Parse Error" "$LOG/$r.log"; done
if grep -aq "SCRIPT ERROR\|Parse Error" "$LOG/hote.log" "$LOG/invite.log"; then echo "TEST GEL DEPOUILLES COOP : ECHEC (erreurs de script)"; exit 1; fi
if grep -aq "TEST_GEL_DEPOUILLES_COOP hote OK" "$LOG/hote.log" && grep -aq "TEST_GEL_DEPOUILLES_COOP invite OK" "$LOG/invite.log"; then echo "TEST GEL DEPOUILLES COOP : OK"; exit 0; fi
echo "TEST GEL DEPOUILLES COOP : ECHEC"; exit 1
