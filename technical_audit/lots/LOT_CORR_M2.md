# Lot CORR M2 — nœuds et mémoire de la 2e session de 8 h (graine 7, a0843e99)

Branche `corr/memoire2` (worktree `nordique_corrM2`, base a0843e99). Brief : `Jeux/brief_corrections_1205.md`. Suite de LOT_CORR_M
(ses mesures ne sont pas refaites). Sorties brutes dans `captures/lotm2/` (non commitées) ; mesures « avant » dans un worktree
temporaire `Jeux/_m2_base` (a0843e99 + outils de ce lot recopiés, `.godot` copié).

## 0. Résumé

| Point | Résultat |
|---|---|
| Cause mesurée de la croissance « au fil des jours de jeu » | **`ArmureVisible._mats`** gardait à vie les matières, et avec elles les textures HD, de chaque glb d'armure déjà vu. L'étal de Brodd change de pièces tous les 2 jours de jeu. **43,5 Mo pour 36 glb** après 20 réassorts. Corrigé (f21e2fb6). |
| Jours de jeu accélérés (24 jours, joueur immobile) | **+39,5 Mo sans, +12,8 Mo avec** (avec : la mémoire monte et descend selon ce que l'étal expose, elle ne s'accumule plus) |
| Deux registres sans borne de plus (petits) | `PixelFxFeux._anciens` (+~1 400 entrées en 8 h, 50a21811) ; `Vie._annonce_t` (+1 entrée par ennemi vu près d'un civil, 7ccef80d) |
| Nœuds +154/h | pas de croissance liée au temps : population vivante au moment des relevés + sacs lâchés par le bot (§2) |
| Orphelins 891 → 1 023/1 153 | oscillent entre 891 et 1 199 selon le contenu des lieux gardé hors de l'arbre ; aucune hausse continue (§2) |
| corps_butin 48 → 71 | sacs lâchés par `ramasser_jeter` : 6,3 nœuds et 59 Ko par sac (mesure H). Ils persistent par conception (§2) |
| Cycle des ennemis | **exclu comme cause principale** : 2,2 Ko par ennemi sans mort, 5,6 Ko avec mort (300 ennemis chacun) |
| FPS 49,5 et 12 images > 250 ms | **ce n'est pas la sonde.** Chute brutale de 59,5 à ~47 FPS à t ≈ 6 800 s (15 h 34), sur toutes les actions. La sonde tournait depuis t = 62 s à 59 FPS. Charge externe très probable (§4) |
| Reste ouvert | environ 2/3 de la pente de 2e moitié (estimation, §5) : non attribués |

## 1. Correctifs (chacun : test qui échoue sans, passe avec)

Test léger : `outils/test_memoire_m2.gd`, sans monde, environ 10 s. Test monde : `outils/test_croissance_m.gd`, nouveaux scénarios
`etal`, `jours` et l'option `--sans-mort`.

| Commit | Correctif | Test | Sans (a0843e99) | Avec |
|---|---|---|---|---|
| 50a21811 | `scripts/fx/pixel_fx_feux.gd` : purge des anciennes flammes libérées à l'arrivée de nouvelles. Les torches de chaque intérieur ou crypte visité restaient inscrites jusqu'au changement d'état du masque, donc presque à vie | `test_memoire_m2` feux, 200 lieux factices | `_anciens` 0 → **201**, ECHEC | 0 → **1**, OK |
| 7ccef80d | `scripts/vie/vie.gd` : `_annonce_t` (id d'instance → heure de l'annonce « danger ») purgé des hostiles libérés (`Bornes.purger_ids`, seuil amorti). Une entrée expirée et une entrée absente donnent le même comportement | `test_memoire_m2` annonces, 768 hostiles | **768** entrées, ECHEC | **3**, OK |
| f21e2fb6 | `scripts/rpg/armure_visible.gd` : `_mats` tient ses matières par **WeakRef**. Elles restent partagées entre les copies VIVANTES d'une pièce ; une pièce revue après la libération de toutes ses copies reçoit des matières neuves, identiques (même `materiau()`, réglages Palette appliqués à la création). Entrées mortes purgées (seuil amorti `Bornes.seuil_suivant`) | `test_croissance_m --scenario=etal --n=20` | `_mats` retient **43,46 Mo** (36 entrées), ressources +9, ECHEC | **0,05 Mo**, OK |
| — (même commit) | | `test_croissance_m --scenario=jours --n=24` (24 jours de jeu, 1 jour ≈ 20 s) | **+39,48 Mo** ; marches +12,8 / +10,1 / +11,0 Mo sur les 9 premiers jours, puis +2,9 tous les 6 jours | **+12,76 Mo**, non monotone : 1 228 → 1 248 → 1 237,6 → 1 248 → 1 240,9 Mo |

Commandes, depuis le worktree (même chose dans `_m2_base` pour « sans ») :
```
GODOT_MAX=3 GODOT_TIMEOUT=300 bash /tmp/godot_slot.sh "$GODOT" --headless --path <wt> --script res://outils/test_memoire_m2.gd
GODOT_MAX=3 GODOT_TIMEOUT=1200 bash /tmp/godot_slot.sh "$GODOT" --headless --max-fps 60 --path <wt> --script res://outils/test_croissance_m.gd -- --nouvelle --test-butin --scenario=etal --n=20
…  --scenario=jours --n=24        …  --scenario=ennemis --n=50 [--sans-mort]        …  --scenario=sacs --n=40
```

Attribution, scénario `etal`, base : chaque cache statique est vidé l'un après l'autre en fin de test, et on note la baisse de
MEMORY_STATIC. `ArmureVisible._mats` −43,45 Mo ; `_filtres` (101 entrées) −0,18 ; `PersosQuat._scenes` −0,13 ;
`ClaymoreMateriaux._mats`, `CatalogueArmes._cache`, `ObjetsQuat.*` −0,01 à −0,06 Mo chacun. Après correctif : `_mats` −0,06 Mo.

Pourquoi la sonde --conteneurs ne le voyait pas : `_mats` ne pèse qu'environ 200 « éléments » (36 clés). La mémoire est dans les
textures référencées par les matières, que la sonde ne compte pas (elle compte les éléments des conteneurs, pas les ressources tenues).

Non-régression (worktree corrigé) : voir §6.

## 2. Nœuds, orphelins, corps_butin (session s8h_a0843e99_g7)

- **Nœuds +154/h** (2e moitié). Régression sur les relevés « dehors » de la 2e moitié (182 relevés) : nœuds ~ ennemis vivants
  (~40 nœuds chacun) + cadavres + os physiques + particules + lumières → R² 0,922. Ajouter le temps donne **+36/h** (R² 0,927) ;
  ajouter aussi `corps_butin` donne **−41/h** (R² 0,934). Même calcul sur f12de1b3 : −18/h et −154/h. Moyenne des 20 relevés de mi-session
  contre les 20 derniers : nœuds 21 809 → 22 121 (+312), corps_butin 57,8 → 71,9, ennemis vivants 45,0 → 43,4, os physiques 244 → 222.
  La pente du verdict dépend donc de la population présente aux derniers relevés (f12de1b3 : −104/h par hasard). **Aucune croissance de
  nœuds liée au temps.**
- **Sacs** (mesure H, `--scenario=sacs --n=40`) : **6,3 nœuds**, 7,1 objets et 59 Ko de MEMORY_STATIC par sac. +14 sacs sur la 2e moitié
  ≈ +90 nœuds et ~0,8 Mo. Les sacs viennent de `ramasser_jeter` (107 fois en 8 h ; le bot ne reprend son sac qu'une fois sur trois), et
  ils persistent par conception (sauvegardés).
- **Orphelins** : ils ne montent pas en continu. Ils oscillent selon le lieu dont le contenu est gardé hors de l'arbre, par exemple
  t = 14 325 → 17 460 s : 996, 927, 1 117, 1 023, 1 199, 1 153. La valeur finale 1 023 est un de ces états. Les racines orphelines de D0 (§3)
  montent et descendent (MeshInstance3D +215 puis +173…).
- Proposition (non faite, décision de Max) : juger « nœuds − 6,3 × corps_butin » dans le verdict, ou faire reprendre ses sacs au bot.
  Sans cela, le critère nœuds signale un comportement voulu du jeu.

## 3. Mesures ciblées (headless, graine 7 sauf mention, sorties `captures/lotm2/`)

| Id | Contenu | Résultat | Lecture |
|---|---|---|---|
| D0 | base, 1 h, toutes actions, `--conteneurs --inventaire`, en parallèle de L0 | MEMORY_STATIC 1 244 → 1 369 ; sur [1 800, 3 700] s : **+23,3 Mo/h, contre +23,4 sur la même fenêtre de la 8 h** ; FPS 46,4 | reproduit la 1re heure de la 8 h ; écarts de 2e moitié (`LT CONT_2E`) : seuls `_anciens` (+363) et des caches bornés bougent |
| L0 | base, 40 min, `--seules=crypte,grotte,interieur` | +6,37 Mo / 10 min ; ennemis vivants 24 → 49 | la population des lieux monte jusqu'à son régime (~45 à 50, comme dans la 8 h) ; `salles._cache_*` est indexé par salle et vidé à la reconstruction (borné) |
| K-sm | base, `ennemis --n=50 --sans-mort` (300 ennemis libérés vivants) | +0,65 Mo (2,2 Ko/ennemi), plat après 30 | création et libération : propres |
| K-m | base, `ennemis --n=50` (300 tués, dépouilles retirées) | +1,64 Mo (5,6 Ko/ennemi), objets +112 | mort comprise : ≤ ~9 Mo pour les 1 589 ennemis de la 8 h (estimation) |
| J | `jours --n=24` base / corrigé | +39,48 / +12,76 Mo | §1 |
| E | `etal --n=20` base / corrigé | `_mats` 43,46 / 0,05 Mo | §1 |
| F | **mesure finale** : corrigé, 1 h, `--config-joueur --conteneurs` | voir §6 | |

Sonde étendue (e361401c, outils seulement) : métadonnées des nœuds (« M »), conteneurs des RefCounted tenus par un membre de nœud
(« R »), écarts de la 2e moitié en fin de session (`LT CONT_2E`, `LT INV_2E`). Coût : 2,5 à 4,8 s par relevé avec `--inventaire` en plus.

Autres pistes du brief, vérifiées :
- `SurfaceCorps._cache` +43 672 : la sonde mesure un poids (entrées + tailles des Packed*Array), pas des octets. La borne marche :
  612 formes uniques → 512 entrées (`test_memoire_m2` surface). Poids au plafond ≈ 512 × (3 + 3 × 72) ≈ 112 k ; 52,5 k au bout de 8 h,
  donc le cache se remplit encore sous son plafond. Au plafond, environ 1,5 Mo (estimation).
- `PropsQuaternius._mods` +16 356 : plateau à 408 911 dès t = 2 564 s (une entrée par modèle).
- `MageJupe.*` : multiples exacts de 2 884 (arr), entre 2 et 6 instances ; constant par instance.
- `Butin._pieces` 1 500 à 2 500 (suit les dépouilles, plafond 30) ; `MainSort.journal` ≤ 400.
- `quetes.vus`, `monde.morts_purges`, `tertre.morts_charges`, `ButinTables.corps` : +1 par ennemi tué, sauvegardés par conception
  (décision ouverte depuis le lot M). Quelques dizaines d'octets chacun.

## 4. FPS 49,5 et 12 images > 250 ms : ce n'est pas la sonde

- Les FPS moyens par demi-heure restent à 58,7–59,3 de 0 à 1,5 h, sonde active depuis t = 62 s. Puis **marche à t ≈ 6 800 s**
  (13 h 41 + 1 h 53 ≈ 15 h 34) : 59,99 → 51,0 → 49,4 → 46,4 en trois relevés, y compris pendant « marcher » dehors. Ils restent ensuite à
  44–49 jusqu'à la fin. process_ms passe de ~25 à ~40 ms. La durée de la sonde (`CONT_SONDE` 0,9 à 1,5 s) ne change pas à ce moment-là.
- 10 des 12 images longues sont postérieures à t = 6 800 s ; les 2 autres sont à t = 73 et 82 s (chargement des premiers lieux).
- D0 (même code, même graine, 1 autre Godot de ce lot en parallèle) : **46,4 FPS** sur toute l'heure, et 11 images longues. C'est le niveau
  de la 8 h après la marche. La session 521dc198 a montré le même genre de marche (24 FPS à 7,5 h).
- Conclusion : un autre processus lourd a très probablement démarré vers 15 h 34 (autre agent, autre Godot). Rien ne journalise la charge
  de la machine pendant la session : c'est probable, pas prouvé. Le lanceur ne compte les autres Godot qu'au départ ; une suggestion
  serait d'ajouter ce compte à chaque relevé de ram.csv.
- À noter pour comparer : la 8 h a0843e99 a tourné **sans l'addon EOS** (30 messages « epic-online » dans moteur.log, autoloads non
  chargés), f12de1b3 avec. Les mesures de ce lot sont aussi sans EOS, donc comparables à la 8 h g7.

## 5. Ce qui reste ouvert

- Part de `_mats` dans la pente de la 8 h (estimation, pas une mesure de 8 h) : en jours accélérés, la base prend +11 Mo entre les
  jours 6 et 12, l'équivalent de 4 h à 8 h de session réelle. La 2e moitié de la 8 h prend ~29 Mo (plancher 1 391 → 1 420). Environ
  **1/3** de la pente de 2e moitié serait donc expliqué. Il faut une nouvelle session de 8 h pour le chiffrer.
- Le reste (~2/3, estimation) n'est pas attribué. Exclus par mesure dans ce lot : le cycle des ennemis (K-sm, K-m), les sacs (H), les
  conteneurs GDScript, y compris les métadonnées et les RefCounted tenus par un nœud (D0, L0). Pistes suivantes : d'autres caches qui
  tiennent des ressources lourdes avec un poids de conteneur faible (le même schéma que `_mats`, invisible pour la sonde). On peut
  généraliser l'attribution « vider puis mesurer » du scénario `etal` à toutes les `static var` Dictionary en fin de session.
- Le scénario `jours` corrigé garde +12,8 Mo, dont l'exposition en cours et des coûts de premier usage. La part non monotone est
  normale ; une petite part monotone (+2,8 Mo entre les jours 15 et 21) n'est pas expliquée.
- `test_memoire_m2.gd` et les nouveaux scénarios ne sont pas ajoutés à `outils/tous_les_tests.sh`, pour éviter un conflit de fusion.
  Le scénario `jours` échoue encore au seuil de 20 Ko par jour : c'est un constat, pas un test de non-régression.
- Worktree temporaire `Jeux/_m2_base` (a0843e99 + outils recopiés, ~400 Mo) laissé en place pour les mesures « sans » :
  `git worktree remove --force /mnt/c/Users/lopezk19/Jeux/_m2_base` (consigne : je ne supprime rien).

## 6. Mesure finale et non-régression

### 6.1 Session de 1 h sur la tête (graine 7, `--config-joueur --conteneurs`) : `captures/lotm2/F_final_1h`

`bash outils/session_longue_solo.sh --duree=3600 --graine=7 --config-joueur --conteneurs --dossier=captures/lotm2/F_final_1h`
(verdict LT ÉCHEC, 4 critères : orphelins, nœuds, mémoire, objets ; mêmes critères qu'une 1re heure de la 8 h, qui contient la chauffe).

Mêmes fenêtres que la 8 h. Les 1 600 premières secondes sont dominées par la chauffe ; la fenêtre [1 800, 3 700] s est la plus comparable.

| Fenêtre [1 800, 3 700] s | 8 h g7 (a0843e99) | D0 base 1 h (a0843e99) | **F final (corr/memoire2)** |
|---|---|---|---|
| MEMORY_STATIC brut | +23,4 Mo/h (R² 0,59) | +23,3 Mo/h (R² 0,47) | **+23,7 Mo/h** (R² 0,56) |
| MEMORY_STATIC ~ t + objets | +10,7 Mo/h | +16,0 Mo/h | +5,3 Mo/h (R² 0,91 ; bruit, voir ci-dessous) |
| octets privés (sans le relevé de sortie) | +45,2 Mo/h | +49,1 Mo/h | +62,5 Mo/h |
| nœuds | +1 223/h | +453/h | +1 478/h (population) |
| FPS moyen | 59,3 | 47,0 | 43,7 |
| `LT CONT_2E` : `PixelFxFeux._anciens` | — | +363 | **absent** (purgé) |

Lecture honnête : **une session de 1 h ne peut pas montrer l'effet du correctif principal.** L'étal ne se réassortit que tous les
2 jours de jeu, soit 80 min réelles (au plus 1 réassort dans l'heure), et la pente d'une 1re heure est surtout de la chauffe. Les trois
sessions donnent la même pente brute (23,3 à 23,7 Mo/h). Les différences de pente « t + objets » (5 à 16 Mo/h) sont dans le bruit de ces
fenêtres de 30 relevés. La preuve du correctif est donc ciblée (`etal`, `jours`, §1). Le chiffre utile viendra de la prochaine session
de 8 h : part de 2e moitié attendue en moins ≈ 1/3 (estimation §5).

FPS de F : 45,6 en moyenne. Charge connue pendant la session : un autre Godot (script de validation) et, pendant les ~25 premières
minutes, les tests de non-régression de ce lot (1 Godot de plus). On retrouve le niveau de D0 et de la 8 h après sa marche (§4) ; ce
n'est pas une vérification sur machine calme. 5 images > 250 ms hors transitions, toutes en combat ou au chargement.

Défaut d'outil corrigé au passage (`outils/session_longue_solo.sh`, résumé RAM) : le dernier relevé PowerShell tombait pendant
quit() (1 727 → 559 Mo), d'où « fin 546 Mo, pente −344 Mo/h ». Les relevés de queue sous 70 % du maximum sont maintenant ignorés.
Résumé de F rejoué : octets privés début 593, max 1 687, fin 1 687 Mo, pente 2e moitié +62,5 Mo/h (61 relevés).

### 6.2 Non-régression (worktree corrigé, `--headless`)

| Test | Résultat | Remarque |
|---|---|---|
| `test_armure_visible --nouvelle` | rc 0 | armure portée (WeakRef de `_mats`) |
| `test_armures_hd --nouvelle` | rc 0 | `ArmureVisible.materiau` |
| `test_objets_monde --nouvelle` | rc 0 | étals de Brodd et Grima |
| `test_pixel_fx_feux --pixelfx` (`--fixed-fps 60`, comme `tous_les_tests.sh`) | ECHECS 0, rc 0 (base : idem) | lancé sans `--fixed-fps` sous charge : 1 échec « torche tenue » |
| `test_vie --nouvelle --paisible` (`--fixed-fps 60`) | rc 1 : 1 échec, différent à chaque passage (« fuyards à l'abri 7/8 », « civils de retour 17/18 ») | **la base a0843e99 échoue pareil** (« civils de retour 17/18 ») : instabilité existante sous charge, pas une régression de ce lot |
| `test_memoire_m2` | VERDICT OK (base : ECHEC 2) | §1 |
| `test_croissance_m --scenario=etal` | OK (base : ECHEC) | §1 |

## 7. Commits (branche `corr/memoire2`)

- e361401c — outils : sonde `--conteneurs` étendue (M, R, écarts de 2e moitié)
- 50a21811 — `PixelFxFeux._anciens` + `outils/test_memoire_m2.gd`
- 7ccef80d — `Vie._annonce_t` ; `test_croissance_m` : `--sans-mort`, scénario `jours`
- f21e2fb6 — `ArmureVisible._mats` (WeakRef) ; scénario `etal`
- (dernier) — résumé RAM du lanceur sans le relevé de sortie + ce rapport

Fichiers touchés, risques de fusion : `scripts/rpg/armure_visible.gd` (fonction `_habiller_maillage`, ~30 lignes ; fichier très modifié
par les lots d'armures), `scripts/vie/vie.gd` (`_annoncer`, 4 lignes ; lot V a touché ce dossier), `scripts/fx/pixel_fx_feux.gd`
(10 lignes), `outils/lot_t_commun.gd`, `outils/session_longue_solo.gd`, `outils/session_longue_solo.sh`, `outils/test_croissance_m.gd`
(lot M), `outils/test_memoire_m2.gd` (nouveau).
