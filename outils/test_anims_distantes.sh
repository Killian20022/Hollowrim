#!/usr/bin/env bash
# Lot 4b multijoueur : anims d'attaques distantes (coups, sorts, jets, rayon noir, TK) vus par l'observateur.
# équipement + armure visibles / nom flottant / à terre + relevé / mort + réapparition / déconnexion.
# Usage : bash outils/test_anims_distantes.sh   (GODOT, PORT [24831], GODOT_MAX>=2). Verdict lu dans les journaux (rc Godot peu fiable).
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -w "$ICI")"
PORT="${PORT:-24831}"
SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_anims_distantes"; mkdir -p "$LOG"
lance() {  # role
	flock /tmp/hollowrim_rendu.lock -c "true"; GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT="${GODOT_TIMEOUT:-600}" bash "$SLOT" "$G" --headless --fixed-fps 60 --path "$P" res://outils/test_anims_distantes.tscn -- --role="$1" --port="$PORT" ${LAG:+--sim-latence=$LAG} ${DEBUG:+--debug} ${AVANT:+--sans-anims-distantes} > "$LOG/$1.log" 2>&1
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
if [[ "$nko" = 0 ]] && grep -aq "TEST_ANIMS hote OK" "$LOG/hote.log" && grep -aq "TEST_ANIMS invite OK" "$LOG/invite.log"; then
	echo "TEST ANIMS : OK"; exit 0
fi
echo "TEST ANIMS : ÉCHEC"; exit 1
