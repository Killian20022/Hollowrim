#!/usr/bin/env bash
# Audit lot C : 2 Godot HEADLESS (hôte + invité) — duplications coop : objet de décor / pièce d'étal pris par deux, double vente,
# restes de coffre à l'arrivée et à la reconnexion, récompenses de quêtes, objets remis, hôte perdu. Port 25386. Usage : bash outils/test_duplication_coop.sh
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -m "$ICI")"
PORT="${PORT:-25386}"
SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_duplication_coop"; mkdir -p "$LOG"
lance() {  # role
	GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=360 bash "$SLOT" "$G" --headless --path "$P" res://outils/test_duplication_coop.tscn -- --role="$1" --port="$PORT" > "$LOG/$1.log" 2>&1
}
rm -f "$LOG"/*.log
lance hote & H=$!
for _ in $(seq 1 60); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; sleep 1; done
sleep 1
lance invite & I=$!
wait "$I"; ri=$?; wait "$H"; rh=$?
echo "--- hôte (rc=$rh) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/hote.log"
echo "--- invité (rc=$ri) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/invite.log"
# verdict lu dans les journaux (le code de sortie de la console Godot n'est pas fiable)
if grep -aq "TEST_DUPLICATION_COOP hote OK" "$LOG/hote.log" && grep -aq "TEST_DUPLICATION_COOP invite OK" "$LOG/invite.log" \
		&& ! grep -aq "TEST ECHEC\|SCRIPT ERROR\|Parse Error" "$LOG/hote.log" "$LOG/invite.log"; then
	echo "TEST DUPLICATION COOP : OK"; exit 0
fi
echo "TEST DUPLICATION COOP : ÉCHEC"; exit 1
