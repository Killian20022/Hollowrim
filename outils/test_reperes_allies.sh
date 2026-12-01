#!/usr/bin/env bash
# Repères des alliés (multijoueur) : 2 Godot HEADLESS (hôte + invité) ; chacun vérifie le repère de l autre (proche, 50 m, 150 m, mur, hors champ, derrière, à terre, option).
# Usage : PORT=<port libre> bash outils/test_reperes_allies.sh   (GODOT, GODOT_MAX>=2) ; ajouter --sim-latence=120 aux deux lancements via SIM="--sim-latence=120".
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -w "$ICI")"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"
SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_reperes_allies"; mkdir -p "$LOG"
lance() {  # role
	GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT="${GODOT_TIMEOUT:-600}" bash "$SLOT" "$G" --headless --path "$P" res://outils/test_reperes_allies.tscn -- --role="$1" --port="$PORT" ${SIM:-} > "$LOG/$1.log" 2>&1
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
if [[ "$nko" = 0 ]] && grep -aq "TEST_REPERES hote OK" "$LOG/hote.log" && grep -aq "TEST_REPERES invite OK" "$LOG/invite.log"; then
	echo "TEST REPERES : OK"; exit 0
fi
echo "TEST REPERES : ÉCHEC"; exit 1
