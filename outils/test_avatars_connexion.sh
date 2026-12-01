#!/usr/bin/env bash
# Monde bâti hors ligne puis connecté : les avatars s'affichent des deux côtés. Usage : bash outils/test_avatars_connexion.sh   (GODOT, PORT)
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"; SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_avatars_connexion"; mkdir -p "$LOG"; rm -f "$LOG"/*.log
lance() { GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=900 bash "$SLOT" "$G" --headless --path "$P" --script res://outils/test_avatars_connexion.gd -- --nouvelle --role="$1" --port="$PORT" > "$LOG/$1.log" 2>&1; }
lance hote & H=$!
for _ in $(seq 1 300); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; sleep 1; done
lance invite & I=$!
wait "$I"; wait "$H"
for r in hote invite; do echo "--- $r ---"; grep -a "TEST\|SCRIPT ERROR\|Parse Error" "$LOG/$r.log"; done
if grep -aq "TEST_AVATARS hote OK" "$LOG/hote.log" && grep -aq "TEST_AVATARS invite OK" "$LOG/invite.log"; then echo "TEST AVATARS : OK"; exit 0; fi
echo "TEST AVATARS : ECHEC"; exit 1
