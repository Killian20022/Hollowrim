# A — Architecture & qualité du code (auditeur A, phase 1 constat, 2026-12-03)

Worktree `nordique_audit` @ 6fe6c391 (branche audit/avant_carte_1203). Lecture seule : aucun fichier du jeu modifié, Godot non lancé.
Brouillons associés : `A_registre.csv` (742 lignes), `A_fonctions_mortes_candidates.txt` (62 fonctions).
Scripts d'analyse (hors dépôt, reproductibles) : `/tmp/audit_A/{registre,precis,csv,morts,dup,funcs.awk}.py`.

## 0. Périmètre et méthode

| Catégorie | Nombre | Lignes | Traitement |
|---|---|---|---|
| scripts/*.gd (propriétaire) | 452 | 181 425 | tous : lignes, class_name, extends, doc d'en-tête, références entrantes/sortantes (chemins res://, uid://, class_name, autoload ; commentaires retirés), atteignabilité depuis project.godot ; lecture ciblée des 25 plus gros et des systèmes critiques |
| scenes/*.tscn | 12 | — | tous (le jeu n'a qu'UNE scène de jeu : `foret_test.tscn` = 1 nœud + monde.gd) |
| .gdshader / .gdshaderinc propriétaires | 133 (dont 2 dans outils/) | — | tous : type, inclusions, références |
| data/*.json | 48 (1,2 Mo) | — | tous : validité JSON, forme, lecteurs |
| project.godot | 1 | — | autoloads, moteur |
| outils/ | 773 .gd + 86 .sh | — | recensés par famille (pas une ligne par outil, consigne) |
| Exclus | third_party/ (276 Ko), addons/ EOS, assets/ 808 Mo, sources_blender/ 290 Mo (.gdignore), audio 6,9 Mo, textures 11 Mo | | binaires ou tiers, comptés seulement |

« Analysé » dans le registre = métriques + doc + graphe de références pour 100 % des fichiers ; lecture du corps pour ~60 fichiers (gros, autoloads, monde/joueur/draugr/mains/gestion_magie/elements/projectile/arret_temps/sauvegardes/jeu/vie…). Limite honnête : 181 k lignes n'ont pas toutes été lues ligne à ligne ; les constats ci-dessous sont tous prouvés par un extrait ou un compte.

## 1. Vérification du rapport préalable 00 (ce qui tient / ce qui change)

- CONFIRMÉ : TAILLE 240 / CASES 120 / MORCEAU 30 (monde.gd:11-13), joueur LIMITE 108 (joueur.gd:22, clamp 592-593), forêt ±116/±112 (vegetation.gd:56,95), rochers ±112 (rochers.gd:48), camera.far 90 ×3 (joueur.gd:182, camera_tp.gd:37, prechauffe_rendu.gd:46), `rng.seed = 1234` consommé dans l'ordre (monde.gd:116, cercle_runique.gd:66, rochers.gd:31, vegetation.gd:46,87), ids `"%s_%d" % [type, draugrs.size()]` (monde.gd:1323, 1343), `static var joueur` (elements.gd:33), get_first_node_in_group("joueur_local") = 7, draugr sans gel de distance (draugr.gd:591-600 : seuls MORT et marionnette sortent tôt).
- PRÉCISÉ : injections `.joueur = ` = **84** (pas ~60), `get_first_node_in_group` toutes clés = 23.
- CORRIGÉ (B) : thread_model=1 n'est PAS une régression silencieuse : 61befdde le remet volontairement (« chargement sûr », repli `--sans-fils`, voir fil_verrou.gd:1-14 : course de RID). C'est un arbitrage stabilité/perf non re-mesuré (le gain 25,6→42,1 FPS de fef05e41 est perdu) → à re-mesurer par l'auditeur perf, pas à « corriger » à l'aveugle.
- AJOUTS aux bornes en dur (A) : carte_terrain.gdshader:11 `rect = (-120,-120,1/240,120)` et :17 `brume_dist (112,205)` ; sol_v2.gd:291 (`> 100`), :356-358 (grille jusqu'à 118) ; reseau_monde_vivant.gd:34 PERTINENCE 120 ; grotte_acces.gd:73 (x 89..105) ; relief_village.gd:21 BOITE ; dragon.gd:681 (110 m) ; rues_village.gd:89-95, objet_monde.gd:534-536, carte_monde.gd:66-67, details_sol.gd, eau_village.gd lisent `monde.TAILLE/CASES` par duck-typing (`"TAILLE" in _monde`, village.gd:660) ; lieux dupliqués : CERCLE (-38,-34) écrit 4 fois (monde.gd:15, chemins.gd:18, rochers.gd:11, menu/carte_monde.gd:480).

## 2. Cartographie

### 2.1 Autoloads (project.godot, 18)
| Autoload | Fichier (lignes) | Rôle |
|---|---|---|
| PiloteLancement | pilote_lancement.gd (87) | choix du pilote graphique, marqueur de plantage, relance |
| Fenetre | fenetre.gd (94) | plein écran, échelle entière, `--hors-ecran` |
| Lancement | lancement.gd (43) | migration des anciennes sauvegardes, options audio/sensibilité |
| Reseau | reseau/reseau.gd (312) | API coop (héberger/rejoindre, RPC `evenement`), transport ENet/EOS |
| Replicateur | reseau/replicateur.gd (223) | réplication binaire 15 Hz, pertinence 90 m |
| Rejoindre | reseau/rejoindre.gd (66) | instantané du monde entier pour un invité |
| CompteurIps | compteur_ips.gd (40) | affichage FPS |
| BancFps | banc_fps.gd (386) | banc in-game, se retire sans `--banc-fps` |
| 10 × EOS (EOSGRuntime, HPlatform, HAuth, HAchievements, HFriends, HStats, HLeaderboards, HLobbies, HP2P, HSessions) | addons/ | tiers, chargés même hors ligne |

Le VRAI état global n'est pas dans les autoloads mais dans ~60 classes `class_name` à `static var` (859 `static var` dans 228 fichiers) : Jeu, Sauvegardes, Inventaire.OBJETS, Marchand (stocks), ButinTables, Stockage, ObjetsVivants, ZoneBiome.actif, Elements.joueur, PixelFx._en_cours, caches de matériaux/maillages… monde._ready les « réinitialise » à la main (monde.gd:243-246).

### 2.2 Flux de démarrage
`ecran_titre.tscn` (ecran_titre.gd 1 235 l.) → ecran_chargement.gd (`ResourceLoader.load_threaded_request(Jeu.SCENE_JEU)`) → `scenes/foret_test.tscn` = **un seul Node3D + monde.gd**. Tout le jeu est généré par code dans `monde._ready()` (monde.gd:104-292, 190 lignes, ~40 `await _souffle()`), séquentiellement :
bruits/graines → textures palette (rng global) → environnement/lune → ArrierePlan → `_terrain()` (16 morceaux, collision trimesh) → Vegetation (rng global) → Rochers (rng global) → SousBois → SolV2 → CercleRunique (rng global) → Sol (carte 960²) → DetailsSol → AbordsVillage → RuesVillage → MobilierVillage → village (fil) → EauVillage → feu → joueur → neige → interface (HUD, Aides, Narration, Marchand, ServicesPnj, pause…) → draugrs → bêtes → villageois (+Vie, Crime, Rangs, Sommeil, ReseauMondeVivant) → 6 « pilotes » de persos → tertre+crypte (fil) → GrotteAcces (fil) → pièges → AbordsTumulus → Dallage → AbordsProps → musique → réinitialisation des statiques → `charger()` (sauvegarde) → `_test_butin()` → audio → captures → `_terminer_fonds()` (attente des fils) → préchauffage du rendu (SubViewports) → couche de neige → naissances PNJ différées → `pret = true` → coop (ApportPersonnage, avatars) → accueil.
Retour au titre = **redémarrage du processus** (menu_pause.gd:186 → Jeu.relancer, jeu.gd:345-360 `OS.set_restart_on_exit`/`create_process`) : il n'existe aucun chemin de déchargement du monde en cours de processus.

### 2.3 Systèmes, propriétaires, dépendances
| Système | Fichiers principaux (lignes) | Créé/possédé par | Dépend de |
|---|---|---|---|
| Monde / orchestrateur | monde.gd 2 696 | scène | tout |
| Terrain / relief | monde.gd (_hauteur_*, _terrain), relief_village, chemins, sol 774, sol_v2 442, details_sol, couche_neige, bake_relief, ps1.gdshader | monde | bruits de monde, constantes absolues |
| Végétation / décor | vegetation, arbres 951, rochers, sous_bois, instanciation (seule grille 20 m), arriere_plan, abords_* , dallage, props_quaternius | monde | monde.rng, monde.hauteur, ZoneBiome |
| Village | village 2 226, village_bati 898, village_bati_q 345, rues_village, mobilier_village, batiments_ouverts 1 187, interieurs 1 333, eau_village, peinture_* | monde | ReliefVillage.BOITE, monde.hauteur |
| Donjons | tertre 1 187, crypte_decor 3 006, crypte_donjon 1 485, crypte_v2 1 307, donjon_kit 1 567, crypte_textures 1 564 ; grotte 1 935, grotte_kit 1 888, grotte_modules 1 440, grotte_decor 2 406, grotte_acces, grotte_jeu | monde (même scène, y=-140 / <-182) | fils WorkerThreadPool + fil_verrou |
| PNJ / Vie | villageois 1 536, garde_village 611, gardes_village, pnj_nordique 700, personnage/perso_def, vie/ (vie, emploi_du_temps, sommeil, metiers, conversations), crime 1 304, rangs, dialogue, quetes | monde._villageois | joueur injecté, groupes |
| Ennemis / IA | draugr 1 662 (autonome), combat/ennemi_base 696 (troll, mage, bête, pnj_combat), dragon 1 125, *_ia, ennemi_tripo, faune | monde (_draugrs, _betes, pilotes) | Elements, CombatEnnemi, Rivalites |
| Combat joueur | joueur 668, mains 2 116, combat/ (61 fichiers, 14 483 l.) | joueur | Equipement, EtatCombat, TraceLame, DegatsCombat |
| Magie | magie/ (43 fichiers, 21 694 l.) dont gestion_magie 4 010, impact_corps 1 578, sorts_esprit 1 510, main_sort 1 302, telekinesie 1 163 | à la demande (EffetsMagie) | pools GPU, globales shader magie_* |
| Météo / cycle | cycle.gd, meteo/meteo.gd, neige, fx/pixel_fx_neige | monde | climat de l'HÔTE |
| Réseau | reseau/ (40 fichiers, 9 107 l.) | autoloads + installateurs statiques | monde (get_node /root), statiques `_reseau_garde` |
| Sauvegarde | sauvegardes.gd, monde.sauvegarder/exporter/importer, rpg/migration, reseau/sauvegarde_multi | monde | lu aussi en direct par tertre:1053, grotte_acces:807, menu_pause:277, ecran_titre ×3, jeu ×4 |
| UI / menus | hud, hud_combat, menu/ (16), menu_pause, menu_options, ecran_titre, icones_* | monde._interface | monde (duck typing) |
| Audio | sons, sons_magie, monde._audio (générateurs vent/feu dans monde.gd) | monde | — |
| FX | fx/ (19), combat/sang 809 + sang_v3 689 (les deux actifs), demembrement 978 | divers | PixelFx statique |

### 2.4 Dépendances croisées et cycles
- Cycles de `preload` : **aucun** réel (seul butin.gd se précharge lui-même pour `set_script`, inoffensif). Pas de risque de chargement circulaire constaté.
- Couplage en étoile autour de monde.gd : **659 accès `monde.xxx` depuis d'autres fichiers, 78 attributs distincts** ; monde.gd n'a pas de `class_name` → tous ces accès sont non typés (`has_method` ×262, `.call("…")` ×198 dans le projet) : une faute de frappe ou un renommage casse à l'exécution, pas à l'analyse.
- jeu.gd (helper statique de l'écran titre) et ecran_titre.gd font `load("res://scripts/monde.gd").fichier_sauvegarde()` (jeu.gd:176,285,305,317 ; ecran_titre.gd:973,999,1164 ; menu_options.gd:456) : charger monde.gd tire ses 14 `preload` (joueur, draugr, village, villageois, tertre, dragon…) pour lire un nom de fichier qui vit dans Sauvegardes.
- Autoloads réseau résolus par 30 chemins absolus `/root/...` et ~8 accesseurs `R()` différents (combat_coop, reseau_corps, pause_coop, reseau_lieux, resilience, meteo…) — contournement voulu des tests `-s` sans autoload, mais dupliqué.

### 2.5 Dieu-objets
- **monde.gd (2 696 l., 151 fonctions)** : génération du relief (≈10 fonctions de hauteur empilées), terrain/collision, environnement/lune/brume locale, feu de camp, création du joueur, de l'interface, des ennemis (fabrique `creer_ennemi`, `script_ia`), de la faune, des villageois et naissances différées, 6 « pilotes » de persos de démonstration, tertre/grotte/dragon, gel sous terre (`_sous_terre`, `_geler_exterieur` qui parcourt TOUT l'arbre), sauvegarde/chargement/autosauvegarde/export coop, avatars coop, audio procédural (vent, feu), musique, ~500 lignes d'outillage de captures/tests (`_capture`, `_lot_captures` 207 l., `_scenario`, `_test_combat`, `_aller_*`), uniques du village, épée forgée. 107 appels à `_arguments()`.
- **gestion_magie.gd (4 010 l., 142 fonctions)** : bien sectionné (pools, éclairs, cristaux, disques, auras, jets, projectiles, impacts, zones, statuts, enchantements, réactions, préchauffage) mais un seul nœud ; c'est surtout un problème de taille, pas de couplage.
- **mains.gd (2 116 l., 139 variables)** : orchestrateur de combat déjà délégué à 15 composants (bonne intention), reste gros.
- **draugr.gd (1 662 l., 114 variables)** : `_physics_process` de 354 lignes ; duplique combat/ennemi_base.gd (43 fenêtres de 10 lignes identiques) au lieu d'en hériter.
- crypte_decor.gd 3 006 l., grotte_decor 2 406, village.gd 2 226 : générateurs procéduraux monolithiques.

## 3. Constats (format : ID | Prio | fichier:ligne | constat | cause | conséquence | correction | preuve)

A-01 | P1 | monde.gd:11-13, joueur.gd:22, vegetation.gd:56,95, rochers.gd:48, ps1.gdshader:29,425,432, carte_terrain.gdshader:11,17, couche_neige.gd:27, sol_v2.gd:291,356, + liste §1 | La taille du monde est écrite en dur dans ≥ 25 endroits (GDScript ET shaders), sous 4 formes : constantes 240/120/121/960, bornes ±108/112/116/118, coordonnées absolues de lieux (dupliquées), duck-typing `monde.TAILLE` | aucune source de vérité « étendue du monde » ; terrain pensé comme une seule tuile | passer à 1 km² oblige à retoucher ~25 fichiers dont 3 shaders ; oublis = bord invisible, neige/sol décalés, carte fausse, joueur bloqué à 108 m | un `Monde.etendue` (Rect2) + `Monde.origine_lieu(id)` uniques, lus par shaders via uniform/global ; remplacer les littéraux sans changer les valeurs (lot purement mécanique, testable par capture identique) | `grep` §1 ; CERCLE écrit 4× |

A-02 | P1 | monde.gd:104-292 ; jeu.gd:345-360 ; menu_pause.gd:186 | Le monde entier est construit d'un bloc dans `_ready` (≈40 étapes séquentielles) et ne peut pas être déchargé : le retour au titre redémarre le PROCESSUS | architecture « une scène = tout le monde », état global statique non réinitialisable proprement | 1 km² : chargement linéaire en surface (déjà ~10-13 s pour 240 m → ordre de grandeur ×17 en surface brute), RAM proportionnelle ; aucun mécanisme pour décharger un chunk puisque rien n'est conçu pour être libéré ; le redémarrage masque des fuites d'état statique | ne pas réécrire : extraire d'abord la génération en « producteurs par zone » (fonction pure (zone, graine) → nœuds), puis un gestionnaire de chunks qui les appelle ; prérequis A-03/A-05 | lecture monde.gd:104-292 ; Jeu.relancer |

A-03 | P1 | monde.gd:116 ; vegetation.gd:46,87 ; rochers.gd:31 ; cercle_runique.gd:66 ; Palette.texture(…, rng) monde.gd:133-137 | RNG global `monde.rng` (graine 1234) consommé dans un ordre imposé ; commentaires « ne pas changer l'ordre » (cercle_runique.gd:3, rochers.gd:4) | génération séquentielle globale | incompatible avec une génération par chunk (l'ordre de visite changerait tout) et fragile en coop (chaque invité génère localement : un tirage ajouté = mondes divergents) | une graine dérivée par (système, chunk) comme le font déjà ZoneBiome.graine("…") pour sous_bois/details_sol/faune ; geler la forêt actuelle par un précalcul si l'identique est requis | grep `monde.rng` |

A-04 | P1 | monde.gd:1323, 1343 | Identifiant d'ennemi = `type_<nombre d'ennemis déjà créés>` ; sauvé dans `draugrs_morts` | id dépendant de l'ordre de création | ajout/retrait d'un ennemi ou création paresseuse par chunk → les morts sauvegardés désignent d'autres ennemis (ressuscités / tués à tort) ; coop : divergence si l'ordre diffère | id stable par spawn (lieu + index local du lieu), migration des sauvegardes | extrait `"%s_%d" % [type, draugrs.size()]` |

A-05 | P1 | monde.gd (659 accès externes, 78 attributs) | monde.gd est le registre de services de tout le jeu, accédé sans type | absence de couche « services » ; monde sans class_name | toute extraction (chunks, serveur dédié, tests unitaires) bute sur des accès `monde.x` dispersés ; erreurs seulement à l'exécution | introduire progressivement des accesseurs typés (un `class_name Monde` + interfaces minces : Relief, Lieux, Population) sans déplacer le code d'abord | `grep -rhoE '\bmonde\.[a-z_]+'` |

A-06 | P1 | combat/elements.gd:33 ; 84 `.joueur =` ; 7 `get_first_node_in_group("joueur_local")` ; draugr.gd:612 `c == joueur` ; monde._sous_terre :1208 | Hypothèse « un seul joueur » encore structurante (cible = `joueur`, gel du monde quand l'HÔTE descend) | jeu solo étendu en coop par rustines | coop 4 : surface gelée pour les 3 autres si l'hôte entre dans la crypte ; IA, météo, LOD calculés pour le joueur local | « joueurs proches » partout (Elements.tous_les_joueurs existe déjà) ; gel par zone occupée, pas par état de l'hôte | extraits cités |

A-07 | P1 | draugr.gd:591-944 ; combat/ennemi_base.gd | draugr.gd (1 662 l.) ne dérive pas d'EnnemiBase et en duplique ~43 blocs ; son `_physics_process` (354 l.) tourne à chaque image sans gel de distance | historique : EnnemiBase créé après draugr | ×N ennemis sur 1 km² = coût CPU linéaire même hors de vue ; corrections à faire deux fois (gel, LOD, coop) | brancher le gel de distance d'EnnemiBase (« gel hors salle active ») sur draugr d'abord (petit), unification d'héritage ensuite | dup.py : 43 fenêtres ; lecture 591-600 |

A-08 | P2 | magie/arret_temps.gd:248-258 | Le sort d'arrêt du temps parcourt 5 fois l'arbre ENTIER (`find_children("*", …, true)`) | recherche par type plutôt que registre | pic proportionnel au nombre de nœuds du monde (déjà des dizaines de milliers ; ×N à 1 km²) | registres/groupes tenus à jour (projectiles, ragdolls, RigidBody actifs, particules) | extrait |

A-09 | P2 | monde.gd:1263-1292 | `_geler_exterieur` fait `find_children("*","Node3D",true)` sur tout le monde à chaque entrée sous terre | idem | pic à chaque transition crypte/grotte, croît avec le monde | groupe « interactif_surface » rempli à la création | extrait |

A-10 | P2 | projectile.gd:393-396 ; magie/projectile_sort.gd:94 | Chaque projectile reconstruit à CHAQUE image physique la liste d'exclusion de TOUS les ennemis du monde | exclusion par RID au lieu de couches de collision | O(projectiles × ennemis) ; pluie de flèches + 1 km² peuplé = coût quadratique | masques/couches de collision dédiés (ennemis ↔ flèches ennemies) | extrait |

A-11 | P2 | jeu.gd:45-50 ; monde.gd:1772-1795 ; joueur.gd:328 | `PERIODE_TEST_EQUIPEMENT := true` VÉRIFIÉ : tout exe hors mode outil donne à chaque nouvelle partie toutes armes/armures/bijoux/tomes, +5000 pièces et +10 000 de capacité | drapeau de période de test laissé actif (demande utilisateur du 2026-11-12, à remettre à false selon la mémoire projet) | gameplay et équilibrage faussés dans toute campagne de test/stabilité ; pas de crash | repasser à false au moment où l'utilisateur le décide (1 ligne) ; ne pas le faire dans l'audit sans son accord | jeu.gd:45 |

A-12 | P2 | 137 fichiers / 233 appels `OS.get_cmdline_user_args()` ; ~496 options distinctes ; monde.gd:2165-2660 | Les options d'essai/A-B (`--sans-*` ×21, captures, poses, scénarios) sont noyées dans le code de jeu ; ~500 lignes d'outillage dans monde.gd | outillage de captures greffé dans le runtime | chemins de code rarement exercés en jeu réel, comportement différent selon les arguments, monde.gd gonflé ; risque qu'une option de test change le jeu livré | un seul lecteur d'options (déjà amorcé par Jeu.mode_outil) ; déplacer `_capture/_lot_captures/_scenario/_test_combat` dans un nœud « Outillage » ajouté seulement en mode outil | comptes grep |

A-13 | P2 | 48 data/*.json ; 45 `JSON.parse_string` + 6 `JSON.new` | Aucune validation de schéma : la plupart vérifient seulement `is Dictionary` puis accèdent aux clés sans contrôle (ex. faune.gd:60, crime.gd:240) | données ajoutées à la main | à 1 km² le volume de données (quêtes, PNJ, lieux) explose : une clé manquante/typée faux = erreur au milieu d'une partie, pas au chargement | un validateur de schéma minimal par fichier lancé par un test (pas au runtime) | 48/48 fichiers valides syntaxiquement (json.load) |

A-14 | P2 | tertre.gd:1052-1058 ; grotte_acces.gd:806-812 ; menu_pause.gd:277 ; ecran_titre.gd:973,999,1164 ; jeu.gd:176-317 | La sauvegarde est relue en direct depuis le disque par 6 fichiers (dont deux copies identiques de `_morts_sauvegardes`) | pas de modèle de sauvegarde en mémoire | état divergent possible (fichier d'un autre emplacement, sauvegarde en cours d'écriture, invité coop sans fichier monde) ; dette dupliquée | une seule source (`Sauvegardes.lire_courante()` avec cache invalidé à l'écriture) | grep fichier_sauvegarde() |

A-15 | P2 | magie/gestion_magie.gd 4 010 ; crypte_decor 3 006 ; monde 2 696 ; grotte_decor 2 406 ; village 2 226 ; mains 2 116 ; grotte 1 935 ; grotte_kit 1 888 ; draugr 1 662 ; impact_corps 1 578 ; donjon_kit 1 567 ; crypte_textures 1 564 ; villageois 1 536 ; sorts_esprit 1 510 | 14 scripts > 1 500 lignes ; 28 fonctions > 150 lignes (max sol.gd:193 `_calculer` 389 l., draugr `_physics_process` 354, crypte_textures `_pierre` 242, menu_options `_ready` 228) | accrétion par lots | maintenance et revue difficiles ; régressions croisées | découper seulement ceux qu'un chantier d'agrandissement touche (monde, draugr, village) ; laisser les générateurs de textures (stables) | funcs150.txt |

A-16 | P2 | combat/sang.gd + sang_v3.gd ; sol + sol_v2 ; village_bati + village_bati_q ; crypte_decor/crypte_donjon/crypte_v2/donjon_kit ; grotte/grotte_kit/grotte_modules/grotte_decor ; feu_v2, foudre_v2, pixel_fx_v4 | Versions successives qui coexistent et sont TOUTES atteignables ; deux pipelines de sang actifs | remplacement par ajout sans retrait | double coût mémoire/compilation, comportement selon la branche prise, 5 fichiers pour un donjon | inventorier quelle version sert réellement en jeu (traces de chargement) puis retirer l'ancienne, lot par lot avec tests | registre (références) |

A-17 | P2 | textures procédurales : chasseresse/mage/troll/draugr/gardien/guerrier_textures ; draugr_nordique↔guerrier_nordique (40) ; garde_village↔villageois (17) ; garde_tripo↔mage_tripo (13) | Duplication notable : 195 fenêtres de 10 lignes identiques entre fichiers | copier-coller par personnage | correctifs à appliquer N fois ; écarts silencieux | factoriser uniquement les briques communes de textures/corps (bruit, cuir, métal) | dup.py |

A-18 | P2 | export_presets.cfg:11 | Filtre d'exclusion d'export maintenu à la main (~120 chemins de PNG un par un) ; scènes de test/démo (test_combat, galerie_magie, demo_pixel_fx*, test_magie, test_degats, test_troll_mage) non exclues | pas de convention de dossier « dev » | exe plus gros, risque d'exclure un fichier encore utilisé ou d'inclure des essais à chaque nouvel asset | dossiers `assets/_dev/`, `scenes/dev/` exclus par motif | extrait |

A-19 | P2 | 133 `_process` + 29 `_physics_process` ; 259 `connect` / 11 `disconnect` | Beaucoup de traitements par image et connexions jamais retirées | conçu pour un monde qui ne se décharge jamais (A-02) | quand des chunks seront libérés : connexions vers des autoloads/statiques à nettoyer, `_process` à grouper par zone active | à intégrer au gestionnaire de chunks (désactivation par zone), pas avant | comptes grep |

A-20 | P2 | 859 `static var` (228 fichiers) dont état de partie : Marchand, ButinTables, Stockage, ObjetsVivants, Sauvegardes.actif, ZoneBiome.actif, Elements.joueur, PixelFx._en_cours | État global mutable dispersé, remis à zéro à la main dans monde._ready (monde.gd:243-246) | pattern « classe statique = service » | un oubli de `reinitialiser()` = fuite d'une partie sur l'autre (masquée aujourd'hui par le redémarrage du processus) ; bloque un chargement de partie sans relance | registre des états de partie avec `reinitialiser()` appelé en un point, test qui vérifie l'état vierge | grep `^static var` |

A-21 | P2 | outils/ : 235 test_*.gd, 162 lancés par tous_les_tests.sh, 29 par des .sh réseau dédiés, **44 lancés par aucun runner** dont test_determinisme_monde, test_meteo, test_relief, test_eau, test_son, test_projectiles_plantes | Tests orphelins | ajoutés hors de la liste | le déterminisme (prérequis coop + chunks) n'est jamais vérifié automatiquement | les inscrire ou les supprimer (signalé à l'auditeur tests) | script python §registre |

A-22 | P3 | 23 scripts NON atteignables depuis le jeu (4 456 l.) : archer_tripo, combat/joueur_test, mannequin, scene_test_degats, scene_test_troll_mage, zone_collisions, fx/demo_pixel_fx(_v2), magie/galerie_magie, scene_test_magie, menu_decor/outils/×6, reseau/proto_×6, test_combat ; 9 scènes de test/démo ; shaders crypte_flamme.gdshader et flamme_sprite.gdshader référencés nulle part ; 2 JSON `*_brut.json` lus par aucun script | code d'essai rangé dans scripts/ | bruit pour la maintenance, inclus dans l'export (sauf menu_decor/outils) | déplacer vers outils/ ou supprimer après accord | registre colonnes utilise_par/statut |

A-23 | P3 | A_fonctions_mortes_candidates.txt | 62 fonctions jamais nommées ailleurs (ex. monde.gd:2484 `_restaurer_lumiere`, jeu.gd:175 `sauvegarde_existe`, hud.gd:492 `_cadre_alpha`, mains.gd:329 `_texture_lame`, equipement_mains.gd:291 `index_raccourci`) | restes de lots | bruit | supprimer après vérification d'appel dynamique (`call("…")`, connexions par nom) | 1 occurrence chacune (grep -w) |

A-24 | P3 | 26 `const X_ACTIF := true/false`, 19 à false (pixel_fx_monde.gd:12-15, pixel_fx_creatures.gd:16-19, pixel_fx_pickups.gd:121, village_bati.gd:780…) | Branches désactivées gardées compilées | retours utilisateur « coupé » | code mort qui vieillit sans test | retirer ou documenter comme option | grep |

A-25 | P3 | jeu.gd:176,285,305,317 ; ecran_titre.gd:973,999,1164 ; menu_options.gd:456 | `load("res://scripts/monde.gd")` depuis l'écran titre pour un nom de fichier | délégation historique | chargement inutile de tout l'arbre de preload au titre ; couplage UI→monde | appeler `Sauvegardes.fichier(Sauvegardes.actif)` directement | extraits |

A-26 | P3 | scripts/ racine : 229 fichiers, 112 666 l. | Arborescence plate (village, donjons, PNJ, décor, textures mélangés) ; nommage : scène de jeu « foret_test », suffixes _v2/_v3/_q/_tripo, préfixes mélangés | croissance organique | lisibilité ; un découpage par chunk/système ne se voit pas | ranger par système (déplacements avec uid conservés) — seulement après stabilisation | find |

A-27 | P3 | 10 autoloads EOS | Chargés au démarrage même hors ligne | config du plugin | coût de démarrage et surface de plantage hors ligne | à mesurer ; garder si négligeable | project.godot |

A-28 | P3 | assets/modeles/humains/T_Hair_2_Normal.png, cheveux/T_Hair_2_Normal.png, femme_vetue_T_Hair_2_Normal.png (4,5 Mo ×3) | Textures dupliquées | imports glb successifs | +9 Mo disque/export, VRAM si toutes chargées | dédupliquer (à faire par l'auditeur mémoire/GPU qui vérifiera le chargement réel) | du/find |

A-29 | P3 | 262 `has_method`, 198 `.call("…")`, var `monde`/`joueur` souvent non typées | Duck typing massif | absence de class_name sur monde, contournement des tests `-s` | erreurs de renommage invisibles avant l'exécution | typer progressivement (A-05) | grep |

## 4. Notes

**Qualité du code : 58/100.** Points forts réels : typage statique quasi systématique (38 868 déclarations typées contre 151 non typées), documentation d'en-tête dense et datée qui explique les « pourquoi » (bugs, mesures), zéro TODO/FIXME, écriture de sauvegarde atomique avec relecture (sauvegardes.gd:77-98), aucun cycle de preload, gros effort de tests (235 scripts). Pénalités : 14 fichiers > 1 500 l. et 28 fonctions > 150 l., duplication mesurée (195 blocs, draugr vs EnnemiBase), versions empilées actives (sang/sang_v3…), ~4 500 l. de code non atteignable et ~60 fonctions mortes, outillage de test mêlé au runtime (~500 options), drapeau de test actif dans l'exe, JSON sans schéma, duck typing autour de monde.

**Architecture : 42/100.** Le jeu est une tranche verticale « tout-en-un » : une scène, un `_ready` séquentiel qui génère le monde entier, un orchestrateur de 2 700 lignes que 78 attributs exposent au reste du code, un état global statique qu'on ne sait remettre à zéro qu'en relançant le processus, un RNG global à ordre imposé, des ids d'entités dépendants de l'ordre et une taille de monde écrite en dur dans ~25 fichiers (dont des shaders). Ce sont exactement les quatre propriétés qu'un monde streamé interdit. Les sous-systèmes récents sont mieux conçus (combat composé, ZoneBiome.graine, EnnemiBase avec gel, réseau par contrat) et montrent la bonne direction. Ce n'est pas mauvais pour 240 m solo ; c'est insuffisant tel quel pour 1 km² coop 4, et bloquant pour 5 km².

## 5. Les 10 refactorisations qui débloquent vraiment l'agrandissement (ordre conseillé)

1. **Source unique de l'étendue et des lieux** (A-01) : `Monde.etendue` + table de lieux ; remplacer les littéraux (GDScript + 3 shaders) à valeurs identiques ; preuve = captures identiques.
2. **Graines dérivées par (système, zone)** à la place de `monde.rng` (A-03), forêt actuelle figée par précalcul si l'identique est exigé ; inscrire test_determinisme_monde dans la suite.
3. **Identifiants stables d'entités** (lieu + index local) + migration de sauvegarde (A-04).
4. **Relief pur et sans état** : `HauteurMonde.hauteur(x,z)` statique, thread-safe, sans dépendre de l'instance monde (84 appels) — prérequis du terrain par morceaux et de la génération en fil.
5. **Producteurs par zone** : extraire de monde._ready chaque étape « placement » en fonction (zone, graine) → données, puis instanciation séparée (A-02). Pas de réécriture : on déplace des blocs existants.
6. **Gestionnaire de chunks** (chargement/déchargement, LOD terrain 2 niveaux, collision locale) appelant ces producteurs ; persistance des modifications par chunk (morts, objets déplacés, contenants).
7. **Gel/activation par zone occupée par N joueurs** (A-06, A-07, A-19) : draugr branché sur le gel d'EnnemiBase, fin du gel « hôte sous terre ».
8. **Registres au lieu de balayages d'arbre** (A-08, A-09, A-10) : groupes tenus à jour, couches de collision pour les projectiles.
9. **Réinitialisation centralisée de l'état statique de partie** (A-20) pour pouvoir charger/décharger sans relancer le processus.
10. **Interface typée de monde** (A-05/A-29) : `class_name Monde` + 3-4 services minces (Relief, Lieux, Population, Sauvegarde) ; et sortir l'outillage de captures dans un nœud chargé seulement en mode outil (A-12).

**À NE PAS faire :** réécrire monde.gd ou passer à des scènes .tscn en bloc ; découper gestion_magie/crypte_decor/générateurs de textures (gros mais stables, hors chemin de l'agrandissement) ; ranger l'arborescence avant la stabilisation (uid, régressions de chemins) ; unifier draugr dans EnnemiBase en une fois (brancher d'abord le gel) ; supprimer les versions _v2/_v3 sans trace de chargement prouvant laquelle sert ; repasser thread_model à 2 sans résoudre la course de RID documentée (fil_verrou.gd) ; toucher à PERIODE_TEST_EQUIPEMENT sans l'accord de l'utilisateur ; ajouter un framework de schéma JSON au runtime (un test suffit).
