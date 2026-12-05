# ARCHITECTURE_REVIEW — architecture et qualité du code (rapport final, 2026-12-05)

Tête `f12de1b3`. Sources : `technical_audit/brouillons/A_architecture.md` (constats A-01..A-29, base 6fe6c391), `A_registre.csv`,
`technical_audit/contradictoire/ARCHI_GENERATION.md`, `git diff 6fe6c391..f12de1b3 -- scripts`. Brouillon :
`technical_audit/brouillons/rapports/ARCHITECTURE_REVIEW.md`.

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | §1 : 742 entrées de registre ; 452 scripts en métriques et graphe ; corps lu pour ~80 fichiers |
| problèmes par criticité | P1 architecture ouverts : HR-024, 025, 026, 027, 029 (+ HR-028 partiel) ; P2 : 3 gels concurrents, invariant « libéré = mort », empreinte globale, état statique, A-07, A-12, A-15, A-17, A-19 |
| corrigés | aucun problème d'architecture n'a été corrigé ; HR-028 partiel (compteur monotone) |
| non résolus | tous ceux ci-dessus |
| fichiers modifiés | 76 fichiers de `scripts/` (FIXES_CHANGELOG.md §1) ; aucun changement de forme |
| tests | sans objet pour l'architecture, hors empreinte md5 du monde (lot L) |
| performances avant / après | sans objet |
| limites, risques, recommandations | §1, §6, §7 |

## 1. Périmètre analysé

