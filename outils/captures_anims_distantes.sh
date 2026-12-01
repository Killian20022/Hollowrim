#!/bin/bash
# Planches de l observateur (coups d epee + sort de feu vus sur l avatar de l autre) : voir test_anims_distantes.gd. AVANT=1 : comportement d avant.
# Même scénario que outils/test_anims_distantes.sh ; à chaque moment clé, chaque instance photographie l'avatar de L'AUTRE
# (caméra d'observation devant lui). Écrit captures/anims_distantes/<moment>_<hote|invite>.png
# (moments : armure, nom, accroupi, garde, coup, a_terre, mort) ; le nom du fichier porte l'observateur.
# Usage : bash outils/captures_anims_distantes.sh [dossier_sortie]    (PORT, GODOT, SLOT)
cd "$(dirname "$0")/.." || exit 1
OUT=${1:-captures/anims_distantes}
mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
W=$(wslpath -w "$(pwd)")
G=${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}
SLOT=${SLOT:-/tmp/godot_slot.sh}
[[ -f "$SLOT" ]] || cp ../godot_slot.sh "$SLOT" 2>/dev/null
PORT=${PORT:-24836}
LOG=${TMPDIR:-/tmp}/captures_anims_distantes; mkdir -p "$LOG"; rm -f "$LOG"/*.log
export GODOT_MAX=${GODOT_MAX:-4} GODOT_TIMEOUT=${GODOT_TIMEOUT:-600}
lance() {  # role
	bash $SLOT $G --path "$W" --resolution 960x540 res://outils/test_anims_distantes.tscn -- --role="$1" --port=$PORT --captures="$(wslpath -m "$OUT")" ${AVANT:+--sans-anims-distantes} > "$LOG/$1.log" 2>&1
}
lance hote & H=$!
for _ in $(seq 1 90); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; kill -0 $H 2>/dev/null || break; sleep 1; done
sleep 1
lance invite
RI=$?
wait $H; RH=$?
echo "hôte rc=$RH, invité rc=$RI"
grep -a "CAPTURE\|TEST_AVATARS\|TEST ECHEC\|SCRIPT ERROR" "$LOG"/hote.log "$LOG"/invite.log | cut -c1-200
ls "$OUT"/*.png
