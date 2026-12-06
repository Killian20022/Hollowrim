# Lot CORR K3 — nouveau coup 3 de l'épée issu d'une capture (2026-12-06)

Branche `corr/coup3_1206` (base 227c01f5). Rien fusionné, rien poussé.

## Choix
- Source : Mixamo « Sword And Shield Slash (3) » (sword_and_shield_pack), images 18 -> 28, déjà extraite dans coups_mixamo.json (`ss_slash_3`). Chaîne v6 inchangée (creer_action_mixamo : poignet verrouillé, arc guidé, creux, fondu en S ; LIM_MX inchangé). Aucune clé posée à la main.
- Pourquoi : ~800 essais Blender (--fouet) sur 6 sources (ss_slash_2/3, ss_attack_2/3/4, revers, interieur). Seule `ss_slash_3` tient fil >= 70° ET main à l'écran à 100 % (proxy Blender) : le geste est un coup MONTANT bas-gauche -> haut-droite (la main monte au lieu de plonger). Distinct du coup 1 (diagonale descendante), du coup 2 (revers horizontal) et du coup 4 (estoc). `revers` : pointe hors écran ; `interieur` : poignet très plié, non retenu.
- Réglages : cadrage (-20, 25, -20), amplitude 0,45, poignet ((-28,30),(-29,-18)), arc (0,13 ; 0,23 ; 0,6), creux 0,03, temps [(18,0),(20,.10),(21,.13),(27,.23),(28,.30),(28,.54)].
- L'ancien clip reste dans la bibliothèque : `coup_t6_ancien` (FPS et corps TPS). Les finishers gardent COUP_T6_AVANT_CADRAGE.

## Chiffres (outils/mesure_main_combo.gd --seq=epee, 1re personne, 1280x720)
| | avant | après |
|---|---|---|
| coup 3 attaque, main hors champ | 16/16 | 1/16 |
| coup 3 récupération, main hors champ | 12/12 | 0/12 |
| main à l'écran (attaque+récup.) | 0 % | 27/28 = 96 % |
| fil moyen (Blender / test_combat_epee) | 73° / 72° (test : 70° du lot K) | 72° / 72° |
| poignet coup 3 | flexion -21..45, incl. -32..-18 | flexion -11..30, incl. -32..-29 (dans LIM_MX/butées des autres coups) |
Autres épées avec le nouveau coup 3 : epee_soldat 9/13 + 15/15 -> 0/13 + 0/15 ; epee_longue 14/16 + 12/12 -> 1/16 + 0/12 ; dague 9/11 + 11/16 -> 0 + 0.
Coups 1, 2 : mesures identiques ; clips coup_a6/b6/c6 identiques à 1e-6 près dans bras_epee.tres. Masse, marteau : identiques. Coup 4 (épée) : clip inchangé mais attaque hors champ 12 -> 6 (l'enchaînement part de la nouvelle fin de coup 3), amélioration non voulue mais sans risque.
Mesures brutes : Jeux/captures/coups_1206/coup3_capture/mesures/{base,apres1,av_all,ap_all}.

## Tests
- test_combat_epee : RESULTAT OK (coup 3 : fil 72°). Le test exigeait « taille horizontale droite -> gauche » : remplacé par « coup montant bas-gauche -> haut-droite » (d.x > 0,4, d.y > 0,4).
- test_arme_deux_mains : ECHECS 0 (39 vérifications), OK. test_combo_ordre : OK.
- `bash outils/test_tout_reseau.sh test_combat_coop` : OK (53 s), 0 SCRIPT ERROR.
- test_coups_tps : 3 échecs (lourd_vertical, claymore main gauche, poignet 43,9° > 40°) IDENTIQUES avec l'ancien mapping du coup 3 (43,8°) : préexistants, non liés.

## Fichiers
gestes_bras_epee.py + bras_epee.tres (FPS), coups_tps.json + corps_coups_tps.res + corps_coups_tps.gd (3e personne, ss_slash_3 extrait/retargeté, images [12,19,21,27,40] retour 46), test_combat_epee.gd, captures_coups_1206.gd (mode combo4).

## Preuves
Jeux/captures/coups_1206/coup3_capture/ : {avant,apres}/ epee_coup3_{fps,tps}.mp4 + _ralenti.mp4 + planche 16 images, combo_{fps,tps}.mp4 + planche 4x4 (une ligne par coup) ; planche_avant_apres_{epee_coup3,combo}_{fps,tps}.png (AVANT en haut). Films en 640x360 (rendu 480x270 PS1, comme les lots précédents).

## Réserves
- Relecture par un œil neuf : NON faite (pas d'outil de sous-agent dans ce fil) ; à lancer par Max sur les planches. Ma propre grille : main toujours visible, lame qui monte en diagonale, impact au mannequin ; en 1re personne l'épée croise la torche à gauche aux premières images ; en 3e personne le bras tient l'épée dressée assez longtemps en fin de coup.
- Direction du coup 3 changée (montant et non plus taille horizontale) : à valider par l'utilisateur.
- Worktree `nordique_coup3_avant` (227c01f5) créé pour les films « avant » ; `addons/` copié (non versionné, sans le doublon à plat de nordique_coups qui provoque des SCRIPT ERROR).
