# Audit contradictoire : stabilité, fils, coop (lots F, C, G, D)

Relecteur indépendant, lecture seule, aucun Godot lancé. Base : `git diff 6fe6c391..9d994dc5 -- scripts/` (branche `audit/avant_carte_1203`).
Numéros de ligne : état 9d994dc5. Certitude : **certain** (preuve par le code), **probable**, **à vérifier** (test décrit).

## Synthèse

| # | Prio | Lots | Constat | Certitude |
|---|---|---|---|---|
| 1 | **P1** | G × C | Pendant la reconnexion, l'invité gèle ses propres draugrs (ils ne sont plus des marionnettes). Une fois reconnecté, ils restent gelés à vie : statues qui glissent | certain (code) ; à confirmer par test |
| 2 | P2 | C | Vente coop : les objets réservés sont perdus si l'hôte tombe et que la reconnexion est abandonnée | certain |
| 3 | P2 | C | Le renvoi des transactions marchandes est perdu après un essai de reconnexion à moitié réussi | probable |
| 4 | P2 | C | Une demande « premier arrivé » perdue à la coupure n'est jamais relancée : objet de décor et pièces d'un corps bloqués | certain |
| 5 | P2 | C | Invité orphelin : les quêtes sont jouées localement, d'où une récompense en double après la reconnexion (limite documentée, mais c'est une duplication) | certain |
| 6 | P2 | D × C | Les clés `corps:<ident>` sont réutilisées (faune repeuplée, gardiens réapparus). Le retrait D les marque prises : les corps suivants ne peuvent plus être fouillés en coop | probable |
| 7 | P3 | D × C | L'invité orphelin entretient bien les dépouilles. Le commit de fusion affirme le contraire | certain |
| 8 | P3 | G × F | Un draugr dégelé par la distance pendant un arrêt du temps échappe à l'arrêt | certain |
| 9 | P3 | L × D | Monde léger : `_geler_exterieur` déréférence `tertre.crypte` sans garde | certain |
| 10 | P3 | F | Coop : ouvrir un menu lâche la télékinésie et coupe les sorts. Le solo, lui, se met en pause | certain (changement de comportement) |
| 11 | P3 | F | `Interieurs._modules()` : verrou à double vérification, lecture hors verrou | probable, bénin |
| 12 | note | préexistant | Un hôte sous terre gèle toute la surface, y compris autour des invités | à vérifier |
| — | — | tous | Affirmations non prouvées par un test (voir la fin) | — |

---

## 1. P1 — Gel par distance chez l'invité orphelin : marionnettes gelées à jamais (G × C)

**Chaîne (certain, par le code) :**
1. L'hôte est perdu. `Reseau._serveur_perdu` lance `deconnecter()` (`reseau.gd:91-100`) : `_en_ligne = false` et `_hote = true`.
2. `CombatCoop._process` (`combat_coop.gd:499-505`) voit changer `en_ligne` ou `hote`. Il pose `marionnette = en_ligne and not hote`, donc **faux**, sur tous les ennemis de l'invité.
3. Resilience ne coupe que `set_physics_process(false)` (`resilience.gd:395-399`). `process_mode` reste INHERIT.
4. `GelDistance` existe aussi chez l'invité : il est créé sans condition (`monde.gd:1423`), et `passe()` n'a aucune garde coop (`gel_distance.gd:38-59`).
5. Hors ligne, `ReseauMondeVivant.distance_joueurs` ne compte que le joueur local (`reseau_monde_vivant.gd:77`).
6. Tout draugr calme du dehors à plus de 120 m de l'invité remplit alors `_gelable` (`gel_distance.gd:61`) : `geler()` passe `process_mode` à DISABLED, `visible = false` et `_gele = true`.
7. L'orphelin dure au moins 2 s (`pause_essais`) et jusqu'à environ 30 s, soit au moins 8 passes.
8. La reconnexion réussit : `marionnette` repasse à vrai. Mais `passe()` fait `continue` sur les marionnettes **avant** de traiter la méta `gel_distance` (`gel_distance.gd:46-48`). Le dégel par distance n'arrive donc jamais.
9. Rien d'autre ne dégèle ces draugrs. Dans `recevoir_coup`, une marionnette renvoie avant `degeler()` (`draugr.gd:1346-1348`). `CombatCoop._appliquer` remet `visible` mais pas `process_mode` (`combat_coop.gd:331`). Seule la mort (`_mourir`, `draugr.gd:1478`) les dégèle.

