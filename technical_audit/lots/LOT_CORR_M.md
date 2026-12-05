# Lot CORR M — croissance de la mémoire statique (NEW-M1)

Branche `corr/memoire` (worktree `nordique_corrM`, base 3aef5e82). Brief : `Jeux/brief_corrections_1205.md`.
Aucun changement de jeu : seuls des outils (`outils/`) et ce rapport sont touchés. Godot arrêtés à 13h45 (session 8 h de validation
à 14h00 sur machine calme).

## 0. Résumé

| Objectif | État |
|---|---|
| 3. Critère RAM de l'outil de session insensible aux mises en veille Windows | **FAIT** (37d4a4d6) : octets privés engagés (PrivateMemorySize64) jugés, working set gardé pour info, MEMORY_STATIC toujours jugé |
| 1. Cause de NEW-M1 | **NON TROUVÉE.** Six pistes exclues par mesure (§3, §4) ; une marche de ~8,4 Mo expliquée (EffetsSol, ponctuelle) |
| 2. Correctif prouvé | **un registre sans borne corrigé** (f3d3e062) : `Replicateur._ent` gardait en solo une entrée par ennemi libéré (test : 83 → 203 sans, 48 → 49 avec, 120 ennemis). Effet mémoire de quelques Ko par ennemi au plus : PAS la cause principale de NEW-M1 |
| Outils | sonde `--conteneurs` + `--sans-test-butin` (8a40c798), `outils/test_croissance_m.gd` (sacs, sauvegardes, ennemis), `outils/lecture_memoire_session.py` |

## 1. Critère mémoire de la session longue (objectif 3)

`outils/session_longue_solo.sh` :
- `ram.csv` = `t_s,working_set_ko,prive_ko`, toutes les 60 s, par PowerShell `Get-Process -Id <pid>` (`WorkingSet64`,
  `PrivateMemorySize64` = « Private Bytes », mémoire engagée du processus ; ~2 s par appel). Les pages retirées par Windows (mise en
  veille, pression mémoire) font baisser le working set, PAS les octets privés.
- Résumé : « RAM processus (octets privés engagés) : début, max, fin, pente 2e moitié » + « working set (info, non jugé) ».
- Verdict : pente 2e moitié des octets privés ≥ 5 Mo/h (critère C §5.5, ≥ 10 relevés) = ÉCHEC (rc 5). MEMORY_STATIC reste jugé par
  le .gd (« LT ECHEC mémoire statique », > 1 Mo / 10 min).
- Essai `bash outils/session_longue_solo.sh --duree=300 --graine=1` (captures/lotm/essai300) : 8 relevés à deux colonnes ; résumé
  « octets privés : début 605 Mo, max 1 618 Mo, fin 1 618 Mo ; working set : début 632 Mo, fin 1 606 Mo » ; verdict ÉCHEC attendu sur
  5 min (pentes non évaluées, chargement dans la fenêtre). Les sessions A à E (§3.2) l'ont aussi utilisé (41 relevés pour 40 min).

**À lire avant de conclure sur la 8 h** : en headless, les octets privés montent plus vite que MEMORY_STATIC sur toutes les sessions
courtes (D : MEMORY_STATIC plat, octets privés +47 Mo/h sur la 2e moitié de 25 min ; E : +71 Mo/h contre +34 Mo/h de résidu
MEMORY_STATIC). Ils comptent ce que MEMORY_STATIC ne voit pas (tas natif, fragmentation, bibliothèques comme EOS). Il n'existe pas
encore de pente de référence sur 4 h : un ÉCHEC « octets privés » de la 8 h est à croiser avec MEMORY_STATIC avant de parler de fuite
du jeu.

## 2. Outils ajoutés

- `--conteneurs` (session_longue_solo.gd, `LT.conteneurs()` dans lot_t_commun.gd) : poids (éléments en profondeur) de tous les
  conteneurs GDScript que OBJECT_COUNT ne voit pas — `static var` des scripts de `res://scripts` (« S script.var ») et membres
  Array/Dictionary/Packed/String des nœuds de l'arbre et des sous-arbres orphelins (« I script.var », « I O:script.var »). Écarts
  « LT CONT » contre la référence à chaque relevé, durée « LT CONT_SONDE » (~1,3 s, 645 clés). L'image qui porte une sonde
  (`--inventaire` ou `--conteneurs`) n'est plus comptée en FPS ni en image longue.
- `--sans-test-butin` (lanceur) : partie normale, sans le sac de `--test-butin`.
- `outils/test_croissance_m.gd` : monde complet (LT.construire_monde), action répétée N fois, MEMORY_STATIC en médiane de 5
  lectures ; `--scenario=sacs|sauvegarde|ennemis`.
