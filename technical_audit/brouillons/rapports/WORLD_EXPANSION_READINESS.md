# WORLD_EXPANSION_READINESS — préparation à la carte 1 km² continue, puis infinie

État au 2026-12-04. Décision utilisateur (JOURNAL, 2026-12-03 14:30) : **monde CONTINU de 1 km², extensible, peut-être en
morceaux infinis ; pas de régions séparées ; aucune borne en dur.**
Sources : `technical_audit/contradictoire/ARCHI_GENERATION.md` (feuille de route corrigée, qui remplace celle de
BUGS_AND_RISKS phase 2 : 19-31 j-agent, étapes 3→10), `brouillons/A_architecture.md`, `D_cpu_echelle.md`,
`E_sauvegardes_generation_tests.md`, BUGS_AND_RISKS.md (ce dossier).

## 0. Verdict de capacité (provisoire)

Le moteur du jeu, tel quel, **ne peut pas** porter 1 km² : tout le monde est bâti au lancement (monde.gd:104-289), le coût de
démarrage et de mémoire est linéaire en contenu total, la taille est en dur dans ≥ 25 endroits dont des shaders, la génération
dépend d'un RNG global à ordre imposé, les ids d'entités sont des rangs, et rien ne se décharge sans relancer le processus.
Le monde actuel fait 240 × 240 m (≈ 0,058 km²) : **1 km² = ×17 en surface.** Note provisoire « capacité 1 km² » : 15/100.

## 1. PRÉREQUIS — à lever AVANT toute ligne de streaming

| # | prérequis | pourquoi | coût estimé | source |
|---|---|---|---|---|
| P-1 | **Ensemble de morts explicite** (persistant, par id de donnée) qui remplace l'invariant « libéré = mort » | le lot D déduit la mort de la libération (monde.gd:1380-1393, 1749-1756) ; un morceau déchargé libère des vivants → ils seraient comptés morts. Déjà défait par tertre.gd:1027 et grotte_jeu.gd:734 | ≈ ½ j-agent | ARCHI_GENERATION |
| P-2 | **Ids stables** = (lieu / morceau, index local) indépendants de l'ordre de création, + migration de sauvegarde | aujourd'hui `type_<rang>` (monde.gd:1323, 1343) ; lot D : compteur monotone mais toujours un rang (HR-028 partiel) ; création paresseuse par morceau → les morts sauvegardés désigneraient d'autres ennemis | inclus étape 2 | A-04, E-07 |
| P-3 | **Relief pur** : `hauteur(x, z)` statique, sans état, thread-safe, sans dépendre de l'instance monde (84 appels) | prérequis du terrain par morceaux et de la génération dans un fil | inclus étape 3 | A §5.4 |
| P-4 | **Décision DA sur le relief à grande échelle** | le relief actuel est une **cuvette fermée** : `smoothstep(70, 118, |p|) * 24` (monde.gd:504) + arrière-plan peint 150-2 500 m. Un monde continu n'a pas de bord : il faut décider à quoi ressemble le relief hors de la cuvette (vallées, crêtes, horizon) avant de coder | décision utilisateur, puis 2-4 j | ARCHI_GENERATION |
| P-5 | **Biomes** | il n'y a pas de système de biomes : ZoneBiome est un rectangle de 62 × 68 m (zone_biome.gd:27-33) ; `meteo.climat_en` est un embryon. 1 km² d'un seul biome = 1 km² de copier-coller | étape 10 (3-5 j) mais à concevoir en même temps que P-4 | ARCHI_GENERATION |
| P-6 | **Navigation** | 0 nœud Navigation*, 0 AStar dans le projet : les PNJ et ennemis se déplacent par règles locales. À 1 km² il faut au minimum un graphe de routes | étape 10 | ARCHI_GENERATION |