**Effet :** chez l'invité, le draugr se déplace (sa position est imposée par la réplication) mais reste figé dans une pose fixe. Animation, modificateurs de squelette et pieds au sol sont tous coupés. Cela dure jusqu'à sa mort, pour tous les draugrs du dehors éloignés au moment de la coupure. Avec la carte de 1 à 5 km², cela touche presque tous les draugrs.

**Contredit :** LOT_G.md §Coop, « Les marionnettes de l'invité ne sont jamais touchées ».

**Test proposé :** `test_resilience` (scénario `reconnexion`, ENet). Placer un draugr calme à 150 m de l'invité. Couper l'hôte 3 s, puis reconnecter. Vérifier chez l'invité que `marionnette == true`, `est_gele() == false` et `process_mode != DISABLED` 2 s après `reconnexion_reussie`.

**Pistes de correction :** dans `passe()`, ne rien faire si `ReseauLieux.coop_actif()` et que la machine n'a pas `autorite_locale()`. Et dégeler les draugrs méta `gel_distance` au lieu de les sauter quand ils sont devenus marionnettes.

## 2. P2 — Vente coop : objets réservés perdus (C, B-05)

**Code :**
- `marchand.gd:313-332` : `vendre_coop` retire les `k` objets du sac **avant** la demande.
- `apport_personnage.gd:111` : à `hote_perdu`, le personnage est sauvegardé tout de suite, donc **sans** les objets réservés.
- Si la reconnexion échoue (3 essais) ou si `auto_reconnexion` est faux, `_abandonner` est appelé (`resilience.gd:442-455`). Il émet `reconnexion_abandonnee`, et `MarchandCoop._sur_abandon` rend les objets **en mémoire**. Puis `Jeu.relancer()` relance le processus sans sauvegarder.

**Repro :** invité, vendre une pile au marchand, puis couper l'hôte avant la réponse. La reconnexion échoue, retour au titre, on recharge le personnage : les objets ont disparu, sans paiement. Avant le lot C, ils restaient dans le sac. **Certain.**

## 3. P2 — Renvoi marchand perdu après une confirmation ratée (C)

**Code :**
- `marchand_coop.gd:72-84` : `_a_renvoyer` n'est armé que par `hote_perdu`. `_sur_reconnexion` le remet à faux et renvoie les demandes dès `connexion_reussie`, qui est émis à la poignée de main (`reseau.gd:318`), **avant** la confirmation par ping de Resilience.
- Si cet essai échoue ensuite (pas de pong, `resilience.gd:420-439`), Resilience appelle `r.deconnecter()`, qui **ne réémet pas** `hote_perdu`. L'essai suivant réussit, mais `_a_renvoyer` est faux : aucun renvoi.
- La transaction reste dans `_demandes` et `_attente` pour toujours. Les objets réservés ne reviennent jamais, car il n'y a pas d'abandon.

**Probable.** **Test :** dans `test_duplication_coop`, ignorer le premier pong chez l'hôte. Vérifier `MarchandCoop.en_cours() == 0` et le sac de l'invité.

## 4. P2 — Demandes « premier arrivé » perdues à la coupure, jamais relancées (C)

À la coupure, `ReseauLieux._sur_hote_perdu` vide `_attente` (`reseau_lieux.gd:53-54`), mais les drapeaux posés par les appelants restent :
- **Objet de décor :** la méta `demande_reseau` reste (`objets_vivants.gd:~990`). Ensuite, `prendre()` renvoie faux d'emblée (`if o.has_meta("demande_reseau")`) : l'objet ne peut plus être pris tant que l'intérieur n'est pas reconstruit. Le rappel `annule` ne sert qu'aux pièces d'étal, et seulement en cas d'abandon.
- **Pièces d'un corps :** `or_demande = true` reste (`butin.gd:596-599`). `_verser` n'est plus jamais appelé et `_balayer_butins` exige `not or_demande`. Les pièces restent au sol, impossibles à ramasser.
- En mode orphelin, `reclamer` renvoie sans rien appeler (`reseau_lieux.gd:160-162`), ce qui laisse les mêmes drapeaux. Pour l'or, `or_demande` est posé avant l'appel : les pièces sont perdues pour toute la session.

**Repro :** invité, s'approcher des pièces d'un corps, couper l'hôte dans la même seconde, puis reconnecter : les pièces ne viennent plus. **Certain.**

**Correction :** remettre ces drapeaux à zéro sur `hote_perdu`, ou passer un `si_perdu` qui les efface.

