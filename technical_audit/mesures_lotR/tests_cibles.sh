#!/bin/bash
# tests.sh <etiquette> : lance la liste ciblée (args et --fixed-fps comme tous_les_tests.sh), un Godot à la fois via godot_slot
G=/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe
W=/mnt/c/Users/lopezk19/Jeux/nordique_lotR; P=$(wslpath -w $W)
E="$1"; D=/tmp/lotR/tests_$E; mkdir -p $D; R=$D/resume.txt; : > $R
LISTE="${LISTE:-test_exclusions_rayons test_combat_epee test_coups_tps test_arc_joueur test_archer test_magie test_effets_magie test_articulations_magie test_gestes_magie test_sons_magie test_pixel_fx_magie test_impacts_lances test_lancer_double test_projectiles_plantes test_releve_sol test_degats_projection test_degats_ragdoll test_degats_sanctuaire test_ragdoll test_ragdoll_esprit test_mort_ragdoll test_telekinesie test_sorts_charges test_sorts_esprit test_draugr test_draugr_zombie test_camera_corps test_sang_v2 test_sang_v3 test_critters test_betes_quat test_mage_ia test_troll_ia test_crime test_patrouille}"
TEMPS_REEL="test_ragdoll test_mort_ragdoll test_cadavres_couches"
cd $W
for t in $LISTE; do
  a=$(grep -oE "\"$t\|[^\"]*\"" outils/tous_les_tests.sh | head -1 | tr -d '"'); args="${a#*|}"; [ -z "$a" ] && args="--nouvelle"
  [ "$t" = test_exclusions_rayons ] && args="--nouvelle"
  RAPIDE="--fixed-fps 60"; [[ " $TEMPS_REEL " == *" $t "* ]] && RAPIDE=""
  d0=$SECONDS
  GODOT_TIMEOUT=${DELAI:-600} bash /tmp/godot_slot.sh "$G" --headless $RAPIDE --path "$P" --script "res://outils/$t.gd" -- $args > $D/$t.log 2>&1; rc=$?
  se=$(grep -ac "SCRIPT ERROR" $D/$t.log); er=$(grep -a "^ERROR:" $D/$t.log | grep -vc "epic-online-services\|RID allocations\|resources still in use\|Pages in use\|ObjectDB")
  if [ $rc -eq 0 ] && ! grep -qaE "SCRIPT ERROR|(^|[^0] )ÉCHEC|ECHEC([^S]|$)|ECHECS *: *[1-9]" $D/$t.log; then s=OK; else s=ECHEC; fi
  echo "$s $t rc=$rc $((SECONDS-d0))s SE=$se ERR_hors_eos=$er" >> $R
done
echo FIN >> $R
