#!/usr/bin/env bash
# Chargement long d'un invité (25 s simulées, boucle bloquée) : hôte + invité headless. Usage : [PORT=<port libre>] [ARGS=--sans-annonce] bash outils/test_chargement_invite.sh
# Sans ARGS : l'invité annonce son chargement -> doit rester connecté. ARGS=--sans-annonce : CONTRÔLE (état d'avant) -> l'hôte doit le couper.
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -w "$ICI")"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"
SLOT=/tmp/godot_slot.sh
LOG="${TMPDIR:-/tmp}/test_chargement_invite"; mkdir -p "$LOG"; rm -f "$LOG"/*.log
lance() {
	GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=400 bash "$SLOT" "$G" --headless --path "$P" res://outils/test_chargement_invite.tscn -- --role="$1" --port="$PORT" ${ARGS:-} > "$LOG/$1.log" 2>&1
}
lance hote & H=$!
for _ in $(seq 1 90); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; kill -0 $H 2>/dev/null || break; sleep 1; done
sleep 1
lance invite & I=$!
wait "$I"; wait "$H"
grep -a "TEST\|RESEAU\|SCRIPT\|Parse" "$LOG/hote.log" "$LOG/invite.log" | cut -c1-200
if grep -aq "TEST_CHARGEMENT hote OK" "$LOG/hote.log" && ! grep -aq "TEST ECHEC" "$LOG/hote.log" "$LOG/invite.log"; then echo "TEST CHARGEMENT : OK"; exit 0; fi
echo "TEST CHARGEMENT : ÉCHEC"; exit 1
