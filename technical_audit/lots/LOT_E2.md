# Lot E2 — ERROR et WARNING moteur de la session de 8 h

Branche `audit/fix_e2_moteur` (worktree `Jeux/nordique_lotJ`), à partir de 7c09a96f. Aucune nouvelle fonctionnalité, gameplay et
direction artistique inchangés. Données : `audit_sessions/s8h_521dc198/` (`moteur.log` = piles GDScript, `session.log` = action du bot,
`resume.txt`). Godot 4.7.2, headless, une instance à la fois. Vraie partie `user://sauvegarde.json` jamais touchée (les lancements
portent `--`, le jeu écrit `sauvegarde_test_<dossier>.json`).

| # | Message (nombre sur 8 h) | Qui | Verdict |
|---|--------------------------|-----|---------|
| 1 | `The axis Vector3 (…) must be normalized` (11 ERROR, quaternion.cpp:290) | `EnvNuee._amplifier_battement` (env_nuee.gd:113), 1re nuée de chauves-souris | **corrigé** |
| 2 | `Can't disable contact monitoring during in/out callback` (6) + `Disabling a CollisionObject node during a physics callback` (6) | `ObjetVivant._contact` -> `recevoir_choc` -> `casser` -> `endormir` (objet_vivant.gd:152 et :319) | **corrigé** |
| 3 | `Target and up vectors are colinear` (610 WARNING, basis.cpp:1045) | `EnvNuee._animer` (env_nuee.gd:450), seul appelant | **corrigé** (base identique) |
| 4 | Jolt : `scale of (0.999883, 0.879, 0.999883) is not supported` (28 ERROR, 14 os × 2 morts) | ragdoll du JOUEUR (`corps_joueur._chuter` -> `Ragdoll.equiper`), mort pendant la transition accroupi -> debout | **non corrigé : à arbitrer** (§4) |

## 1. Axe de quaternion non normalisé (ailes des chauves-souris)

- Pile (moteur.log) : `_amplifier_battement` (env_nuee.gd:113) depuis `_creer`, une seule fois par processus (`_amplifie` statique), à
  l'entrée de la crypte/grotte où la nuée est créée (`--env-maison`, activé par `--config-joueur`).
- Cause : `d = qm⁻¹ · q` puis `axe = d.get_axis()`. `Quaternion.get_axis()` rend `(x, y, z)` BRUT quand `|w| > 1 − ε` (petits angles :
  axes de longueur ~0,003 dans le journal) et, ailleurs, divise par `√(1 − w²)` : une clé pas tout à fait unitaire gonfle l'axe
  (`(0.272781, −0.225007, 0.936058)`, longueur² 1,0012 > tolérance 0,001). `Quaternion(axe, angle)` refuse alors l'axe.
