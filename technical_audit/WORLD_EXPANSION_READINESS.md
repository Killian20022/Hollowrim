# WORLD_EXPANSION_READINESS — préparation à la carte 1 km² continue, puis infinie (rapport final, 2026-12-05)

Tête `f12de1b3`. Décision utilisateur (JOURNAL, 2026-12-03 14:30) : **monde CONTINU de 1 km², extensible, peut-être en morceaux
infinis ; pas de régions séparées ; aucune borne en dur.**
Sources : `technical_audit/contradictoire/ARCHI_GENERATION.md` (feuille de route corrigée), `brouillons/A_architecture.md`,
`D_cpu_echelle.md`, `E_sauvegardes_generation_tests.md`, BUGS_AND_RISKS.md, STRESS_TEST_RESULTS.md. Brouillon :
`technical_audit/brouillons/rapports/WORLD_EXPANSION_READINESS.md`.

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | monde.gd, générateurs (terrain, forêt, village, crypte, grotte, tertres), zone_biome.gd, sauvegardes, registre complet |
| problèmes par criticité | P1 bloquants : HR-024, 025, 026, 027, 029, HR-028 (partiel), HR-039, NEW-M1 ; prérequis absents P-1 à P-6 (§2) |
| corrigés | aucun prérequis d'agrandissement n'est fait ; HR-030 (gel par distance) et HR-032 (dépouilles bornées) aident |
| non résolus | §2, §3 |
| fichiers modifiés | aucun pour l'agrandissement (interdit par la consigne avant validation) |
| tests exécutés / non exécutés | empreinte md5 globale (L) ; aucun test de morceaux (le système n'existe pas) ; échelle éditeur +0..200 draugrs |
| performances avant / après | PERFORMANCE_BENCHMARKS.md ; aucune mesure à l'échelle 1 km² possible |
| limites, risques, recommandations | §5-§8 |

## 1. Verdict de capacité

Le moteur du jeu, tel quel, **ne peut pas** porter 1 km² : tout le monde est bâti au lancement (monde.gd:104-289), le coût de démarrage
et de mémoire est linéaire en contenu total, la taille est en dur dans ≥ 25 endroits dont des shaders, la génération dépend d'un RNG
global à ordre imposé, les ids d'entités sont des rangs, rien ne se décharge sans relancer le processus, et il n'y a ni biomes ni
navigation. Le monde actuel fait 240 × 240 m (≈ 0,058 km²) : **1 km² = ×17 en surface.** Note « capacité 1 km² » : **15/100.**

La session 8 h finale ajoute un point : sur 0,058 km², la mémoire statique Godot croît encore d'environ 12 Mo/h sans cause connue
(NEW-M1). Agrandir avant de comprendre cette croissance multiplierait un défaut qu'on ne sait pas mesurer correctement (le working
set du processus est faussé par Windows).

## 2. Prérequis à lever AVANT toute ligne de streaming

