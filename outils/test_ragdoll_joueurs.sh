#!/usr/bin/env bash
# Chantier net/ragdoll_joueurs : un joueur projeté par un autre subit le ragdoll (répliqué), se relève, reprend la main ; mort pendant une saisie ; 2 Godot HEADLESS.
# EXTRA="--sans-ragdoll-joueur" : comportement d'avant (le test doit alors ÉCHOUER). Port au hasard par défaut.
# Usage : bash outils/test_ragdoll_joueurs.sh   (GODOT, PORT [au hasard], GODOT_MAX>=2, EXTRA, TMPDIR). Verdict lu dans les journaux (rc Godot peu fiable).
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -w "$ICI")"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"
SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_ragdoll_joueurs"; mkdir -p "$LOG"
lance() {  # role
	GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT="${GODOT_TIMEOUT:-600}" bash "$SLOT" "$G" --headless --fixed-fps 60 --path "$P" res://outils/test_ragdoll_joueurs.tscn -- --role="$1" --port="$PORT" ${EXTRA:-} > "$LOG/$1.log" 2>&1
}
rm -f "$LOG"/*.log
lance hote & H=$!
for _ in $(seq 1 90); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; kill -0 $H 2>/dev/null || break; sleep 1; done
sleep 1
lance invite & I=$!
wait "$I"; ri=$?; wait "$H"; rh=$?
echo "--- hôte (rc=$rh) ---"; grep -a "TEST\|ERROR\|SCRIPT\|Parse" "$LOG/hote.log"
echo "--- invité (rc=$ri) ---"; grep -a "TEST\|ERROR\|SCRIPT\|Parse" "$LOG/invite.log"
nko=$(grep -ac "TEST ECHEC\|SCRIPT ERROR\|Parse Error" "$LOG/hote.log" "$LOG/invite.log" | awk -F: '{s+=$2} END{print s+0}')
if [[ "$nko" = 0 ]] && grep -aq "TEST_RAGDOLL hote OK" "$LOG/hote.log" && grep -aq "TEST_RAGDOLL invite OK" "$LOG/invite.log"; then
	echo "TEST RAGDOLL : OK"; exit 0
fi
echo "TEST RAGDOLL : ÉCHEC"; exit 1