S'y ajoutent, issus de l'audit : session 8 h verte, fusion S2 + C2 avec suite STRICT=1 complète, `test_tout_reseau.sh` vert sur
la fusion, empreintes de déterminisme **par système** (l'empreinte md5 globale du lot L cassera à la 1re graine par morceau).

## 2. Feuille de route corrigée (ARCHI_GENERATION) — monde continu 1 km² puis infini

| étape | contenu | j-agent | risque | preuve de sortie |
|---|---|---|---|---|
| 0 | socle : empreintes **par système** (relief, forêt, rochers, village, grotte, crypte), suite de référence | 0,5-1 | faible | empreintes identiques sur 2 processus |
| 1 | **contrat de coordonnées** : source unique de l'étendue, des lieux, de la taille de morceau ; retrait des ≥ 25 littéraux (GDScript + shaders), dont carte_monde.gd:42, tertre.gd:1009 | 1,5-2,5 | moyen (shaders) | captures identiques avant/après |
| 2 | **invariants d'état** : ensemble de morts explicite + ids de données + migration | 1,5-2,5 | moyen (sauvegardes existantes) | test de migration ; mort d'un ennemi dans un morceau déchargé puis rechargé |
| 3 | **relief pur et extensible** + décision DA cuvette | 2-4 | moyen | relief identique dans la zone actuelle ; continuité au-delà |
| 4 | **graines par (système, morceau)** via `alea_pos` ; fin du RNG global | 2-3 | moyen (la forêt actuelle change sauf précalcul — « nouvelle disposition OK » décidé par l'utilisateur) | test 2 processus **+ ordre de génération inverse** |
| 5 | **couche sol streamée** : morceaux de terrain HeightMapShape3D, collision locale, en headless ET en rendu, avec ET sans fils | 7-11 | **élevé** | 200 rotations de morceaux sans fuite ; pic d'image < 33 ms |
| 6 | **lieux comme unités** chargées/déchargées (village, crypte, grotte, tertres, intérieurs) | 6-10 | **élevé** (village 3 s, PNJ 8,6 s, tertre 7,4 s de construction aujourd'hui — ARCHI M7) | entrée/sortie de lieu sans pic > 33 ms ; nœuds stables |
| 7 | **activation unifiée par joueurs** (remplace SalleActive, `_geler_exterieur`, gel_distance ; fin de « l'hôte sous terre gèle la surface ») | 2-4 | moyen | test 4 joueurs dispersés (2 instances au minimum) |
| 8 | **coop par pertinence** (réplication limitée à ce qui est proche de chaque joueur) | 4-6 | élevé | test réseau 2 PC, 4 joueurs dispersés |
| 9 | horizon et carte du monde | 2-3 | faible | |
| 10 | biomes + navigation minimale (graphe de routes) | 3-5 | moyen | |
| ∥ | **déchargement complet** / sortie propre (HR-013, rc=116 + 119 erreurs texture à la sortie de l'exe) | 2-4 | moyen | hors chemin critique ; à faire avant la publication |
| ∞ | **origine flottante** (monde infini) | 6-12 | élevé | indispensable avant ~4 km du centre (float32 correct jusqu'à ~4-8 km, ARCHI M8) |

**Chemin critique : 1 → 3 → 4 → 5 → 6 → 8.**
**Total 1 km² continu : 28-47 j-agent + 2-3 semaines de validations** (tests utilisateur, 2 PC, sessions longues).
**Infini : + 6-12 j-agent.** Le contenu (lieux, quêtes, PNJ, décors pour remplir 1 km²) **n'est pas compté.**

Le déchargement complet (ancienne « étape 3 ») est sorti du chemin critique : le streaming n'a besoin que de la rotation des
morceaux, qu'on teste directement (étape 5).

## 3. Pièges Godot identifiés (ARCHI_GENERATION)

- `ResourceLoader.load_threaded_*` : avec thread_model=1 et FilVerrou (fil_verrou.gd:24), les fils sont sérialisés en headless ;
  10 minidumps dans WorkerThreadPool (M5) → un **mode sans fil** doit rester fonctionnel et testé (M4).
- Jolt : ne créer/détruire des corps qu'**hors des callbacks physiques** (cf. garde_mort_repulsion du lot T).
- Préchauffage des shaders **par type de lieu** (53-60 compilations de pipelines par mesure aujourd'hui).
- `node_added` global et balayages d'arbre (arrêt du temps ×5, `_geler_exterieur`) : coûts proportionnels au monde chargé.
- 259 `connect` / 11 `disconnect` : chaque morceau libéré doit couper ses connexions.
- 889 `static var` : l'état de partie global doit être rangé par morceau ou remis à zéro centralement.

## 4. Ce qui est déjà prêt ou réutilisable

- Faune « en bulle » (apparition autour des joueurs, plafond 9, gel > 90 m) : modèle à généraliser.
- gel_distance.gd : mécanique de gel/dégel avec hystérésis (120 / 110 m) réutilisable dans l'activation unifiée.
- Sauvegarde atomique avec rotation (lot S, + S2 à fusionner) : base saine pour une persistance par morceau.
- Chargement étalé (`_souffle()`) et monde léger : utiles pour les tests de l'étape 5.
- camera.far 90 m, rayon visible 90 m : budget de visibilité déjà petit, favorable au streaming.

## 5. Ce qui empêche de commencer maintenant

1. Session 8 h en cours ; au relevé de 01h15 la pente RAM (working set, 2e moitié) vaut +12,9 Mo/h > 5 Mo/h (STRESS_TEST_RESULTS.md).
2. S2 et C2 non fusionnés ; aucune suite complète sur la tête actuelle.
3. Aucun test réseau sur la fusion ; G et D jamais testés à 2 instances.
4. Décision DA sur le relief (P-4) non prise.
5. Aucune mesure de performance opposable : impossible de savoir si une étape dégrade le jeu (PERFORMANCE_BENCHMARKS.md §5).

## 6. Recommandation

NO GO pour agrandir la carte tel quel. GO CONDITIONNEL pour commencer les **fondations** (étapes 0, 1, 2, puis 3 après la décision
DA), qui ne changent pas ce que voit le joueur et se prouvent par empreintes et captures identiques, une fois levées les conditions
de AUDIT_REPORT.md §7. Ne pas commencer l'étape 5 (streaming) avant que P-1 à P-4 soient faits et que le protocole de banc
opposable existe.