| # | prérequis | pourquoi | coût | source |
|---|---|---|---|---|
| P-1 | **ensemble de morts explicite** (persistant, par id de donnée) au lieu de « libéré = mort » | un morceau déchargé libère des vivants, qui seraient comptés morts (monde.gd:1380-1393, 1749-1756 ; déjà défait par tertre.gd:1027 et grotte_jeu.gd:734) | ≈ ½ j-agent | ARCHI_GENERATION |
| P-2 | **ids stables** (lieu / morceau, index local) + migration de sauvegarde | `type_<rang>` (monde.gd:1323, 1343) ; avec une création par morceau, les morts sauvegardés désigneraient d'autres ennemis | inclus étape 2 | A-04, E-07 |
| P-3 | **relief pur** `hauteur(x, z)` statique, sans état, utilisable dans un fil | prérequis du terrain par morceaux (84 appels à l'instance monde) | inclus étape 3 | A §5.4 |
| P-4 | **décision DA sur le relief hors de la cuvette** | relief actuel = cuvette fermée `smoothstep(70, 118, |p|) * 24` (monde.gd:504) + arrière-plan peint | décision utilisateur, puis 2-4 j | ARCHI_GENERATION |
| P-5 | **biomes** | ZoneBiome = un rectangle de 62 × 68 m (zone_biome.gd:27-33) | étape 10, à concevoir avec P-4 | ARCHI_GENERATION |
| P-6 | **navigation** | 0 nœud Navigation*, 0 AStar ; E7 montre déjà la limite dans un seul village (villageois coincés, `_route_haute_rue` codée à la main, test_vie rouge) | étape 10, à avancer si le village est dupliqué | ARCHI_GENERATION, E7 |

S'y ajoutent, issus de l'audit (conditions du verdict, §6) : mémoire statique comprise ; 2e session 8 h verte (autre graine) ; tests
réseau au calme puis 2 PC ; isolation des tests et suite complète verte sur la tête ; test_vie et coups d'arme corrigés ; empreintes de
déterminisme **par système**.

## 3. Feuille de route (ARCHI_GENERATION) — monde continu 1 km² puis infini

| étape | contenu | j-agent | risque | preuve de sortie |
|---|---|---|---|---|
| 0 | socle : empreintes **par système** (relief, forêt, rochers, village, grotte, crypte), suite de référence | 0,5-1 | faible | empreintes identiques sur 2 processus |
| 1 | **contrat de coordonnées** : source unique de l'étendue, des lieux, de la taille de morceau ; retrait des ≥ 25 littéraux (GDScript + shaders) | 1,5-2,5 | moyen (shaders) | captures identiques avant / après |
| 2 | **invariants d'état** : ensemble de morts explicite + ids de données + migration | 1,5-2,5 | moyen (sauvegardes existantes) | test de migration ; mort d'un ennemi dans un morceau déchargé puis rechargé |
| 3 | **relief pur et extensible** + décision DA | 2-4 | moyen | relief identique dans la zone actuelle ; continuité au-delà |
| 4 | **graines par (système, morceau)** ; fin du RNG global | 2-3 | moyen | 2 processus **+ ordre de génération inverse** |
| 5 | **couche sol streamée** (HeightMapShape3D, collision locale), headless ET rendu, avec ET sans fils | 7-11 | **élevé** | 200 rotations sans fuite ; pic d'image < 33 ms |
| 6 | **lieux comme unités** chargées / déchargées | 6-10 | **élevé** (village 3 s, PNJ 8,6 s, tertre 7,4 s aujourd'hui) | entrée / sortie sans pic > 33 ms ; nœuds stables |
| 7 | **activation unifiée par joueurs** (remplace les 3 gels) | 2-4 | moyen | 4 joueurs dispersés (2 instances au minimum) |
| 8 | **coop par pertinence** | 4-6 | élevé | 2 PC, 4 joueurs dispersés |
| 9 | horizon et carte du monde | 2-3 | faible | |
| 10 | biomes + navigation minimale (graphe de routes) | 3-5 | moyen | |
| ∥ | déchargement complet / sortie propre (HR-013) | 2-4 | moyen | hors chemin critique, avant publication |
| ∞ | origine flottante (monde infini) | 6-12 | élevé | indispensable avant ~4 km du centre |

**Chemin critique : 1 → 3 → 4 → 5 → 6 → 8. Total 1 km² continu : 28-47 j-agent + 2-3 semaines de validations. Infini : + 6-12 j-agent.**
Le contenu nécessaire pour remplir 1 km² (lieux, quêtes, PNJ, décors) **n'est pas compté.**

## 4. Pièges Godot identifiés

- `ResourceLoader.load_threaded_*` avec thread_model=1 et FilVerrou : fils sérialisés en headless, 10 minidumps dans
  WorkerThreadPool → un **mode sans fil** doit rester fonctionnel et testé.
- Jolt : ne créer, détruire ni désactiver des corps **dans un rappel physique** (cf. E2 ObjetVivant, garde_mort_repulsion) ; échelles
  non uniformes refusées sur les PhysicalBone (liste blanche E2).
- Préchauffage des shaders **par type de lieu** (53-60 compilations de pipelines par mesure) ; préparation des caches coûteux
  (textures dessinées au premier appel, cf. E5) au chargement du morceau, pas au premier usage.
- `node_added` global et balayages d'arbre : coûts proportionnels au monde chargé.
- 259 `connect` / 11 `disconnect` : chaque morceau libéré doit couper ses connexions.
- ~900 `static var` : à ranger par morceau ou remettre à zéro centralement.
- Caches statiques indexés par id d'instance (cf. fuite CasseObjets E4) : à borner ou à lier faiblement, sinon le streaming fuira.

## 5. Ce qui est réutilisable

Faune « en bulle » ; gel_distance.gd (hystérésis 120 / 110 m, testé en coop par le lot N) ; sauvegarde atomique avec rotation
(S + S2) ; chargement étalé (`_souffle()`) et monde léger ; camera.far 90 m ; outil de session longue fiable (diagnostic par
inventaire, `--seules`).

## 6. Verdict et conditions

### Agrandir la carte tel quel : **NO GO**
Mémoire statique en ÉCHEC et inexpliquée ; test 2 PC et tests réseau au calme non faits ; prérequis P-1 à P-6 absents ; P1 structurels
ouverts ; aucun banc opposable.

### Fondations, étapes 0 à 2 : **GO CONDITIONNEL**
Autorisé : étapes 0, 1 et 2, qui ne changent pas ce que voit le joueur et se prouvent par empreintes et captures identiques sur
2 processus. Pendant ces étapes : aucune borne en dur ni `static var` d'état de partie nouvelle ; tests ciblés après chaque étape.

**À lever toutes avant l'étape 3 et les suivantes :**
1. comprendre la croissance de la mémoire statique (piste `corps_butin`, essai sans `--test-butin`, profil natif) et la corriger ou la
   démontrer bornée ; mesurer la mémoire privée engagée du processus au lieu du working set ;
2. 2e session de 8 h, autre graine, verte sur tous les critères ;
3. tests réseau au calme (banc_reseau, monde_vivant, integration2, avatars contre 6fe6c391 ; `test_tout_reseau.sh` sur la tête), puis
   test à 2 PC avec l'utilisateur ;
4. isolation des tests (fichier de sauvegarde par processus, `options.cfg` de test), puis suite STRICT=1 complète sur la tête ;
5. test_vie vert ; coups d'arme régénérés par la chaîne de capture et montrés à l'utilisateur ;
6. décision DA sur le relief (P-4).
Avant l'étape 5 en plus : protocole de banc opposable (mode `--banc` de l'exe, référence mesurée).

## 7. Limites
Aucune mesure à l'échelle réelle n'est possible sans agrandir (interdit) ; les coûts en j-agent sont des estimations du contre-audit,
déjà corrigées une fois à la hausse (19-31 → 28-47) ; la cible moteur de 5 km² n'est pas chiffrée au-delà de l'origine flottante.

## 8. Risques résiduels et recommandations
- Risques : sous-estimation du chemin critique (les étapes 5 et 6 sont « élevées ») ; coop par pertinence jamais testée en réel ;
  contenu à produire non estimé ; croissance mémoire multipliée par la taille.
- Recommandation : lever les conditions 1 à 4 du §6 en parallèle des étapes 0 à 2, puis faire décider la DA du relief avant l'étape 3.
