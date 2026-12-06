# Lot CORR K — coups d'arme cassés (COUP-1, COUP-2, COUP-3), 2026-12-06

Branche `corr/coups_1206`, base 42e1ccba. Rien fusionné.

## Causes et correctifs
- COUP-1 (épée, coup 3, fil 31°) : 3e41dee9 puis d0fb4f9a ont recadré le clip `coup_t6` (cadrage 5/48/-25, amplitude 0,3, repère de main 25/10/45) pour garder la main à l'écran en 1re personne. Fil mesuré : 70° (avant) -> 59° (passe 1) -> 31° (passe 2). Correctif : clip d'avant rétabli (régénéré depuis gestes_bras_epee.py, identique à 1e-6 près), commit 7721e185. Fil 70°.
  Recherche d'un réglage tenant fil >= 70° ET main visible (Blender --fouet puis outils/mesure_main_combo.gd, ~100 essais cadrage / balayage / amplitude / main / tranchant) : aucun. Les réglages à fil >= 72° (balayage fort) envoient la main contre l'oeil ou hors écran. Défaut A de l'exe 8 (main hors champ au coup 3, 1re personne : 16/16 images à l'attaque, 12/12 en récupération) = DÉFAUT CONNU qui revient ; à traiter par le cadrage du viewmodel, pas par le geste.
- COUP-2 (claymore c2_a hors face) : c6361fec a ajouté une torsion d'avant-bras jusqu'à -78° (`tranchant`, theta_max 85) sur c2_a et c2_b. c2_b a ensuite été remplacé (482aad29), c2_a est resté. Correctif : pistes lowerarm_r et hand_r de c2_a remises à leur valeur d'avant c6361fec (fc5c9071). Coût : le tranchant de c2_a mène à ~34° de fil (mesure de c6361fec) au lieu de 20° ; le coup touche.
- COUP-3 (Coeur de braise, sprint_2m, poings à 4,4 cm) : a48177e4 a introduit `deviation_poignet_g_2m` avec 0,0 par défaut ; les trois armes à deux mains ne l'ont jamais renseigné, donc le poignet gauche avait un cône nul et le poing gauche ne rejoignait pas la poignée au sprint (6,6 cm d'écart). Avec `--ik-gauche-ancien` (35°) : 8,3 cm. Correctif : `deviation_poignet_g_2m = 25.0` dans claymore, claymore_longue, coeur_de_braise (critère 25°). Sprint : 4,4 -> 6,9 cm (1re personne), 4,9 -> 7,5 cm (3e personne).
  Les masses / marteaux gardent 0,0 (hors périmètre : test_gestes_familles des masses échouait déjà, probablement la même cause).

## Tests (sortie réelle)
- test_combat_epee : RESULTAT : OK (coup 1 74°, coup 2 82°, coup 3 70°, coup 4 70°).
- test_arme_deux_mains : ECHECS : 0 (39 vérifications), RESULTAT : OK (avant : 1 échec poings + 3 coups à 0 touche, par arme).

## Mesures de poignet (Blender --fouet, coups d'épée)
coup_t6 flexion -21..45, inclinaison -32..-18, fil 73 ; coup_a6 -28..-11 / -32..-18 ; coup_b6 -16..8 / -32..-18 ; coup_c6 -11..8 / -32..-28. Flexion <= 60 OK ; l'inclinaison atteint -32° (butée LIM_MX validée, inchangée) donc dépasse les 25° du brief : hérité des coups validés v6, non modifié ici.

## Preuves
`Jeux/captures/coups_1206/{avant,apres}/` : planche 16 images + film .avi/.mp4 (30 i/s) + _ralenti.mp4 (x0,25), 1re personne et 3e personne (derrière l'épaule), pour épée coup 3, claymore c2_a, Coeur de braise sprint ; `planche_avant_apres_*.png` (AVANT en haut). Outil : `outils/captures_coups_1206.gd`.
Relecture par un agent neuf : non faite (pas d'outil de sous-agent disponible dans ce fil) ; à lancer par Max.

## COUP-1 : essai de recadrage du viewmodel (2026-12-06, soir) — NON RETENU
Essai : décalage lissé du viewmodel (AvantBras.reculer, meta `recadre_vm`, actif seulement pendant le clip `coup_t6`, cible = main gardée à 0,10 m du bord, vitesse bornée, entrée/sortie lissées ; la cible de l'IK gauche le suivait). Patch conservé hors dépôt : /tmp/coup1_recadrage_essai.patch (code revenu à l'état de 026f269e).
Mesure (outils/mesure_main_combo.gd --seq=epee, images hors champ du coup 3, attaque 16 / récupération 12) :
- avant : 16 / 12 ; décalage y <= 0,05 m : 13 / 12 ; y <= 0,14 m : 8 / 12 ; y <= 0,25 m : 7 / 11 ; y <= 0,45 m : 4 / 2.
- Le coup 3 emmène la main vers le BAS de l'écran (jusqu'à 60 % de la hauteur sous le bord) : la ramener demande de monter le viewmodel de ~0,45 m, ce qui fait entrer l'épaule/la manche de maille qui remplit l'écran (planche essai à 0,45 m : manche plein cadre, illisible). Un décalage plus modeste ne tient pas la main (critère 90 % hors d'atteinte).
- Conclusion : le recadrage du viewmodel seul ne suffit pas pour ce geste sans dégrader la vue ; il faudrait soit un clip moins ample vers le bas (hors consigne), soit accepter la main hors champ à la récupération. À arbitrer par l'utilisateur.
