#!/usr/bin/env bash
# Agent D : temps de chargement de l'exe (lancement du processus -> monde « pret » -> fonds finis), N lancements, --chrono, horodatage des lignes.
#   bash technical_audit/outils/mesure_chargement_exe.sh <exe> <dossier> [N]
set -u
EXE="$1"; OUT="$2"; N="${3:-3}"; mkdir -p "$OUT"; OW="$(wslpath -w "$OUT")"; OW="${OW//\\//}"
for i in $(seq 1 "$N"); do
  t0=$(date +%s.%N)
  GODOT_TIMEOUT=400 bash /tmp/godot_slot.sh "$EXE" --disable-vsync -- --nouvelle --paisible --chrono --banc-fps=temoin,12,5 --banc-sortie="$OW/charge_$i.json" --pose=2.5,8.5,16,4 2>&1 \
    | while IFS= read -r l; do printf '%.2f %s\n' "$(echo "$(date +%s.%N) - $t0" | bc)" "$l"; done > "$OUT/charge_$i.log"
  pret=$(grep -m1 "CHRONO TOTAL _ready" "$OUT/charge_$i.log" | cut -d' ' -f1)
  place=$(grep -m1 "BANC_FPS placé" "$OUT/charge_$i.log" | cut -d' ' -f1)
  fonds=$(grep "Ennemis : .* modèles préparés\|kit grotte : [0-9]* instances" "$OUT/charge_$i.log" | tail -1 | cut -d' ' -f1)
  echo "lancement $i : pret(_ready fini)=${pret}s place=${place}s derniers_fonds=${fonds}s"
done
