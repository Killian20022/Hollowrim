# LOT L — Monde de test léger (outillage des tests automatisés)

Branche `audit/lot_L_monde_leger` (worktree `nordique_lotL`, base `audit/avant_carte_1203` = ff380772). Outillage seulement :
aucune fonctionnalité de jeu, aucun changement de gameplay ni de visuel. Sans argument, monde._ready est STRICTEMENT identique (prouvé plus bas).

Commits : ff817906, 9448d9ef (WIP pause), 1f6de3bd (gardes dans monde._ready), 04ddee48 (sol rattaché à la forêt, feu/village absents
gardés), 7cac2db9 (13 tests basculés), + ce document.

## 1. Mesure de départ (`--chrono`)

Un test sur `foret_test.tscn` paie deux blocs avant sa première vérification (machine chargée, cache chaud, 2 passages) :
- moteur + scène (préchargements des scripts, avant `_ready`) : **21 à 33 s** — non traité ici (limite, voir §7) ;
- `monde._ready` : **23,1 à 23,8 s** (35 s à froid). Étapes les plus chères (passage à froid) : villageois PNJ 8,6 s, tertre+crypte 7,4 s,
  gardes 3,6 s, joueur 3,3 s, village bâti ~3 s, abords du village 2,0 s, neige+interface 1,3 s, eau 0,6 s, mobilier 0,5 s, sol v2 0,4 s.

Avec `--monde=leger` : `_ready` total **3,55 s** (175 Node3D au lieu de 8 716), soit **~20 s de gagnées par lancement du monde**.

## 2. Utilisation

```
godot --headless --path . --script res://outils/test_x.gd -- --nouvelle --monde=leger
godot --headless --path . --script res://outils/test_x.gd -- --nouvelle --monde=leger --construire=ennemis,feu
```

- `scripts/monde_leger.gd` (préchargé dans monde.gd par `const MONDE_LEGER`, sans class_name) : `construit(nom)` répond TOUJOURS vrai
  sans `--monde=leger` (ou avec `--monde=complet`). Nom ou profil inconnu → avertissement (`push_warning`), pas d'arrêt.
- **Socle (toujours bâti)** : textures, environnement, lune, terrain et sa collision, joueur, neige, météo, interface, dialogue et quêtes,
  musique, audio.
- **Sous-systèmes** (`--construire=`), chacun un bloc de `_ready`, indépendant des autres (première pierre du futur découpage en zones) :

| Nom | Contenu |
|---|---|
| `arriere_plan` | montagnes et château lointains |
| `foret` | sapins, rochers, sous-bois, sol v2, cercle runique (consomment le RNG global dans cet ordre), carte de sol, DetailsSol (cache signé par les arbres) |
| `village` | abords, rues, mobilier, bâti, eau du village, PNJ, gardes, vie, crime, services |
| `feu` | feu de camp de départ (bivouac, lumière, bancs, objets du camp) |
| `ennemis` | draugrs de surface (dont `monde.sbire`) |
| `faune` | bêtes |
| `tertre` | tertre de Svanhild et crypte |
| `grotte` | entrée et grotte des bandits |
| `abords` | abords du tertre, dallages, compositions des abords (utile surtout avec tertre et village) |

- Systèmes absents = variables à `null` ; les appels sont gardés (`!= null`) : `_villageois`, `_joueur_mort`, `exporter_monde` /
  `importer_monde` (tertre, grotte), `_audio` (son du feu), `_importer_personnage_corps` (position sûre du village), eau du village.
- Le mode léger n'écrit jamais le cache de sol (`carte_sol.res` n'est écrit qu'en mode CACHE_ECRIRE) ni `user://sauvegarde.json`.
- Les options existantes (`--sans-abords`, `--sans-rues`, `--sans-arriere-plan`…) restent valables et se combinent.

## 3. Jeu normal inchangé (preuve)