## 5. P2 — Quêtes jouées localement par l'invité orphelin (C, N1/B-06)

- `QuetesCoop.invite()` (`quetes_coop.gd:31-33`) est faux pendant la reconnexion. `router` ne route donc plus rien et `signaler`, `avancer` et `_completer` tournent en local, récompense comprise.
- Après la reconnexion, l'instantané est appliqué avec `notifier = false` : l'état revient à celui de l'hôte.
- Quand l'étape est refaite (via l'hôte), la récompense est redonnée : **duplication** d'XP, de pièces et d'objets.

Le rapport LOT_C le liste comme limite (« non couverte »). Il contredit pourtant le principe B-06, « aucune autorité locale ». À traiter avant d'annoncer « duplications corrigées ». **Certain.**

## 6. P2 — Clés `corps:<ident>` réutilisées : corps impossibles à fouiller en coop (D × C)

**Code :**
- `ReseauCorps.diffuser_retrait` marque `corps:<id>` et `corps:<id>:or` dans `ReseauLieux._attribue` (`reseau_corps.gd:316-321`). Ces entrées ne sont jamais effacées : seul `vider()` le fait, à la sortie du monde.
- Les identifiants de la faune sont fixes et repris à chaque repeuplement (`faune.gd:296`, `"faune_%03d_%d"`). Les gardiens de la crypte et les bandits reprennent leur identifiant à la réapparition (`tertre.reinitialiser`, `grotte_jeu.reinitialiser`).
- Le corps du prochain loup qui porte le même identifiant a la même clé. `reclamer` côté hôte répond `deja_pris`, donc `perdre_fouille` : « Ce corps a déjà été fouillé ». C'est vrai **pour l'hôte aussi**. Chez l'invité, `_balayer_butins` vide le corps.

**Origine :** le défaut existait déjà pour les corps **fouillés**. Le lot D l'étend à tous les corps non fouillés qui ont été retirés, ce qui en fait le cas courant.

**Probable.** **Test :** en coop, tuer `faune_X_0`, attendre son retrait (180 s à plus de 60 m), forcer le repeuplement du territoire, tuer le nouveau, puis `fouiller()` : refusé.

**Correction :** au retrait ET à la fouille, oublier la clé dès qu'un nouveau corps de ce même identifiant est enregistré (`enregistrer_butin`). Ou ajouter un numéro de mort à la clé.

## 7. P3 — L'invité orphelin entretient les dépouilles (D × C), affirmation fausse

- `butin.gd:245` : la garde est `ReseauCorps.est_invite() or (ReseauLieux.coop_actif() and not ReseauCorps.est_hote())`.
- En mode orphelin, `est_invite()` est faux (hors ligne) et `est_hote()` est **vrai** (`deconnecter()` remet `_hote = true`). La garde laisse donc passer, et `entretenir_depouilles` tourne sur le monde miroir.
- Le message du commit 9d994dc5 dit le contraire : « retrait des dépouilles interdit aussi à l'invité orphelin ».
- L'effet reste limité. La fenêtre fait au plus ~30 s et `_hors_vue` repart de 0. Seul le plafond (plus de 30 dépouilles non garanties) peut retirer quelque chose, et donc libérer localement des ragdolls et effacer `ButinTables.restes`.
- **Correction :** utiliser `not Reseau.autorite_locale()`.

## 8. P3 — Gel par distance contre arrêt du temps (G × F)

- `_figer_noeud` saute les nœuds déjà DISABLED (`arret_temps.gd:277`), donc les draugrs gelés par la distance. Si le joueur s'en approche pendant l'arrêt, `GelDistance` les dégèle (`gel_distance.gd:53-55`).
- Ils ne sont pas dans `_gele` d'ArretTemps, donc `_reverifier` ne les refige pas. Le draugr bouge pendant l'arrêt du temps.
- Aucun blocage permanent : à la reprise, leur mode n'est pas restauré, puisqu'ils n'ont pas été enregistrés.
- **Test :** arrêt du temps, puis téléporter le joueur à 100 m d'un draugr gelé à 150 m. Il ne doit pas bouger pendant l'arrêt.

## 9. P3 — Monde léger : `_geler_exterieur` sans garde (L × D)

`monde.gd:1300` : `var dedans := [tertre, tertre.crypte, grotte_acces, grotte_acces.grotte, …]`. Avec `--monde=leger --construire=grotte` (donc sans tertre), entrer dans la grotte provoque une erreur de script (`null.crypte`) et l'extérieur n'est pas gelé. Même chose pour `grotte_acces.grotte` sans grotte. Seuls les tests sont touchés. **Certain.**

