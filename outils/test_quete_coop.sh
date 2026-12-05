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
	GODOT_MAX="${GODOT_MAX:-3}" GODOT_TIMEOUT=400 bash "$SLOT" "$G" --headless --path "$P" res://outils/test_quete_coop.tscn -- --role="$1" --port="$PORT" > "$LOG/$1.log" 2>&1
}
rm -f "$LOG"/*.log
# deux instances qui s'attendent : ne partir que si DEUX places du slot sont libres (sinon l'hôte occupe une place et attend un invité
# bloqué derrière les Godot des autres ; place libre = verrou non pris, test sans le garder)
libres() { local n=0; for i in $(seq 1 "${GODOT_MAX:-3}"); do flock -n "/tmp/godot_slot_$i.lock" true 2>/dev/null && n=$((n+1)); done; echo $n; }
for _ in $(seq 1 600); do [[ $(libres) -ge 2 ]] && break; sleep 2; done
lance hote & H=$!
for _ in $(seq 1 60); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; sleep 1; done
sleep 1
lance invite & I=$!
wait "$I"; ri=$?; wait "$H"; rh=$?
echo "--- hôte (rc=$rh) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/hote.log"
echo "--- invité (rc=$ri) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/invite.log"
# verdict lu dans les journaux (le code de sortie de la console Godot n'est pas fiable)
if grep -aq "TEST_QUETE_COOP hote OK" "$LOG/hote.log" && grep -aq "TEST_QUETE_COOP invite OK" "$LOG/invite.log" \
		&& ! grep -aq "TEST ECHEC\|SCRIPT ERROR\|Parse Error" "$LOG/hote.log" "$LOG/invite.log"; then
	echo "TEST QUETE COOP : OK"; exit 0
fi
echo "TEST QUETE COOP : ÉCHEC"; exit 1