| ensemble | fichiers | lignes | profondeur |
|---|---|---|---|
| scripts/*.gd | 452 | 181 425 (base) | 100 % : métriques, en-têtes, graphe, atteignabilité ; corps lu pour ~60 fichiers (phase 1) + ~20 (lots E) |
| shaders | 133 | — | registre |
| outils/*.gd (773) et *.sh (86) | recensés par famille | — | non lus un par un |
| registre `A_registre.csv` | 742 lignes | | 444 scripts, 107 shaders spatial, 92 outils, 48 ressources, 13 shaders non typés, 12 scènes, 8 autoloads, 7 canvas_item, 4 particles, 1 sky, 1 config, 5 exclus ; **32 non atteignables** |

Limite : l'essentiel du code n'a été lu qu'au niveau métrique et graphe.

## 2. Forme actuelle

- Une seule scène de jeu (`scenes/foret_test.tscn` = un Node3D + monde.gd). Tout le monde est généré par code dans `monde._ready()`
  (monde.gd:104-289, ≈ 40 étapes) : terrain 16 morceaux + trimesh, 1 500 sapins, 900 buissons, 160 rochers, village et intérieurs,
  eau, PNJ, crypte, grotte, props. Le lot E5 y a ajouté deux préparations (menu et carte ; matériaux du bouclier et du sang).
- Le monde ne se décharge pas : le retour au titre relance le PROCESSUS (`Jeu.relancer`).
- 18 autoloads, dont 10 EOS chargés même hors ligne.
- État global : 859 `static var` à la base, **898 lignes `static var` dans `scripts/` aujourd'hui** (889 au brouillon).
- monde.gd : 2 696 lignes à la base, **2 876 aujourd'hui** (2 835 au brouillon).
- Taille du monde en dur dans ≥ 25 endroits, GDScript ET shaders (TAILLE 240 / CASES 120 / MORCEAU 30, monde.gd:11-13 ;
  carte_monde.gd:42, tertre.gd:1009).
- RNG global graine 1234, ordre de consommation imposé (monde.gd:116).
- Ids d'ennemis = rang de création (monde.gd:1323, 1343) ; compteur rendu monotone (lot D), l'id reste un rang.
- « Un seul joueur » structurant : 84 `.joueur =`, gel du monde quand l'HÔTE descend (monde.gd:1208).
- draugr.gd (1 662 l.) duplique EnnemiBase (~43 blocs).
- Balayages d'arbre entier : arrêt du temps ×5, `_geler_exterieur` (~18-19 k nœuds), exclusions de rayons (atténué par le cache R).
- Options d'essai : 233 appels `OS.get_cmdline_user_args()` dans 137 fichiers, ~500 lignes d'outillage dans monde.gd.
- 133 `_process` + 29 `_physics_process` ; 259 `connect` pour 11 `disconnect`.
- Concurrence : thread_model=1 (project.godot:69), fils sérialisés en headless (fil_verrou.gd:24), 10 minidumps dans WorkerThreadPool.
- **Pas de navigation** : 0 nœud Navigation*, 0 AStar ; les villageois se déplacent par règles locales et chaînes de points fixes.
  Le lot E7 a dû ajouter une chaîne pont → escalier à la main (`Vie._route_haute_rue`) et n'a pas suffi (test_vie) : c'est le
  symptôme local du manque de graphe de routes.

## 3. Ce que l'audit a changé

| ajout | effet positif | dette |
|---|---|---|
| bornes.gd (J) | anneaux centralisés | ne couvre pas la taille du monde |
| combat/exclusions_groupes.gd (R) | cache des exclusions | pas de calque « acteurs » ; invalidation par convention ; O(N_monde) à la reconstruction (l.84) |
| gel_distance.gd (G) | gel fonctionnel, testé en coop (N) | **3 mécanismes de gel concurrents** ; lié à l'hôte (l.38) |
| monde_leger.gd (L) | tests −52 % | 2e forme du monde à maintenir |
| invariant « libéré = mort » (D, monde.gd:1380-1393, 1749-1756) | purge des dépouilles | incompatible avec tout déchargement ; déjà défait par tertre.gd:1027, grotte_jeu.gd:734 |
| empreinte md5 globale (L) | garde de non-régression | cassera dès la 1re graine par morceau |
| sauvegardes.gd (S, S2), butin.gd (D, C2) | robustesse | fichiers plus complexes |
| statuts.gd, liquides.gd (E1) | types respectés (méthode vs propriété, vie numérique) | — |
| objet_vivant.gd (E2) | casse hors du rappel physique, sur le modèle de Cassable | appels différés supplémentaires |
| casse_objets.gd (E4) | cache borné par lien faible | — |
| préparations dans monde._ready (E5) | plus de saccade en jeu | monde._ready encore plus chargé (+~1,8 s) |
| interieur.gd (E3) | porte ouvrable de l'intérieur | — |
| vie.gd `_route_haute_rue` (E7) | 2 civils de plus rentrent | chemin codé en dur pour une rue précise : à remplacer par un graphe |

Constat net : l'audit a **corrigé des défauts** sans **changer la forme** du programme. Il a ajouté de l'état global et des
mécanismes parallèles au lieu d'en retirer. Aucune des 10 refactorisations de A §5 n'a été commencée.

## 4. Points forts réels

Typage statique quasi systématique (38 868 déclarations typées / 151 non typées) ; en-têtes datés qui expliquent les « pourquoi » ;
zéro TODO/FIXME ; aucun cycle de preload ; sauvegarde atomique avec relecture ; sous-systèmes récents mieux composés (combat,
ZoneBiome.graine, EnnemiBase) ; faune « en bulle » autour des joueurs (plafond 9, gel > 90 m). Les lots E ont trouvé des défauts de
TYPE réels (E1) que le typage n'a pas attrapés parce qu'ils passaient par `get()` : l'accès dynamique est un point faible.

## 5. Points faibles

14 fichiers > 1 500 lignes, 28 fonctions > 150 lignes ; 195 blocs de 10 lignes dupliqués ; versions empilées actives (sang / sang_v3…) ;
~4 500 lignes non atteignables et ~62 fonctions mortes candidates (ménage autorisé seulement s'il est prouvé) ; outillage mêlé au code
de jeu ; accès dynamiques `get("…")` sur des types hétérogènes (cause de NEW-E1 et NEW-E1b).

## 6. Recommandations (ordre)

Les 10 refactorisations de A §5, dans l'ordre de la feuille de route (WORLD_EXPANSION_READINESS.md) :
1. source unique de l'étendue et des lieux ; 2. ensemble de morts explicite + ids de données ; 3. relief pur
`HauteurMonde.hauteur(x, z)` statique et sans état ; 4. graines par (système, morceau) ; 5. producteurs par zone extraits de
monde._ready ; 6. gestionnaire de morceaux ; 7. activation unifiée par joueurs (remplace les 3 gels) ; 8. registres au lieu de balayages,
calque « acteurs » ; 9. remise à zéro centralisée de l'état statique ; 10. interface typée `Monde`.
Ajout de ce rapport : un **graphe de routes du village** (ou AStar) avant de multiplier les villages, qui remplacerait `_via` et
`_route_haute_rue`.

À ne pas faire : réécrire monde.gd d'un bloc ; découper les gros fichiers stables hors chemin ; repasser thread_model à 2 sans résoudre
la course de RID ; unifier draugr dans EnnemiBase d'un coup.

## 7. Limites et risques
- Jugements de qualité locale fondés sur ~80 fichiers lus.
- Risque : chaque lot de correction ajoute de l'état statique et des lignes dans monde.gd ; sans la refactorisation 9 (remise à zéro
  centrale), le streaming héritera de ~900 variables globales.

## 8. Notes
Qualité du code **58/100** ; Architecture **41/100** (argumentation : AUDIT_REPORT.md §5).