Outil `outils/empreinte_monde.gd -- --nouvelle --sortie=<fichier>` : après `pret`, il relève l'état du RNG, le hachage des 1 296 arbres,
les 17 ennemis (id@position), les 32 villageois, le hachage de chacune des 2 067 instances MultiMesh et les 8 716 Node3D (classe:nom@position ;
pour les nœuds animés à l'intérieur d'un corps, seule l'appartenance au corps compte, car os et IK bougent d'un passage à l'autre).

| Empreinte | md5 |
|---|---|
| base (avant lot L), 2 passages | `7fdff0c7068f4011e7101be0d1962248` |
| après 1f6de3bd, 2 passages | `7fdff0c7068f4011e7101be0d1962248` |
| après 04ddee48 (état final de monde.gd), 2 passages | `7fdff0c7068f4011e7101be0d1962248` |

Identique octet pour octet : même ordre, même RNG (état final 5721678346578795768, graine 1234), mêmes arbres, rochers, draugrs, PNJ.

## 4. Tests basculés (13) — `outils/tous_les_tests.sh`

Pour chacun : lancé en complet puis en léger l'un après l'autre (mêmes libellés OK/ECHEC une fois les nombres retirés, même nombre de
vérifications, même verdict selon le critère de la suite), puis une copie temporaire `outils/_faute_<t>.gd` avec UNE attente durcie
lancée en léger : l'échec est détecté dans les 13 cas.

| Test | Complet | Léger | Lignes OK / ECHEC | Échec provoqué |
|---|---|---|---|---|
| test_archer | 61 s | 37 s | 12 / 0 | détecté |
| test_periode_test_equipement (`--test-butin`) | 56 s | 30 s | 20 / 1* | détecté |
| test_butin_corps | 55 s | 29 s | 11 / 1* | détecté |
| test_filet | 56 s | 27 s | 6 / 0 | détecté |
| test_mode_butin (`--test-butin`, bâtit le monde 2 fois) | 67 s | 20 s | 9 / 0 | détecté |
| test_patrouille | 75 s | 29 s | 8 / 0 | détecté |
| test_boss_phases | 74 s | 28 s | 18 / 0 | détecté |
| test_lacher | 49 s | 31 s | 24 / 1* | détecté |
| test_mecanismes | 73 s | 28 s | 43 / 0 | détecté |
| test_armes_ennemis | 38 s | 21 s | 155 / 1* | détecté |
| test_mort_ragdoll | 54 s | 28 s | 12 / 0 | détecté |
| test_cadavres_couches | 55 s | 29 s | 32 / 0 | détecté |
| test_tk_camp_depart (`--construire=feu`, TESTS_ETENDUS) | 33 s | 23 s | 61 / 1* | détecté (sans `feu` : « camp : tonneau présent » en ECHEC) |
| **Total** | **746 s** | **360 s** | | **−386 s (−52 %)** |

\* ligne comptée par mon décompte grossier, identique dans les deux modes ; le verdict de la suite (rc 0, aucun ÉCHEC au sens de
`tous_les_tests.sh`) est OK dans les deux modes.
Contrôle par la suite elle-même : `bash outils/tous_les_tests.sh filet` → OK 19 s ; `… mecanismes` → OK 23 s.
Les erreurs de sortie (fuites RID/ObjectDB) sont égales ou moindres en léger (ex. archer 11 → 3), jamais nouvelles.

## 5. À NE PAS basculer

- **Le monde est l'objet du test** : déterminisme, végétation, chemins, collisions de biome, tout le village (accessibilité, escaliers,
  palissade, PNJ, vie…), crypte, grotte, entrées, gel extérieur, sauvegarde / autosave / migration / robustesse, chargement, onglet carte,
  dragon_monde, shaders sans discard, persos_tous, perfs et banc.
- **Essayés et refusés** : test_combat_guide (exige `crime`, donc le village → SCRIPT ERROR puis blocage jusqu'au délai) ; test_manette
  (cherche Brodd, un villageois → ECHEC) ; test_joueur_base (échoue déjà en complet, échec connu du lot T, identique en léger).
  Un test qui a besoin du village n'y gagne rien : `--construire=village` rebâtit l'essentiel du coût.

## 6. Ajouter un test au monde léger

1. Le lancer en complet puis en `--monde=leger` (+ `--construire=` des sous-systèmes qu'il touche) ; comparer libellés et verdict.
2. Durcir une attente dans une copie temporaire, la lancer en léger : l'échec doit sortir. Supprimer la copie.
3. Ajouter `--monde=leger` à sa ligne dans `tous_les_tests.sh`. Si un système absent provoque une SCRIPT ERROR dans monde.gd,
   ajouter une garde `!= null` d'une ligne (sans déplacer de code) et refaire l'empreinte : son md5 doit rester `7fdff0c7…`.

## 7. Limites

- Le démarrage moteur + scène (préchargements, 21-33 s sur cette machine chargée) reste : le gain porte sur `_ready` seul (~20 s/lancement).
- Le monde léger consomme le RNG autrement (pas de forêt) : sans effet pour ces tests, mais un test qui dépend d'un tirage global
  doit rester en complet.
- D'autres tests de combat ou d'inventaire pourraient basculer après la même preuve ; ceux qui dépendent du village non.
- Gains mesurés sur une machine très chargée (lancements successifs, valeurs relatives) ; l'écart absolu varie d'un passage à l'autre.