- `outils/lecture_memoire_session.py <dossier> [--tranche=1800]` : plancher de MEMORY_STATIC par tranche, régressions
  (temps / objets / corps_butin), octets privés, conteneurs « LT CONT » — lisible PENDANT une session.

## 3. Mesures

### 3.1 Relecture des deux sessions 8 h (s8h_521dc198, s8h_f12de1b3)

- 2e moitié de f12de1b3 : mémoire ~ temps R² 0,83 (+12,3 Mo/h) ; ~ objets R² 0,00 ; temps + objets + corps_butin R² 0,85
  (corps_butin −0,37 Mo par sac, non significatif). La croissance n'accompagne ni les objets, ni les nœuds, ni les ressources, ni les
  orphelins (plateau 1 128 de 3 h à 8 h).
- Plancher par demi-heure : montée régulière d'environ +5 Mo / 30 min de 0,5 h à 7,5 h, objets au plancher ~54 k constants
  (f12de1b3 1 379,5 → 1 469,0 Mo ; 521dc198 1 390,5 → 1 492,7 Mo). Pas une seule marche.
- `corps_butin` (34 → 70 ; 36 → 78) = les sacs « lache: » de ramasser_jeter (jamais retirés, par conception, sauvegardés) ; les
  dépouilles d'ennemis sont plafonnées (Butin.MAX_DEPOUILLES = 30 + entretien).
- Résidu (mémoire − 5,3 Ko × Δobjets) par action ou par lieu : effets de 0,2 à 1 Mo par relevé, signes différents d'une session à
  l'autre, écart-type 2,3 Mo par relevé : non identifiable à partir de ces journaux (exemple : equiper_animation +1,14 Mo/occurrence
  dans f12de1b3, +0,41 dans 521dc198, démenti par l'isolement C).

### 3.2 Sessions et tests ciblés (headless, graine 4, `--config-joueur` ; sorties dans captures/lotm/, non commitées)

| Id | Contenu | Durée | MEMORY_STATIC | Octets privés | Lecture |
|---|---|---|---|---|---|
| A | toutes actions, --test-butin, --conteneurs | 40 min, 128 ennemis | 1 249,5 → 1 388,4 ; 1 364–1 374 de 17 à 40 min | 595 → 1 695 Mo | chauffe ; aucun conteneur GDScript sans borne (§3.3) |
| B | toutes actions, --sans-test-butin | 12 min (arrêtée) | 1 300 → 1 373,5 | — | même ordre que A au même instant (1 355) ; arrêtée pour libérer le créneau |
| C | equiper_animation seul, période 30 s | 5,5 min, 163 actions (~650 équipements) | 1 253,7 → 1 248,8 (plat ±1,5) | 1 513 Mo plat de 2 à 6 min | **exclu** : < 2 Ko par équipement |
| D | marcher seul (météo qui change toutes les 5 min) | 25 min | 1 273,9 (5 min) → 1 278,1 (12 min) → 1 278,0 (25 min), mêmes nœuds (18 080) | 1 538 → 1 563 Mo | **temps seul exclu** : plateau sur les 13 dernières minutes |
| E | combat + crypte + grotte | 40 min, 271 ennemis, 32 visites de donjon | plancher 1 353,9 (5 min) → 1 360,1 (25 min) → 1 377,8 (40 min) | 567 → 1 672 Mo (+71 Mo/h 2e moitié) | plateau 5-25 min, puis +18 Mo en 15 min dont ~8,5 Mo d'objets (+1 500) : 2e moitié résidu ~+34 Mo/h |
| H | test_croissance_m `sacs --n=60` | — | +2,60 Mo pour 60 sacs (44 Ko/sac ; 16 Ko/sac de 20 à 60) ; objets +6,8/sac | — | **sacs au sol exclus** : +40 sacs en 8 h ≈ 1-2 Mo |
| I | test_croissance_m `sauvegarde --n=150` | — | 1 245,67 → 1 245,67 (+0,01 Mo pour 150 paires ; fichiers de 11 397 o écrits) | — | **sauvegardes exclues** (manuelle + autosauvegarde en fil = chemin des donjons) |
| K | test_croissance_m `ennemis --n=30`, chauffe 3 cycles | 180 ennemis | +8,4 Mo sur les 30 premiers (marche), puis +1,12 Mo sur 150 (7,6 Ko/ennemi) ; ressources +14 | — | voir §3.4 |
| K2 | idem, chauffe 6 cycles | 180 ennemis | plat sur 60 (±0,05), **marche +8,35 Mo (+85 nœuds) entre 60 et 90**, puis +4,0 Mo sur 90 (45 Ko/ennemi) ; ressources +30 | — | voir §3.4 |
| K3 | idem, 50 cycles, inventaire + conteneurs en fin | 300 ennemis | marche +8,8 Mo sur les 30 premiers, puis +0,92 Mo sur 270 (3,4 Ko/ennemi) ; ressources +15 | — | marche = création paresseuse d'EffetsSol (§3.4) ; `Replicateur._ent` +300 entrées |
| K4 | idem AVEC le correctif Replicateur, n=20 | 120 ennemis | +5,85 Mo dont +3,7 Mo pendant les 3 s d'attente finale ; ressources +24 | — | `Replicateur._ent` 48 → 49 : **OK** |
| K5 | idem SANS le correctif (worktree temporaire `Jeux/_lotm_sans` à 85e034d0), n=20 | 120 ennemis | +9,58 Mo (marche EffetsSol comprise) | — | `Replicateur._ent` 83 → 203 : **ECHEC** |