- Effet : dans les versions avec vérifications (éditeur, `--headless` de la suite, exe de débogage) la clé refusée reste à l'IDENTITÉ,
  donc retombe sur la pose moyenne (battement manquant sur ces 11 clés sur 300, dont une à 0,05 rad d'écart mesuré). Dans un exe
  « release » (pas de MATH_CHECKS) l'axe brut est utilisé : résultat quasi identique au correctif.
- Correctif : `EnvNuee.amplifier_rotation(d, facteur)` — `d` normalisé, axe = `(x, y, z).normalized()` (repli UP pour un angle nul,
  comme avant). Même formule, même pose moyenne, même facteur 1,9.

## 2. Casse d'un objet de décor dans son propre rappel de contact

- Piles (moteur.log, 6 fois chaque) : `_contact` (objet_vivant.gd:196, signal `body_entered`) -> `recevoir_choc` (:293) -> `casser`
  (:313 `endormir` -> :152 `contact_monitor = false` ; :319 `process_mode = DISABLED`). Actions du bot à ce moment : `combat`, `marcher`,
  `sorts`… (objet tombé ou bousculé qui se brise en heurtant le sol : chute de plus de ~2 m/s d'écart de vitesse au-delà du seuil de sa
  matière). Même chemin pour un objet lancé par la télékinésie (rappel `body_entered` du corps lancé -> `ImpactsLances.objet_touche` ->
  `recevoir_choc` sur l'objet lui-même).
- Vérifié par le test (cas b) : le moteur ne refuse que dans le rappel de l'objet LUI-MÊME ; brisé depuis le rappel d'un autre corps,
  aucune ERROR, même sans correctif.
- Effet avant correctif (mesuré par le test) : la surveillance des contacts restait ALLUMÉE sur l'objet brisé (refus du moteur).
- Correctif (objet_vivant.gd), sur le modèle déjà utilisé par `Cassable._contact` (`casser.call_deferred`) :
  - `endormir()` : `contact_monitor = false` différé (`_couper_contacts`), appliqué seulement si l'objet dort encore (un réveil dans la
    même image garde la surveillance : cas c du test) ;
  - `casser()` : `process_mode = DISABLED` différé (`_sortir_si_casse`, seulement si l'objet est toujours brisé : une partie relue qui le
    remet entier dans la même image n'est pas annulée). Calques et masque passent à 0 et l'objet est caché TOUT DE SUITE comme avant :
    rien ne le touche ni ne le voit dans l'intervalle (jusqu'au vidage des appels différés de l'image en cours).
- `cassable.gd` (urnes, tonneaux de crypte) : déjà sain (`casser.call_deferred` depuis `_contact`, `set_deferred("disabled")`).

## 3. `looking_at` colinéaire (610 avertissements)

- Pile : 610/610 `_animer` (env_nuee.gd:450) <- `_process` (:300). Aucun autre appelant dans la session.
- Cause : `Basis.looking_at(dir, UP)` quand une chauve monte ou descend à la verticale (plafond de perchoir) : le moteur avertit puis
  prend `UP.get_any_perpendicular()` = `(0, 0, −1)` comme axe X.
- Correctif : `EnvNuee.base_regard(dir)` — même condition que le moteur (`UP × (−dir)` quasi nul) ; dans ce cas, `looking_at` avec un
  haut de repli `(−dir) × FORWARD` qui donne EXACTEMENT le même axe X que le repli du moteur. Comparé au vrai `Basis.looking_at`
  (7 directions dont 4 verticales) : écart max 2·10⁻⁷. Aucun changement visible.

## 4. Échelle Jolt du ragdoll : (0.999883, 0.879, 0.999883) — NON CORRIGÉ, à arbitrer

- Qui : le **joueur**. Pile : `_creer_os` (ragdoll.gd:160) <- `_construire` <- `equiper` <- `_chuter` (corps_joueur.gd:139) <- `_process`
  (corps_joueur.gd:315). Action du bot : `mort` (t=6316 s, juste après `mouvements` à t=6314 s ; 2e fois en fin de session). 14 os × 2 =
  28 lignes par mort.
- Cause : l'écrasement visuel de l'accroupi, `corps.scale.y = lerpf(1.0, ACCROUPI_CORPS = 0.78, accroupi_k)` (joueur.gd:298).
  0,879 = k 0,55 : `_a_mouvements` relâche l'accroupi à sa fin, et la mort arrive pendant la transition (9/s). Un joueur tué
  pleinement accroupi donnerait 0,78 (22 %). Après la mort, `_furtivite` force `accroupi = false` et le corps revient à 1,0 en ~0,1 s
  PENDANT que le ragdoll simule. Les avatars des autres joueurs en coop ont le même écrasement (`avatar_distant.gd:293`).
- Ce n'est PAS le cas des gardes (carrure voulue, ≤ 1,4 %, permanente) : effet visuel de gameplay, transitoire, jusqu'à 22 %. Jolt
  prend une échelle uniforme moyenne (0,9596) : formes de collision du cadavre ~4 % trop petites en hauteur et en largeur pendant
  l'écrasement.
- La liste blanche (`outils/erreurs_moteur_connues.txt`) accepte TOUTE échelle (`A scale of .*`) alors que sa justification ne couvre que
  les gardes ≤ 1,4 % : ce cas passe donc inaperçu en STRICT.
- Pourquoi pas corrigé : toute correction change l'apparence de la mort accroupie. Propositions :
  1. **Remettre l'écrasement à 1 au moment de la mort**, avant `Ragdoll.equiper` (`accroupi_k = 0`, `corps.scale.y = 1`, capsule et
     yeux) : le corps reprend d'un coup sa hauteur debout à l'instant de la chute (aujourd'hui : en ~0,1 s, pendant la chute). Change
     l'image de la mort accroupie (une image), formes de ragdoll exactes.
  2. Construire le ragdoll après le retour à 1 (≤ 0,11 s plus tard) : la chute démarre un peu plus tard (animation figée entre-temps).
  3. Ne rien changer à l'image et resserrer la liste blanche : une entrée bornée aux échelles réelles des gardes (bornes à tirer de
     garde_maison.gd / gardes_village.gd), une entrée distincte et commentée pour la mort accroupie du joueur (composante Y entre 0,78 et 1).

## Tests

`outils/test_erreurs_moteur_e2.gd` (ajouté à `tous_les_tests.sh`, ~10 s, sans monde : scène minimale) — compte les messages du moteur
dans le processus (`LT.CompteurErreurs`, Logger) et vérifie le comportement :
1. battement : 0 ERROR ; les 300 clés unitaires, angle = angle d'origine × 1,9 autour de la même pose moyenne, axe inchangé ;
2. base de vol : 0 WARNING pour 7 directions dont 4 verticales ; identique au vrai `Basis.looking_at` (qui, lui, avertit 4 fois :
   ces 4 WARNING de référence sont attendus et vérifiés) ;
3. casse : (a) objet de verre tombé de 3 m, brisé dans SON rappel de contact : 0 ERROR, sorti de la simulation, contacts coupés,
   sans collision, caché ; (b) objet endormi brisé dans le rappel d'un autre corps : brisé, sorti de la simulation ; (c) endormi puis
   réveillé dans la même image : contacts toujours surveillés ; endormi : coupés.

Résultats (2026-12-04, headless) :
- avec correctifs : `TEST ERREURS MOTEUR E2 : OK`, 0 ERROR (hors EOS), 4 WARNING (référence, attendus) ;
- SANS correctifs (anciens corps de fonction remis à l'identique, test inchangé) : `ECHEC`, rc=1 — 11 ERROR « must be normalized »
  (les MÊMES 11 axes que la session), 4 WARNING colinear (+4 de référence), 1 + 1 ERROR de rappel de contact ; 6 vérifications en ÉCHEC.
- Non-régression (`STRICT=1 TEMPS_MAX=600 outils/tous_les_tests.sh <test>`, journaux /tmp/e2/suite*) : test_erreurs_moteur_e2 OK
  (0 ERR), test_cassables_partout OK, test_objets_vivants OK (1er essai à 240 s : délai dépassé, machine chargée par d'autres Godot ;
  OK en 199 s avec TEMPS_MAX=600), test_degats_ragdoll OK, test_casse_realiste OK (SUITE=etendue), test_tk_camp_depart OK
  (SUITE=etendue). Les ERR comptées de ces tests sont toutes dans la liste blanche (verdict STRICT OK).
- Non exécuté : une nouvelle session de 8 h (à relancer après fusion pour confirmer 0 ERROR de ces trois sources).