## 10. P3 — Coop : un menu ouvert lâche tout (F, C1)

`PauseCoop.demander_pause` pose `en_dialogue = true` en coop (`pause_coop.gd:46`). `MainSort._hors_jeu` (`main_sort.gd:~436`) appelle alors `tout_relacher` : la télékinésie et la lévitation lâchent l'objet, la canalisation est coupée. En solo, le même menu met l'arbre en pause, sans lâcher. Le comportement diffère donc entre solo et coop. Ce n'est pas mentionné dans LOT_F, qui ne parle que de la « pause solo non traitée ». À valider avec l'utilisateur.

## 11. P3 — `Interieurs._modules()` : lecture hors verrou

`interieurs.gd:315-316` : `if not _mods.is_empty(): return _mods` est lu sans verrou, alors qu'un autre fil fait `_mods = res`. L'affectation d'un Variant n'est pas atomique en GDScript. Fenêtre infime, sans doute bénigne. Le reste du lot F est sain : pas d'inversion d'ordre de verrous trouvée (`ObjetsTextures` et `CrypteTextures` ne prennent aucun verrou), pas de `return` sous verrou non relâché (`_modules` déverrouille bien sur l'erreur), pas d'`await` sous verrou.

## 12. Note (préexistant, hors diff) — Hôte sous terre en coop

`_geler_exterieur` (`monde.gd:1282-1314`) ne tient aucun compte de la coop. Un hôte qui entre dans la crypte fige **tout** le dehors, y compris les draugrs, les villageois et le dragon proches d'un invité resté dehors. `GelDistance` ne tourne alors plus du tout (`gel_distance.gd:39`). Ce n'est pas introduit aujourd'hui, mais cela invalide toute mesure « coop + gel ». **À vérifier :** test à deux instances, hôte dans la crypte, invité au cercle, `process_mode` des draugrs du cercle chez l'hôte.

## Points vérifiés sains (pas de constat)
- **D :** `_sur_sortie_ennemi` filtre `is_queued_for_deletion()` et l'appartenance de l'entrée. Les réinitialisations du tertre et de la grotte effacent l'entrée avant que `tree_exiting` ne parte (même image), et un gardien recréé avec le même identifiant n'est pas compté mort. La faune retire elle-même ses entrées.
- **D :** la sauvegarde de `morts_purges` équivaut à l'ancien comportement (instance libérée laissée dans le registre). Recharger en cours de partie reste identique à avant.
- **G × D :** un draugr mort n'est jamais gelé (`geler` exige un état autre que MORT, et `_mourir` dégèle). Le registre est parcouru sans type et `values()` est une copie.
- **G × `_geler_exterieur` :** pas de double gel ni de dégel croisé. La garde `process_mode == INHERIT` les sépare dans les deux sens.
- **F :** les deux tampons de W1 sont corrects tant que `_fil_paresseux` et `_construire_interieurs` ne se chevauchent pas, ce que garantit `prets`. W5, W6, C2, C3 et C4 sont conformes. W6 change le solo seulement quand `joueur` est déjà invalide.
- **C :** le journal à jetons rend la vente idempotente. `MarchandCoop.reinitialiser` n'est jamais appelé en jeu, donc pas de réutilisation de jeton. N2 est synchrone (`_op_de` toujours juste).

## Affirmations des rapports non étayées par un test
- **LOT_G :** « Coop : marionnettes jamais touchées » et « distance de tous les joueurs ». Aucun test réseau n'a été lancé (dit dans le rapport). Le constat 1 montre que c'est faux en mode orphelin.
- **LOT_D :** le retrait diffusé à l'invité est « vérifié par lecture seulement ». L'interdiction pour l'invité orphelin (commit de fusion) est fausse (constat 7). `test_cadavres.sh` et `test_duplication_coop` n'ont pas été relancés après la fusion D + C.
- **LOT_C :** B-06 a été testé pour le commerce et les coffres seulement, sans gel, dépouilles ni quêtes. Aucun test n'a de coupure pendant une vente avec abandon (constat 2), ni d'essai de reconnexion ratée après la poignée de main (constat 3).
- **LOT_F :** W1 n'a pas de passe « avant » qui reproduise la course (dit dans le rapport). La correction est justifiée par la lecture du code seulement.
- **Fusion 9d994dc5 :** aucune trace de `test_tout_reseau.sh` sur le résultat fusionné (C + D + G ensemble).