Commandes (depuis le worktree) :
```
bash outils/session_longue_solo.sh --duree=2400 --graine=4 --config-joueur --conteneurs --dossier=captures/lotm/A_tout_tb
bash outils/session_longue_solo.sh --duree=1200 --graine=4 --config-joueur --periode=30 --seules=equiper_animation --dossier=captures/lotm/C_equiper
bash outils/session_longue_solo.sh --duree=1500 --graine=4 --config-joueur --conteneurs --seules=marcher --dossier=captures/lotm/D_marcher
bash outils/session_longue_solo.sh --duree=2400 --graine=4 --config-joueur --conteneurs --seules=combat,crypte,grotte --dossier=captures/lotm/E_combat_lieux
GODOT_MAX=3 GODOT_TIMEOUT=900 bash /tmp/godot_slot.sh "$GODOT" --headless --max-fps 60 --path <worktree> --script res://outils/test_croissance_m.gd -- --nouvelle --test-butin --scenario=sacs --n=60
…  --scenario=sauvegarde --n=150        …  --scenario=ennemis --n=30 [--chauffe=6]
```

### 3.3 Conteneurs GDScript (sonde --conteneurs : A, D, E)

Après la chauffe, seuls des caches bornés bougent : `SurfaceCorps._cache` (plafond CACHE_MAX 512 signatures, lot J ; ~1-2 Mo au
plafond, estimation), `PropsQuaternius._mods` (une entrée par modèle), `MainSort.journal` (400 au plus), `Butin._pieces` /
`MageJupe.*` / `Ragdoll._infos` (membres d'instances qui vont et viennent avec les ennemis), `CasseObjets._donnees` (+79 puis
stable). Aucune `static var` ni aucun membre de nœud ne croît linéairement sur 40 min. Limite : la sonde ne voit ni les conteneurs des
RefCounted hors nœuds, ni la mémoire interne du moteur (Jolt, serveurs, pools de Variant / RID).

### 3.4 Cycle des ennemis (K, K2, K3)

8 h de bot = ~1 780 ennemis créés ; 50 Ko retenus par ennemi suffiraient à faire les ~90 Mo de NEW-M1.
- Une **marche unique d'environ +8,4 Mo avec ~+85 nœuds persistants** apparaît dans les deux essais, à un moment différent (K : 30
  premiers ennemis ; K2 : entre 60 et 90) : profil d'un gabarit mis en cache à la première apparition d'une variante (apparence
  tirée au hasard), donc ponctuel et borné par le nombre de variantes.
- Hors marche, le reste n'est PAS nul et pas stable d'un essai à l'autre : 7,6 Ko/ennemi (K) contre 45 Ko/ennemi (K2, dont +2,3 Mo
  pendant les 3 s d'attente finale sans ennemi, objets inchangés), ressources +14 / +30.
- K3 (300 ennemis, inventaire et conteneurs avant/après) : la marche est la **création paresseuse d'EffetsSol** (1 nœud
  `effets_sol.gd` 0 → 1, `_donnees` 320 × 320 × 4 flottants = 1,6 Mo, `_rdonnees` 0,8 Mo, + images et couche de neige) au premier
  effet au sol : une fois par partie, bornée (pas une fuite). Hors marche : +0,92 Mo pour 270 ennemis (3,4 Ko/ennemi).
- Registres qui grossissent d'UNE entrée par ennemi tué (K3, conteneurs) : `Replicateur._ent` (+300 : **corrigé**, ci-dessous),
  `monde.morts_purges` (+300) et `quetes.vus` (+300) — ces deux-là sont de l'état de partie sauvegardé par conception (mort d'un
  ennemi, quêtes « tuer ») : quelques dizaines d'octets par entrée, non touchés (décision de conception : faut-il les garder pour
  les ennemis de vague sans identité durable ?).
