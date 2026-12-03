# Lot F — concurrence des fils de construction, états bloqués du joueur

Branche `audit/lot_F_fils_etats` (worktree `nordique_lotF`), partie de `audit/avant_carte_1203` (cfa21d09). Aucune fonctionnalité ajoutée,
aucun changement de direction artistique. Constats d'origine : `brouillons/B_stabilite.md` (W1, W2, W3, C1-C4, C10, W5, W6, B-08).

## Constats vérifiés et corrections

| Constat | Vérifié dans le code | Correction | Commit |
|---|---|---|---|
| W1 (P0) `_coll_fil` partagé fil des intérieurs / fil principal | **vrai** : `construire_interieur_maintenant` (fil principal) remet `_coll_fil = []` et y ajoute pendant que `_fil_paresseux` / `_construire_interieurs` (WorkerThreadPool) font de même ; seul garde : `ip == _ip_p` | deux tampons `_coll_principal` / `_coll_tache`, choisis par `FilVerrou.en_construction()` exactement comme les lots `_lots` déjà séparés (propriété `_coll_fil` : aucun appelant modifié) | 2a6ccaec |
| W2 (P0 probable) `GrotteDecor.refus_neige` écrit par plusieurs fils | **vrai** : 9 écritures sans verrou (congere, plan_neige) depuis l'extérieur de la grotte et la grotte lancée d'avance, qui se chevauchent | compteur `_compter_refus()` sous Mutex | 28d093a3 |
| Inventaire des autres données partagées (13 lancements de fils, ~25 Mutex) | `CrypteDecor._shader_brillant`, `CrypteDecor._tex_ombre` (créations paresseuses statiques, décors de crypte/grotte bâtis dans plusieurs fils) ; `Interieurs._atlas/_halo/_rai`, `Interieurs._mods` (intérieur A en fil + B sur le fil principal) | créations sous verrou, prises par `FilVerrou.verrouiller` (vide la file du serveur de rendu sur le fil principal : pas d'interblocage) | 28d093a3 |
| | Sains (déjà verrouillés ou mono-fil) : `EnnemisNordiques` (`_mx`/`_bm`), `CrypteDecor._modeles/_cache_modeles/_parties_pilier/stats_maison`, `GrotteDecor._objets_lus`, `Palette` (cache lu sous verrou, écrit sur le fil principal), `CasseObjets` (`_verrou`), `village._faits` (`_mutex`), `_lots`/caches du village (séparés) | — | — |
| W3 (P1) partie sauvée dans la grotte : 2 constructions, tâche jamais attendue | **vrai** : `obtenir()` ne regardait que `_tache`, pas `_pre_tache` (prelancer) | `obtenir()` reprend `_pre_tache` (`_lancer_fil`) ; `_exit_tree` attend et libère `_pre_g` | (W3) |
| C1 (P1) canalisation / télékinésie / lévitation continuent mort ou en dialogue | **vrai** (`tout_lacher` n'était appelé nulle part) | `MainSort._hors_jeu()` en tête de `avancer` : mort ou `en_dialogue` (dialogue, sommeil, à terre, fenêtre coop) -> boutons oubliés, incantations coupées sans lancer, `tk.tout_lacher()` + `esprit.tout_lacher()` au passage | (C1-C3) |
| C2 (P1) coup lourd chargé déclenché par `attaque_tenue = false` forcé | **vrai** | en `CHARGE_LOURDE`, `not _peut_agir()` -> charge annulée (REPOS) ; `_resoudre_impact` : rien si `joueur.mort` | (C1-C3) |
| C3 (P1) arc : `_tenu()` faux -> `_tirer()` | **vrai** | `_lacher_force()` : mort, dialogue, ou souris rendue (menu) -> `_annuler()` (flèche gardée), `tenu_force` oublié | (C1-C3) |
| C10 (P3) `telekinesie.gd:431` affectation typée avant validité | **vrai**, et sur le chemin de `tout_lacher` | lecture en Variant d'abord | (C1-C3) |
| C4 (P1) arrêt du temps : `var n: Node = e["n"]` avant `is_instance_valid` | **vrai** (l. 457 et 472) | lecture en Variant + `continue` ; `_figer_nouveau` / `_figer_particules_nees` non typés (appels différés sur un nœud libéré) | (C4) |
| W5 (P1) dragon + fuite sous terre | **vrai** (distance horizontale seule) | `_cible_perdue()` = mort ou joueur > 12 m sous le terrain (`hauteur_sol`) : TOURNOIE / pas de PIQUE / redécolle s'il est posé | (W5) |
| W6 (P1) cible = avatar libéré | **vrai** : test de validité seulement après `en_ligne()` | en tête de `CombatCoop.maj_cible`, avant `en_ligne()` : cible libérée -> joueur local | (W5, W6) |
| B-08 | non corrigé (consigne) | voir plus bas | — |

## B-08 (documenté seulement)
- `Jeu.quitter()` en exe : `OS.kill(own pid)` après `CachePersos.ecrire_en_attente()`. Conséquence vue en lisant ce lot : **aucun `_exit_tree`
  ne tourne en exe**, donc ni `Monde._suivre_autosauvegarde(true)` (attente d'une autosauvegarde en fil), ni les attentes de tâches des
  fils de construction (`GrotteAcces._exit_tree`, y compris la nouvelle attente de `_pre_tache`, `Tertre`, `Village`). Les corrections de
  sortie de ce lot (W3) ne servent donc qu'en debug / tests ; en exe, une écriture d'autosauvegarde en cours au moment du kill peut être
  coupée (l'écriture est atomique `.tmp` + renommage, donc pas de corruption, mais perte de la dernière autosauvegarde).
- F9 / Retour au titre : relance du processus (« recréer le monde dans le même processus fait planter Godot ») : non touché.

## Tests (sorties réelles, 2026-12-03, machine partagée avec d'autres agents)
Nouveaux tests, ajoutés à `outils/tous_les_tests.sh` :
- `test_etats_joueur` (C1-C4, C10), 43 vérifications : canalisation jet de flammes, télékinésie, coup lourd chargé, arc bandé, chacun coupé
  par la mort puis par un dialogue (rien ne part, aucun dégât ni mana après, rien ne reprend seul) ; arrêt du temps avec un draugr
  `queue_free` et un `free` pendant l'arrêt : le 3e repart et bouge.
- `test_dragon_sous_terre` (W5), 8 vérifications.
- `test_fils_construction` (W1-W3) : W3 puis N tours (intérieur A dans le fil paresseux, B sur le fil principal, grottes en fil) ;
  suite : `--tours=8 --grottes=1`.

Passe AVANT (scripts remis à cfa21d09, nouveaux tests gardés) puis APRÈS, `tous_les_tests.sh` test par test :

| Test | Avant | Après |
|---|---|---|
| test_etats_joueur | ÉCHEC (erreur d'analyse du test lui-même, corrigée ensuite : `:=` sur une propriété non typée) | OK, 0/43 |
| test_dragon_sous_terre | **ÉCHEC 4/8** : états vus pendant la fuite PIQUE → ATTERRIT → AU_SOL, encore PIQUE 15 s après, ne redécolle pas | OK 0/8 |
| test_fils_construction | **ÉCHEC W3** (2/3 : `obtenir()` rebâtit, `_pre_tache` orpheline) ; tours identiques en headless (constructions sérialisées) ; délai dépassé au 6e tour (2 grottes) | OK 0/8, 8 tours identiques, 427 s |
| test_dragon, test_arret_temps, test_arc_joueur, test_magie, test_deux_mains, test_crypte_mort, test_grotte | OK | OK |
| test_sorts_esprit | ÉCHEC (« chaise projetée au relâchement 4.0 m/s », préexistant, hors lot) | OK (aléa de l'ancien code ou de la machine) |
| test_telekinesie | OK (213 s) | délai 240 s dépassé (machine chargée) ; relancé `TEMPS_MAX=900` : OK 0/86 (123 s) |
| test_dragon_monde, test_grotte_acces, test_grotte_jeu, test_interieurs | délai dépassé (240/900 s, charge machine) | dragon_monde OK ; les 3 autres relancés `TEMPS_MAX=900` : OK (143 s, 114 s, 879 s) |

Avec fenêtre hors écran (`godot_slot.sh`, **vrais fils**, WorkerThreadPool), code APRÈS :
`test_fils_construction --tours=12 --grottes=2` : « fils réels : true », W3 OK, 12 tours, collisions A 5/5 et B 5/5, grottes
(2153 nœuds, 418 formes, 959 maillages) identiques à chaque tour, 0 écart, 415 s ; tampons principal/fil vides après. (Premier essai :
« village prêt » en échec, l'attente de 10 s était trop courte avec une fenêtre ; allongée, le reste était déjà vert.) Pas de passe
« avant » avec fenêtre : la course W1 dépend de l'entrelacement (5 collisions par intérieur, fenêtre de quelques ms), un test vert sur
l'ancien code n'aurait rien prouvé ; la correction se justifie par la lecture du code.

## Limites restantes
- Pause solo (menus qui mettent l'arbre en pause) : les entrées tenues ne sont pas relâchées ; non traité (changement de comportement).
- `en_dialogue` couvre dialogue, sommeil, à terre et fenêtre coop ; un autre état bloquant sans ce drapeau ne relâcherait rien.
- W5 : seuil fixe 12 m sous le terrain ; sans `hauteur_sol` (scènes de test), pas de détection.
- B-08 : non corrigé (voir plus haut), les attentes de fin de ce lot ne tournent pas dans l'exe.
- Fuites RID / « Pages in use » à la sortie des tests : préexistantes, hors lot.
