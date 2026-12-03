#!/usr/bin/env bash
# $1 = étiquette (avant/apres) ; lance la sélection du lot G, STRICT=1, suite étendue
cd /mnt/c/Users/lopezk19/Jeux/nordique_lotG
OUT=/tmp/lotG_out/$1; mkdir -p "$OUT"
: > "$OUT/resume.txt"
for m in ${MOTIFS:-test_villageois test_vie test_draugr test_gel_exterieur test_gel_distance test_garde test_salle_active test_combat_guide test_patrouille test_retour_combat test_faune test_cadavres_couches test_chargement test_factions test_dragon_sous_terre}; do
  STRICT=1 SUITE=etendue JOURNAUX="$OUT" bash outils/tous_les_tests.sh "$m" 2>&1 | tee -a "$OUT/brut.txt" | grep -E "^(OK|ÉCHEC|ECHEC)|résumé|Résumé" >> "$OUT/resume.txt"
done
echo FIN >> "$OUT/resume.txt"
