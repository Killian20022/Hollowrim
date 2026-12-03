# Lot J — journaux, historiques et registres qui grossissent sans fin

Branche `audit/lot_J_journaux` (worktree `nordique_lotJ`), partie de `audit/avant_carte_1203` (065fddad).
Aucune fonctionnalité, aucun changement de gameplay ni de visuel : seules les structures internes sont bornées.

## Principe

- **Journaux** (lus seulement par les tests / le débogage) : anneau, les plus anciennes entrées retirées au-delà de `JOURNAL_MAX`.
  Tous les points d'écriture passent par une seule fonction `_noter` (`Bornes.noter`) ; le test vérifie dans les sources qu'aucun
  `journal.append(` direct ne subsiste dans les 8 fichiers bornés.
- **Registres par id d'instance** : purge des objets libérés, amortie (repurge seulement quand le registre a doublé, `Bornes.seuil_suivant`).
- Avant chaque borne, vérification de **qui lit** la structure (grep scripts + outils).

## Corrections

| HR | Structure | Avant | Après | Lecteurs vérifiés |
|---|---|---|---|---|
| HR-053 (C-03) | `Palette.materiaux` (scripts/palette.gd) | tableau FORT, jamais vidé hors fermeture : chaque matériau de PNJ/ennemi libéré restait en vie (RID + uniformes) | `_refs: Array[WeakRef]` + rang croissant (`_series`), purge amortie (seuil 4096, ×2), API `rang()`, `materiaux_depuis(rang)`, `nb_materiaux()` | cycle.gd `_exclure_neige` (passé à `rang()` : un indice ne suffit plus après purge), cache_persos.gd, `regler_ps1`, test_persos_base (→ `nb_materiaux()`). Aucun matériau passé par RID au RenderingServer (grep) : la référence forte ne protégeait rien d'utile |
| HR-054 (C-04) | `Elements.journal` | append à chaque réaction/combo | anneau 200 | outils/test_magie.gd (`_reaction` après `clear()`) |
| HR-055 (C-05) | `ReseauSol.journal`, `ReseauProjectiles.journal`, `PvpCoop.journal` | vidés seulement par `reinitialiser()` (appelé par aucun script du jeu) | anneau 512 chacun | test_projectiles, test_neige_pred (stats), test_lieux |
| HR-055 (même famille, trouvé) | `ReseauProjectiles._vivants` (id réseau -> projectile) | seule la fin d'une flèche ENNEMIE retirait l'entrée : flèches du joueur, sorts, tirs manqués restaient (nœud libéré gardé en clé de session) | purge amortie des projectiles libérés (une flèche plantée encore dans la scène est gardée) | `_sur_fin` seulement |
| HR-055 (même famille, trouvé) | `LanceurSorts.journal` (le lanceur du joueur vit toute la session ; une entrée par coup de sort, rayons continus compris) | sans borne | anneau 1000 | test_magie, test_rayon_noir, test_sorts_charges (tous font `clear()` avant ; 1000 > un test) |
| idem | `RagdollEsprit.journal`, `RagdollJoueur.journal`, `PvpVictime.journal` (un par joueur / esprit) | sans borne | anneau 256 | test_ragdoll_esprit, test_releve_sol, test_degats_ragdoll, test_ragdoll_joueurs (`back()`) |
| HR-101 (C-09) | `PixelFxV4._dernier` (anti-rafale foudre) | une entrée par corps foudroyé, à vie | `_en_rafale()` : purge des entrées échues (> 0,3 s) ou de corps libérés au doublement | interne |
| HR-101 | `FoudreV2._os_cache` (id de squelette) | à vie | purge `is_instance_id_valid` au doublement (seuil 64) | interne |
| HR-101 | `LanceurSorts.derniers_coups` (id de cible) | à vie (lanceur du joueur) | purge des cibles libérées au doublement (seuil 64) | `bonus_apres_sort` |
| HR-101 | `SurfaceCorps._cache` | clé = FORME de pièce (pas un id d'instance : la description C-09 était inexacte) → borné par le contenu, SAUF formes uniques (morceaux tranchés/démembrés) | plafond 512 formes, la plus ancienne oubliée (relue si elle resservait) | interne |
| E-11 (partiel) | `ButinTables.pilles` exporté | la marque « pillé » des sacs lâchés `lache:*` vidés restait dans chaque sauvegarde (clé unique par lâcher) | non exportée si le sac n'a plus de `restes` (rien ne le repose : `Butin.restaurer` ne lit que `restes`/`corps`) ; anciennes sauvegardes nettoyées à la sauvegarde suivante, lecture inchangée | butin.gd, butin_tables.gd |

Nouveau : `scripts/bornes.gd` (`class_name Bornes` : `noter`, `purger_ids`, `purger_valeurs`, `seuil_suivant`).

## Fichiers d'autres lots touchés (changement minimal, fusion par Max)

- `scripts/butin_tables.gd` (lot C) : 3 lignes dans `exporter()` (filtre `lache:*` sans reste).
- Aucun autre fichier de S, F, C, T modifié hors `outils/tous_les_tests.sh` (une ligne ajoutée, lot T) et `outils/test_persos_base.gd`
  (`Palette.materiaux.size()` → `Palette.nb_materiaux()`).

## Non traité (et pourquoi)

- `CombatCoop.journal` (combat_coop.gd:32, lot F) : à borner APRÈS F, même patron (`_noter` + `JOURNAL_MAX := 512`).
- Appel de `reinitialiser()` des journaux réseau à l'arrivée/départ d'une session : dans reseau.gd (lot C) et `reinitialiser()` remet
  aussi à zéro des états (dédoublonnage, pièges) ; inutile pour la mémoire une fois les anneaux posés.
- `ReseauProjectiles._pieges` (ident -> nœud) : borné par les mécanismes existants aujourd'hui ; avec le streaming il faudra retirer les
  pièges des morceaux déchargés (un nœud libéré lu dans `var n: Node = _pieges.get(id)` lèverait une erreur) → à faire avec le lot de streaming.
- E-11 reste : `ObjetsVivants.etats` (ids orphelins), `quetes.vus`, `crime.morts/voles`, `pilles` des contenants à 1 km² : fichiers des lots
  C / SV2, et purger un id « inconnu » n'est démontrablement sûr qu'avec des ids stables (E-07) et un streaming qui sait quels morceaux
  existent — sinon on effacerait l'état d'un morceau simplement non chargé. Laissé à SV2.
- `CasseObjets._fers`, `ObjetsQuat._mats_objet` : indexés par MATÉRIAU source partagé (fabriques), bornés par le contenu.
- Journaux à instance déjà bornés avant ce lot : MainSort 400, SortsEsprit 300, Telekinesie 200, ArretTemps 200, CorpsCoupsTps 256 ;
  `Instanciation.journal` / `CrypteDecor.journal` actifs seulement en mode outil ; `FoudreV2.journal` = un seul dictionnaire écrasé.

## Tests (réellement exécutés le 2026-12-03, après la libération du banc `/tmp/banc_libre`, headless, un Godot à la fois)

Nouveau : `outils/test_journaux_bornes.gd` (ajouté à `tous_les_tests.sh`) — **OK, 41/41, 51 s, aucune ligne ERROR/SCRIPT ERROR**
(journal : captures/tests/test_journaux_bornes.log). Il vérifie :
- garde statique : aucun `journal.append(` direct dans les 8 fichiers bornés ;
- 8 journaux remplis à 3 × leur borne par leur vrai point d'entrée : taille = borne, les plus récentes gardées dans l'ordre ;
- `Elements` : 200 000 réactions simulées (≈ 8 h de combat magique) → 200 entrées, **MEMORY_STATIC +0 Ko** ;
- `Palette` : 12 000 matériaux éphémères → registre de 3 812 entrées, 0 vivant gardé ; 50 matériaux tenus retrouvés par rang après
  9 000 autres + purge ; bascule PS1 appliquée puis rétablie ;
- `ReseauProjectiles._vivants` : 5 000 projectiles libérés → 110 entrées, les 10 vivants gardés ;
- `PixelFxV4._dernier` : 20 000 corps (vrais ids) → 80 entrées, anti-rafale 0,3 s inchangé ;
- `FoudreV2._os_cache` : 1 000 squelettes libérés → 55 ; `Bornes.purger_ids` ; `SurfaceCorps._cache` : 1 500 formes → 512 ;
- sauvegarde : sac lâché vidé non exporté, sac plein et coffre gardés ; aller-retour exporter/importer cohérent.
  (Première version du test : ids inventés → « slot >= slot_max » de l'ObjectDB ; corrigé avec de vrais ids, la purge du jeu ne voit que des ids réels.)

Tests existants des systèmes touchés (après) : OK test_persos_base, test_magie, test_gestes_magie, test_articulations_magie,
test_effets_magie, test_sons_magie, test_rayon_noir, test_sorts_charges, test_ragdoll_esprit, test_degats_ragdoll, test_impact_corps,
test_butin, test_butin_corps, test_mode_butin, test_fenetre_butin, test_lacher, test_cycle_midi, test_impacts_lances.
- test_butin_l2 : ÉCHEC par délai (240 s) — identique AVANT (worktree d'audit, même délai, n'atteint même pas les vérifications) ;
  relancé avec TEMPS_MAX=700 : **OK, ECHECS : 0, 680 s**. Lenteur préexistante, pas une régression.
- Réseau (`test_tout_reseau.sh`) : OK test_projectiles (390 s), OK test_lieux (250 s). test_combat_coop et test_integration6 : ÉCHEC
  « 2 joueurs en ligne » (connexion jamais établie, `SCRIPT ERROR: Invalid access of index '1' on Array[int]`) — **identique AVANT**
  (test_combat_coop relancé sur le worktree d'audit non modifié : même échec, mêmes lignes) ; environnement (addon EOS absent des
  worktrees ?), à traiter hors lot J.

Non exécutés (et pourquoi) :
- cycle C §5.1 ×12 : le script `outils/audit_memoire_cycles.gd` n'existe pas encore (proposé par C) ; remplacé ici par le test direct
  de chaque structure. À lancer quand il existera (critère : `Palette.nb_materiaux()` stable après le cycle 2).
- session_longue 1 h (pente MEMORY_STATIC < 5 Mo/h) : non lancée (1 h de machine, banc partagé) — à faire par Max à la fusion.
- test_tout_reseau.sh complet : non lancé (lancements parallèles à 2-4 Godot ; seuls les sous-tests concernés l'ont été).