- Correctif `scripts/reseau/combat_coop.gd` : CombatCoop purgeait son `_reg` des ennemis libérés (toutes les 0,4 s) sans prévenir le
  Replicateur, qui ne purge lui-même que dans sa boucle d'envoi d'hôte EN LIGNE ; en solo chaque ennemi laissait une entrée à vie
  (nœud libéré + deux Callable liés). CombatCoop appelle maintenant `Replicateur.retirer(id)` dans la même purge (même fonction que
  la purge d'hôte : rien ne change en ligne). Preuve K5 (sans) / K4 (avec) ci-dessus.

Lecture : hors marche EffetsSol, le cycle des ennemis retient entre 3,4 Ko (K3) et ~45 Ko (K2, K4 : sauts de 2 à 4 Mo pendant
l'attente finale, objets inchangés) par ennemi, soit 6 à 80 Mo pour 1 780 ennemis : l'ordre de grandeur de NEW-M1 n'est atteint que
dans les essais à sauts. Les sauts ne sont pas expliqués (aucun objet, nœud ni conteneur GDScript ne les accompagne).

## 4. Ce qui est exclu, hypothèse restante

Exclu par mesure : équipement (C), temps seul / météo / marche (D), sacs au sol et `corps_butin` (H), sauvegardes manuelles et
autosauvegardes (I), conteneurs GDScript des scripts et des nœuds (A, D, E, K3), `--test-butin` comme cause unique (B au même ordre
que A), marche EffetsSol (ponctuelle). Déjà exclus par E4 : pnj/télékinésie, sauvegarde/mort/menus, lieux seuls (25 min chacun).

Meilleure hypothèse (non prouvée) : sauts de mémoire interne au moteur, sans objet ni conteneur GDScript associé (K2, K4 : +2 à +4 Mo
en 3 s sans ennemi ; 8 h : montée régulière du plancher), liés au cycle des ennemis ou à un traitement périodique du monde : pages
des pools (Variant, RID_Owner de Jolt et des serveurs), corps physiques des ragdolls (PhysicalBone3D, erreur Jolt « Failed to correctly
scale body » répétée en 8 h) ou ressources créées par ennemi (+14 à +30 pour 120 à 300 ennemis). Prochaine étape :
`test_croissance_m.gd --scenario=ennemis --n=150` avec relevé à CHAQUE cycle (voir sur quoi tombent les sauts), variantes figées,
puis bisection (sans ragdoll, sans arme, sans IA) ; sinon profil natif des allocations.

## 5. Pour la session 8 h de validation

- Elle utilise le nouveau critère (octets privés) sans option à ajouter.
- Recommandé : `--conteneurs` (sonde ~1,3 s par minute, exclue des critères d'images) — toute `static var` ou membre de nœud qui
  grossit sans borne sortira dans les lignes « LT CONT ».
- Lecture en direct : `python3 -I outils/lecture_memoire_session.py <dossier> --tranche=1800` (plancher par demi-heure, régressions,
  octets privés, conteneurs) ; comparer la pente MEMORY_STATIC à 12 Mo/h (f12de1b3) et à 9 Mo/h (521dc198).

## 6. Reste ouvert

- NEW-M1 : cause principale non trouvée (§4). Corrigé en passant : registre du Replicateur en solo (f3d3e062).
- `monde.morts_purges` et `quetes.vus` : +1 entrée par ennemi tué, sauvegardées par conception — décision à prendre pour les ennemis
  de vague.
- Worktree temporaire `Jeux/_lotm_sans` (85e034d0 + test, .godot et addon EOS copiés, ~400 Mo) laissé en place pour la preuve K5 :
  à retirer par `git worktree remove --force /mnt/c/Users/lopezk19/Jeux/_lotm_sans` (consigne : je ne supprime rien).
- Risque de fusion : `scripts/reseau/combat_coop.gd` (5 lignes dans la purge de `_reg`) si un autre lot touche la coop (lot Q ?).
- `test_croissance_m.gd` n'est pas ajouté à `outils/tous_les_tests.sh` (évite un conflit de fusion ; ~4-8 min par scénario,
  chargement du monde compris). Son scénario `ennemis` échoue aujourd'hui (seuil 20 Ko/ennemi) : c'est le constat, pas un test de
  non-régression.
- Les tests en `--script` quittent sans libérer le monde : « RID allocations … leaked at exit » à la sortie (K), sans rapport avec
  la croissance mesurée pendant le test.
