#!/usr/bin/env bash
# Lot Q (COOP #5) : 2 Godot HEADLESS (hôte + invité) — double récompense de quête : l'invité finit une quête pendant la perte de
# l'hôte puis se reconnecte. Port 25391. Usage : bash outils/test_quete_coop.sh
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -m "$ICI")"
PORT="${PORT:-25391}"
SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_quete_coop"; mkdir -p "$LOG"
lance() {  # role
	GODOT_MAX="${GODOT_MAX:-3}" GODOT_TIMEOUT=660 bash "$SLOT" "$G" --headless --path "$P" res://outils/test_quete_coop.tscn -- --role="$1" --port="$PORT" > "$LOG/$1.log" 2>&1
}
rm -f "$LOG"/*.log
# deux instances qui s'attendent : on PREND d'abord deux places du slot (verrous tenus par ce script), puis on les rend et on lance
# aussitôt les deux Godot par le slot (l'invité réessaie de rejoindre tant que l'hôte n'écoute pas). Sans cela l'hôte occupait une
# place et attendait un invité bloqué derrière les Godot des autres agents.
pris=()
while [[ ${#pris[@]} -lt 2 ]]; do
	for i in $(seq 1 "${GODOT_MAX:-3}"); do
		[[ ${#pris[@]} -ge 2 ]] && break
		[[ " ${pris[*]} " == *" $i "* ]] && continue
		exec {fd}>"/tmp/godot_slot_$i.lock"
		if flock -n "$fd"; then pris+=("$i"); eval "fd_$i=$fd"; else exec {fd}>&-; fi
	done
	[[ ${#pris[@]} -lt 2 ]] && sleep 1
done
rendre() { local v="fd_$1"; flock -u "${!v}"; eval "exec ${!v}>&-"; }
rendre "${pris[0]}"; lance hote & H=$!
rendre "${pris[1]}"; lance invite & I=$!
wait "$I"; ri=$?; wait "$H"; rh=$?
echo "--- hôte (rc=$rh) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/hote.log"
echo "--- invité (rc=$ri) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/invite.log"
# verdict lu dans les journaux (le code de sortie de la console Godot n'est pas fiable)
if grep -aq "TEST_QUETE_COOP hote OK" "$LOG/hote.log" && grep -aq "TEST_QUETE_COOP invite OK" "$LOG/invite.log" \
		&& ! grep -aq "TEST ECHEC\|SCRIPT ERROR\|Parse Error" "$LOG/hote.log" "$LOG/invite.log"; then
	echo "TEST QUETE COOP : OK"; exit 0
fi
echo "TEST QUETE COOP : ÉCHEC"; exit 1
