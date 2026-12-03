# B — Audit STABILITÉ (phase 1, constat) — 2026-12-03

Auditeur stabilité. Worktree `nordique_audit`, HEAD `6fe6c391`. **Aucun fichier du jeu modifié, Godot non lancé** (banc de référence en cours).
Méthode : grep systématiques sur `scripts/` (469 entrées, 181 k lignes), lecture ciblée des appelants. Quatre lectures en parallèle :
- moi : sauvegarde/chargement, pause, sortie, fils, chemins, minuteries ;
- trois sous-agents en lecture seule : (a) joueur, mains, combat, magie ; (b) réseau, duplication, butin, marchand, crime ; (c) ennemis, souterrains, intérieurs, fils de construction.

J'ai revérifié moi-même dans le code les constats marqués **[vérifié]**. Les autres viennent des sous-agents ; ils citent l'extrait de code, mais restent à confirmer en phase 4.

Légende : **certain** = preuve dans le code (chemin d'exécution lu) ; **probable** = dépend d'un minutage ou d'un enchaînement non démontré.
Criticité selon CONSIGNE §13 : P0 crash, corruption, perte ou duplication ; P1 stabilité, état irréversible ou frein à l'agrandissement ; P2 ; P3.

## Contrôles automatiques faits (résultats)

| Contrôle | Résultat |
|---|---|
| 404 chemins `res://` littéraux (script bash) | 2 absents, tous deux sans danger : `assets/sons/arret_temps/cri_arret_temps` (base d'un `ResourceLoader.exists()` avec l'extension en suffixe, arret_temps.gd:579) et `captures/x.png` (commentaire). **Aucun chemin cassé.** |
| `load()` de chemins construits (133 appels) | Presque tous gardés par `ResourceLoader.exists`. `interieurs.gd:65` charge `assets/crypte/%s.res` sans garde, mais les 6 fichiers existent. RAS. |
| `JSON.parse_string` affecté à une variable typée | 2 cas (jeu.gd:320, sauvegardes.gd:111), tous deux après `sauvegarde_valide()`. RAS. |
| `Engine.time_scale` | Centralisé dans `Effets._maj_temps`, avec échéance de chaque demande et remise à zéro à la mort. Robuste. |
| Tweens | 72 `create_tween()`, 8 `.kill()`. Aucun tween créé dans `_process` ou dans une boucle repéré. |
| Minuteries `create_timer().timeout.connect(lambda)` (~20) | La majorité capture `weakref`/`moi` et teste `is_instance_valid`. Exceptions : constat C11. |
| Plafonds d'accumulation | cadavres `Butin.max_cadavres=10` par zone, éclats 64, sang 48, taches 48, projectiles magiques 24, pièces 24. **Aucun plafond trouvé** pour les flèches et armes plantées (groupe `armes_plantees`) : à mesurer en phase 4. |
| `while` (395) | Presque tous géométriques, à bornes constantes ; aucune boucle infinie repérée. Les attentes de fil passent par `FilVerrou.attendre` (sans interblocage, vérifié par (c)). |
| Fils | 13 lancements `WorkerThreadPool` + ~25 Mutex statiques. Deux écritures partagées sans verrou (W1, W2). Autosauvegarde en fil : voir B-04. |

---

## P0 — crash, corruption, perte, duplication (8)

**B-01 | P0 | monde.gd:1572-1573 → 1656-1660 | certain (le minutage, lui, est probable) [vérifié]**
- **Cause.** La fermeture de la fenêtre (`NOTIFICATION_WM_CLOSE_REQUEST`) appelle `sauvegarder()`. Cette fonction n'a **aucune garde `pret`** et ne teste même pas `joueur != null`. Pour comparaison, `sauvegarder_personnage` (l.1751) teste bien `pret`.
- **Fenêtre de risque.** Pendant le chargement étalé, `_ready` rend la main au moteur (~40 `await _souffle()`). L'arbre est en pause, mais les notifications passent quand même. Dans l'exe, `Lancement` différé appelle ensuite `Jeu.quitter()`.
- **Reproduction.**
  1. Écran titre → « Continuer » (`Sauvegardes.actif` = l'emplacement chargé).
  2. Pendant le chargement, fermer la fenêtre (Alt+F4) entre `_grotte_acces()` (l.230) et `charger()` (l.245). Il y a là ~6 attentes, dont `Dallage.poser` et `AbordsProps.creer`, juste après `ButinTables/Marchand/Stockage/ObjetsVivants.reinitialiser()`.
- **Conséquence.** L'emplacement actif est **remplacé par un monde et un personnage neufs** : perte totale de la partie.
  - Seul recours : la copie de secours horodatée, et seulement si le joueur a configuré un dossier de secours.
  - Fermer plus tôt donne une SCRIPT ERROR sur `joueur.mort`/`tertre`, sans écriture.
- **Correction (1 ligne).** `if joueur == null or joueur.mort or not pret: return false` en tête de `sauvegarder()`.
- **Preuve.**
  ```gdscript
  func _notification(quoi: int) -> void:
      if quoi == NOTIFICATION_WM_CLOSE_REQUEST and not _arguments().has("capture"):
          sauvegarder()
  ...
  func sauvegarder(emplacement := -1) -> bool:
      if joueur.mort:
          return false
  ```

**B-02 (réseau P0-3) | P0 | reseau/apport_personnage.gd:62-65, 98-105 ; monde.gd:1751 | certain (scénario du salon probable) [vérifié]**
- **Cause.** Sans réponse de l'hôte en 12 s, l'état passe à `sans_reponse` et l'invité joue avec un personnage **neuf**.
  - `_sur_hote_perdu` et `_sur_deconnecte` sauvegardent aussi dans les états `sans_reponse` et `refuse`.
  - `sauvegarder_personnage` ne regarde pas `etat`, donc l'autosauvegarde et la fermeture écrasent aussi pendant `attente`.
- **Reproduction.** Lancement depuis le salon, l'invité charge avant l'hôte : l'évènement `apport_perso` est perdu, puis l'invité quitte.
- **Conséquence.** `user://personnages/<nom>.json` est remplacé par un personnage de niveau 1.
- **Correction.** N'écrire que si `etat == "ok"` ou si le fichier n'existait pas. Renvoyer `apport_perso` tant qu'aucune réponse n'est arrivée.

**B-03 (réseau P0-1) | P0 | butin_tables.gd:309-325 ; tertre.gd:415-416, 572 ; fenetre_butin.gd:50-72 | certain**
- **Cause.** L'instantané d'arrivée exporte les `restes` (objets laissés dans un coffre ouvert). Chez l'invité, `vus` contient la clé du coffre : il va donc directement à `_coffre_ouvert`, puis à `FenetreButin.fouiller`, en local, **sans réclamer** quoi que ce soit à l'hôte.
- **Reproduction.** L'hôte laisse une épée dans un coffre, un invité rejoint, tous deux la prennent.
- **Conséquence.** **Duplication.**
- **Correction.** Passer le retrait des restes par `ReseauLieux.reclamer(cle+":reste")`.

**B-04 (réseau P0-2) | P0 | objets_vivants.gd:941-965 | certain [vérifié]**
- **Cause.** `prendre()` met l'objet au sac et note `etats[ident]` **en local**. Aucun évènement réseau n'est envoyé ; seule la casse est diffusée.
- **Conséquence.**
  - Quatre joueurs prennent le même objet de décor.
  - Pièce d'étal prise par un invité : seul le miroir local du stock baisse ; l'objet reste en vente chez l'hôte.
- **Correction.** `ReseauLieux.reclamer("ov:"+ident, …)` ; pour l'étal, une demande à l'hôte.

**B-05 (réseau P0-4) | P0 | marchand.gd:307-319 ; reseau/marchand_coop.gd:98-104 | certain**
- **Cause.** `vendre_coop` ne retire pas l'objet avant la confirmation de l'hôte. Deux clics rapides sur un seul objet envoient deux ventes, et l'hôte accorde les deux.
- **Conséquence.** Le marchand gagne un objet fantôme et perd l'or de deux ventes.
- **Correction.** Réserver ou retirer l'objet avant `demander` ; rendre l'excédent si `a < accorde`.

**B-06 (réseau P0-5) | P0 | reseau/reseau.gd:211 ; resilience.gd:405-437 ; reseau_lieux.gd:118 ; monde.gd:1762 | probable**
- **Cause.** Pendant la reconnexion (jusqu'à ~30 s), `deconnecter()` rend `est_hote()` vrai chez l'invité.
- **Conséquence.**
  - `reclamer` est accordé localement : l'invité pille ce que l'hôte pillera aussi, d'où une **duplication**.
  - `_invite_coop()` est faux, donc l'autosauvegarde ou la fermeture écrit le **monde miroir dans l'emplacement solo de l'invité** : perte de sa partie solo.
- **Correction.** Drapeau `Resilience.reconnexion_en_cours`, qui bloque `reclamer`, le commerce et `sauvegarder()`.

**W1 (monde S1) | P0 | village.gd:69, 225-235, 255-262, 461 | certain dans le code, plantage probable [vérifié]**
- **Cause.** `_coll_fil` est partagé entre le fil des intérieurs (`_fil_paresseux`) et `construire_interieur_maintenant`, qui tourne sur le fil principal. Ce dernier ne teste que `ip == _ip_p`, sans Mutex ni attente du fil.
- **Reproduction.** Intérieur A en construction dans le fil ; le joueur entre aussitôt dans B (ou charge une partie sauvée dans B).
- **Conséquence.** Collisions de A posées dans B, collisions perdues (on traverse les murs), ou plantage (course sur un Array Variant).
- **Correction.** Une liste séparée pour le fil (même schéma que `_lots`), ou `FilVerrou.attendre(_fil_p)` avant la construction immédiate.

**W2 (monde S2) | P0 | grotte_decor.gd:477-504, 580 | probable [vérifié : écritures sans verrou]**
- **Cause.** Le dictionnaire statique `refus_neige` (pur diagnostic) est écrit par `congere()`/`plan_neige()` depuis le fil de l'extérieur de la grotte et depuis la grotte lancée d'avance (`prelancer`). Les deux fils se chevauchent au chargement étalé normal.
- **Conséquence.** Corruption du Dictionary, plantage dans un fil du pool. Cohérent avec les minidumps cités par `fil_verrou.gd`.
- **Correction.** Placer ces écritures derrière un drapeau de diagnostic, ou sous Mutex.

## P1 — stabilité, état irréversible, agrandissement (13)

**B-07 | P1 | monde.gd:1797-1870 (charger) ; menu_pause.gd:180-184 | probable**
- **Cause.** Le chargement ne vérifie que « JSON valide et Dictionary ». Les accès typés ne vérifient pas le type des clés : `var j: Dictionary = d.get("joueur", {})`, et `importer(d.get("progression", {}))` dans des paramètres typés `Dictionary`.
- **Reproduction.** Une valeur `null` ou de mauvais type dans le fichier (version future, fichier tronqué mais encore valide, édition à la main) provoque une erreur de script : `charger` s'interrompt à mi-chemin, `_ready` continue, la partie est **à moitié chargée**.
- **Conséquence.** À la sortie, `_sauver_en_partant()` écrase l'emplacement d'origine avec l'état dégradé.
- **Correction.**
  - Lecture typée défensive (`_dict(d, k)`).
  - Drapeau `_chargement_incomplet`, qui interdit d'écrire dans l'emplacement d'origine (avis au joueur et proposition de copie de secours).

**B-08 | P1 | jeu.gd:372-383 ; monde.gd:1547-1549, 1561-1563 | certain (rustine qui masque des plantages)**
- **Cause.** Deux plantages connus sont contournés plutôt que corrigés :
  - L'exe quitte par `OS.kill(own pid)` : `_exit_tree`, l'attente de l'autosauvegarde en fil et le nettoyage ne sont pas exécutés. Le commentaire cite un plantage à la sortie (code 5) quand on quitte normalement.
  - F9 et « Retour au titre » **relancent le processus**, car « recréer le monde dans le même processus fait planter Godot ».
- **Conséquence.**
  - Aujourd'hui, ça tient.
  - Pour l'agrandissement, aucun déchargement ni rechargement de zone ou de scène n'est possible dans le même processus. Le streaming par morceaux héritera de ces plantages non diagnostiqués.
  - Contraire à CONSIGNE §14 (masquer une erreur).
- **Correction.** Reproduire en phase 4 : monde chargé, libéré puis rechargé dans un processus de test, avec le journal moteur. Corriger la cause (statiques qui gardent des nœuds ou ressources, fils non attendus : voir W5) avant tout streaming.

**C1 (combat S1) | P1 | magie/main_sort.gd:504, 597 ; telekinesie.gd:1040 ; sorts_esprit.gd:856 | certain [vérifié : `tout_lacher` n'est appelé nulle part]**
- **Cause.** La canalisation, la charge et la télékinésie continuent tant que `tenu` est vrai, même si le joueur est mort, en dialogue, à terre ou si le jeu est en pause.
- **Conséquences.**
  - Un mort, ou un joueur en dialogue, inflige des dégâts : un PNJ brûlé compte comme un crime.
  - Le sort reprend après la résurrection.
  - L'objet tenu en télékinésie suit le joueur jusqu'à son point de réapparition.
- **Correction.** Garde en tête de `MainSort.avancer` (couper les deux mains, `tk.tout_lacher()`, `esprit.tout_lacher()`) ; l'appeler aussi dans `ressusciter`.

**C2 (combat S2) | P1 | mains.gd:1109, 1169, 1502 | certain [vérifié]**
- **Cause.** Quand `not _peut_agir()`, le code force `attaque_tenue = false`, ce qui **déclenche** l'attaque lourde chargée. `_resoudre_impact` n'a pas de garde `mort`.
- **Reproduction.** Charger un coup près d'un PNJ, puis appuyer sur E (dialogue) ; ou mourir pendant la charge.
- **Conséquence.** Coup posthume, ou PNJ frappé (crime).
- **Correction.** Annuler sans déclencher (`combat.forcer(REPOS)`) ; `if joueur.mort: return` dans `_resoudre_impact`.

**C3 (combat S3) | P1 | arc_joueur.gd:571, 653 | certain**
- **Cause.** `_tenu()` devient faux à la mort, en dialogue ou quand la souris est libérée, ce qui mène à `_tirer()`.
- **Conséquence.** Flèche tirée dans le PNJ quand on ouvre un dialogue (crime) ; tir posthume.
- **Correction.** Appeler `_annuler()` dans ces cas.

**C4 (combat S4) | P1 | magie/arret_temps.gd:457, 472 | certain [vérifié]**
- **Cause.** `var n: Node = e["n"]` est exécuté **avant** `is_instance_valid(n)`. Affecter une instance libérée à une variable typée lève une erreur, et la boucle s'arrête.
- **Reproduction.** Arrêt du temps ; une bête de la faune est libérée pendant les 5 s.
- **Conséquence.** Les ennemis restants sont **figés pour toujours** (`PROCESS_MODE_DISABLED`, collisions coupées) : état irréversible.
- **Correction.** Lire sans typer, ou `continue` d'abord si l'instance n'est pas valide.

**W3 (monde S3) | P1 | monde.gd:251 puis 279 ; grotte_acces.gd:568-590, 712-746, 815-818 | probable**
- **Cause.** Avec une partie sauvée dans la grotte, `charger()` s'exécute avant `_terminer_fonds()`. `restaurer` appelle `montrer` puis `obtenir`, qui reconstruit la grotte **sur le fil principal**, alors que la tâche lancée d'avance (`_pre_tache`) n'est jamais récupérée ni attendue.
- **Conséquence.** Gel de plusieurs secondes, deux constructions en parallèle (ce qui aggrave W2), ~1 500 nœuds orphelins en statique, tâche non attendue à la sortie.
- **Correction.** Dans `obtenir()`, appeler `_lancer_fil()` si `_pre_tache >= 0` ; dans `_exit_tree`, attendre la tâche et libérer `_pre_g`.

**W4 (monde S4) | P1 | monde.gd:1208-1226, 1263-1306 | code certain, effet probable**
- **Cause.** Coop : l'hôte qui descend sous terre gèle toute la surface (village, PNJ, draugrs, dragon) pour tout le monde, alors que l'invité est peut-être en surface. Recoupe le rapport préalable C.
- **Correction.** Ne geler que si aucun joueur n'est en surface.

**W5 (monde S5) | P1 | dragon.gd:597-613, 681, 352 | probable**
- **Cause.** Le dragon mesure la distance au joueur en **horizontal seulement**.
- **Reproduction.** Fuir dans la crypte (y = −140, presque à la verticale) pendant l'attaque du dragon.
- **Conséquence.** Boucle PIQUE → ATTERRIT → DECOLLE sans fin ; `monde.en_combat()` reste vrai, donc l'**autosauvegarde est bloquée** pendant toute la descente ; le dragon n'est jamais gelé.
- **Correction.** Si l'écart vertical dépasse 40, faire comme si le joueur était perdu.

**W6 (monde S6) | P1 | combat_coop.gd:277-286 ; avatar_distant.gd:112-117 ; draugr.gd:604-612 | probable**
- **Cause.** La cible d'un ennemi est un avatar coop, libéré à la déconnexion.
- **Conséquence.** Erreurs à chaque image ; IA cassée pour toujours si la partie repasse hors ligne.
- **Correction.** Si la cible n'est pas valide, revenir au joueur local, et le faire avant le test `en_ligne()`.

**N1 (réseau P1-1) | P1 | reseau/rejoindre.gd:13, 37-39 ; quetes_coop.gd:70, 93 ; quetes.gd:513-527 | probable fort**
- **Cause.** Depuis le salon, l'instantané est demandé à la connexion, alors que le monde de l'hôte n'existe pas encore. Il n'est jamais redemandé.
- **Conséquence.**
  - L'invité démarre avec un monde par défaut.
  - Au premier `quete_etat`, l'invité reçoit les récompenses de **toutes** les quêtes déjà finies chez l'hôte (doublons).
- **Correction.** `Rejoindre.demander()` côté invité, une fois son monde prêt.

**N2 (réseau P1-2) | P1 | quetes.gd:240-243 | certain**
- **Cause.** Les objets remis pour une quête sont retirés du sac de **tous** les joueurs.
- **Correction.** Ne les retirer que chez le joueur qui a rendu la quête.

**N3 (réseau P1-3) | P1 | rejoindre (reconnexion) ; butin_tables `importer()` → `reinitialiser()` ; reseau_lieux.gd:131 | certain**
- **Cause.** À la reconnexion, l'instantané réappliqué efface les restes des coffres gagnés par l'invité. Les clés de `_attente` restent figées : ces coffres ne sont plus réclamables.
- **Correction.** Vider `_attente` à `hote_perdu` ; fusionner les restes au lieu de réinitialiser.

## P2 (19)

**B-09 | P2 | monde.gd:1611-1660 ; ecran_titre.gd:101 | certain dans le code, rare**
- **Cause.** « Continuer » charge l'emplacement le plus récent ; c'est souvent l'**automatique**, et alors `Sauvegardes.actif = 0`. Ensuite, `sauvegarder()` en synchrone (fermeture, Quitter, retour au titre) écrit le même `_auto.json.tmp` qu'une autosauvegarde en fil peut-être encore en cours. `sauvegarder` ne regarde pas `_sauv_fil`.
- **Conséquence.** Écriture refusée ou entrelacée (relecture KO, puis `ERR_FILE_CORRUPT`), ou l'instantané le plus ancien gagne le renommage. Fenêtre de 10 à 15 ms.
- **Correction.** `_suivre_autosauvegarde(true)` en tête de `sauvegarder()`.

**B-10 | P2 | reseau/pause_coop.gd:33-58 | probable**
- **Cause.** En solo, `demander_pause`/`liberer` ne comptent pas les sources ouvertes : fermer une fenêtre relance le monde, même si une autre reste ouverte. Aujourd'hui, l'exclusivité des fenêtres le masque (chacune avale les entrées).
- **Correction.** Compter les sources en solo aussi.

**B-11 | P2 | monde.gd:1323, 1343 | certain**
- **Cause.** Les identifiants d'ennemis de surface valent `"%s_%d" % [type, draugrs.size()]`. Ils dépendent de l'ordre de création ; `size()` baisse après `erase`.
- **Conséquence.** Ajouter un ennemi de surface dans une future version décale les identifiants : les morts sauvegardées tuent les mauvais ennemis. Collision d'identifiants possible si un ennemi sans `ident` est créé après le chargement.
- **Correction.** Identifiants stables, déclarés dans les données (indispensable pour les morceaux de carte).

**C5 (combat S5) | P2 | mains.gd:770-791 | certain**
- **Cause.** En solo, si le clic est relâché pendant que le menu pause est ouvert, le relâchement est perdu.
- **Conséquence.** La charge, ou le sort tenu, reste bloqué après la reprise.
- **Correction.** Resynchroniser avec `Input.is_mouse_button_pressed` à la reprise.

**C6 (combat S6) | P2 | mains.gd:493 | certain**
- **Cause.** Changer d'arme (touches 1-0) en plein coup applique la nouvelle arme sur le geste de l'ancienne.
- **Correction.** Refuser le changement, ou `forcer(EQUIPER)`, hors de l'état calme.

**C7 (combat S7) | P2 | mains.gd:1852 (`_avancer_finisher`) | probable**
- **Cause.** Pas de garde `mort` : un joueur mort termine son finisher, dégâts compris.

**C8 (combat S8) | P2 | joueur.gd:485 (`ressusciter`) | certain**
- **Cause.** La résurrection ne remet à zéro ni la magie, ni le combat, ni les entrées, ni `lenteur`, ni accroupi, ni l'esquive.
- **Conséquence.** Le joueur reprend ralenti, accroupi ou en charge.

**C9 (combat S9) | P2 | crochetage.gd, marchand.gd, fenetre_butin.gd | certain**
- **Cause.** Ces fenêtres coop ne se ferment pas à la mort (`dialogue.gd`, lui, se ferme).
- **Conséquence.** `en_dialogue` reste vrai après la réapparition tant que la fenêtre est ouverte.

**W7 (monde S7) | P2 | draugr.gd:1041-1047 ; tertre.gd:1015-1047 | certain**
- **Cause.** Les squelettes invoqués par Svanhild survivent à la mort du joueur : la remise à zéro du tertre ne les retire pas.

**W8 (monde S8) | P2 | tertre.gd:1082-1096, 122-124 | probable**
- **Cause.** Si le joueur meurt pendant une « entrée en attente », `_entree_en_attente` survit à la mort.
- **Conséquence.** Le joueur ressuscité est téléporté dans la crypte.

**W9 (monde S9) | P2 | grotte_acces.gd:763-783 ; tertre.gd:1082 | certain**
- **Cause.** `_passer` peut être relancé (touche E) pendant son propre fondu.
- **Conséquence.** Double `entree` : deux autosauvegardes, `_sous_terre` doublé, scintillement.
- **Correction.** Booléen `_en_passage`.

**W10 (monde S10) | P2 | tertre.gd:86-100, 216-238 | probable**
- **Cause.** Fermeture pendant le chargement : les tâches `_peindre` du décor de crypte ne sont pas attendues dans `_exit_tree`.
- **Conséquence.** Plantage possible à l'arrêt ; lien probable avec B-08.

**W11 (monde S11) | P2 | faune.gd:296-297, 316 | probable**
- **Cause.** Un identifiant de bête est réutilisé alors que l'ancien cadavre existe encore.
- **Conséquence.** En coop, le réplicateur est écrasé et le corps n'est plus synchronisé.

**N4 (réseau P2-1) | P2 | marchand_coop.gd:105-116 | certain**
- **Cause.** `rendre_achat`, `prix` et `k` envoyés par l'invité ne sont pas bornés : un invité peut fabriquer du stock ou vider une bourse.

**N5 (réseau P2-2) | P2 | crime_coop.gd:191-204 | certain**
- **Cause.** Les choix d'arrestation sont acceptés sans arrestation en cours ; le jet de plaidoirie est fourni par l'invité.

**N6 (réseau P2-3) | P2 | reseau_lieux.gd:158-159 | probable**
- **Cause.** Le rappel « gagné » est appelé sans `is_valid()`.
- **Conséquence.** Si la cible a été libérée entre-temps, le butin attribué est perdu.

**N7 (réseau P2-4) | P2 | marchand_coop | certain**
- **Cause.** Si l'invité se déconnecte pendant un échange, l'hôte a déjà encaissé : l'objet est perdu.

**N8 (réseau P2-5) | P2 | lacher.gd:24-48 | certain**
- **Cause.** Lâcher un objet est purement local : l'objet lâché par un invité est perdu à son départ.

**N9 (réseau P2-6) | P2 | rejoindre.gd:8, 50 | probable**
- **Cause.** `_attente` n'est jamais vidé à la déconnexion. L'impact reste faible tant que les retours au titre relancent le processus.

## P3 (12)
- **B-12** — sauvegardes.gd:96-100. Sous Windows, le repli « supprimer la cible puis renommer » laisse une fenêtre sans fichier. De plus, `Jeu.quitter` (OS.kill) peut tomber entre les deux.
  - Correction : renommer la cible en `.bak`, renommer `.tmp` sur la cible, puis supprimer `.bak` ; au chargement, restaurer `.bak` si la cible manque.
- **C10** — telekinesie.gd:431 : même motif que C4 (variable typée affectée avant le test de validité), pour un seul objet.
- **C11** — combat/sang_v3.gd:247, combat/mannequin.gd:193, 196 : lambdas de minuterie qui capturent un nœud sans `weakref`.
- **C12** — combat/retour_impact.gd:30 : un ralenti peut revenir après la mort.
- **C13** — monde.gd:1853 : la vie est lue avant la progression et l'équipement, d'où quelques PV perdus à chaque chargement.
- **C14** — mains.gd:793 `attaquer()` : `await` sans contrôle ensuite (fonction utilisée par les tests seulement).
- **W12** — village.gd:506-509 : `node_added` jamais déconnecté. Coût CPU, pas de plantage.
- **W13** — monde.gd:912-928 : villageois nés sous terre jamais gelés (`--sans-fonds` seulement).
- **N10** — gestionnaires RPC qui lisent sans `has`/`get` : marchand_coop.gd:115, crime_coop (`_sur_vol`/`_sur_intrusion`), quetes_coop.gd:82-87 (laisse `_objets_test` sur le sac), rejoindre.gd:63, reseau_corps `importer`.
- **N11** — contributeurs de `Rejoindre` (crime, quêtes, faune) jamais retirés.
- **N12** — double écriture du personnage à la perte de l'hôte (inoffensive aujourd'hui).
- **N13** — `ReseauCorps.importer` sort sans rien faire si `joueur_local` est absent : les corps de l'hôte ne sont jamais reposés chez l'invité.

**Total : 52 constats — P0 8, P1 13, P2 19, P3 12.**

**Vérifié sain** (pour ne pas y revenir) :
- `FilVerrou` : pas d'interblocage.
- `CasseObjets` : éclats plafonnés, découpes attendues.
- Plafond de cadavres.
- `ReseauLieux.reclamer` : premier arrivé, arbitré par l'hôte.
- Écriture atomique avec relecture du `.tmp`.
- Migration et `importer()` de l'inventaire et des mains : défensifs (ids inconnus ignorés).
- `Effets` (échelle de temps).
- Fermeture du dialogue à la mort.
- Filet de sécurité du joueur (`_filet`).
- Restauration de la position (intérieur, crypte, grotte : `position_sure`, `tertre.restaurer`).
- Pause pendant le chargement : l'arbre est en pause, donc F5/F9 sont inertes.

---

## Campagne de tests de robustesse — phase 4

**Détection d'échec commune** (à factoriser dans un `outils/robustesse_commun.gd`) :
- `SCRIPT ERROR`, `ERROR:` ou `USER ERROR` dans la sortie : `tous_les_tests.sh` le détecte déjà.
- Code de sortie ≠ 0, ou rc 5 / 255 (plantage) : copier `godot.log`.
- Compteurs avant/après via `Performance` : `OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT`, `OBJECT_COUNT`, `MEMORY_STATIC`. Échec si la valeur ne revient pas sous un seuil après N cycles. `audit_perf.gd` et `audit_mesure_lieu.gd` lisent déjà ces compteurs.
- Invariants de jeu en fin de scénario :
  - `joueur.en_dialogue == PauseCoop.occupe()` ;
  - `get_tree().paused == false` ;
  - `Engine.time_scale == 1` ;
  - aucun ennemi `PROCESS_MODE_DISABLED` hors gel attendu ;
  - somme des objets (sacs + coffres + étals + sol) constante.
- Toujours `-- --nouvelle` et le fichier `sauvegarde_test_*` ; jamais `user://sauvegarde.json`.

Colonnes du tableau : *Existant* = ce qui couvre déjà (partiellement) ; *À écrire* = ce qu'il faut ajouter ; *Échec si* = critère de détection.

| # | Scénario (CONSIGNE §9) | Existant | À écrire | Échec si |
|---|---|---|---|---|
| T1 | Sauvegarde **pendant le chargement** (B-01) | test_autosave, test_chargement --etale | `test_robustesse_sauvegarde.gd` : instancier le monde comme l'écran de chargement (`chargement_etale`) et envoyer `NOTIFICATION_WM_CLOSE_REQUEST` à chaque étape (`_souffle`) | le fichier de test est modifié avant `pret` |
| T2 | Sauvegarde en combat, en téléportation, pendant la mort, pendant `_passer` (B-09, W5, W9) | test_autosave (combat), test_entree_crypte | Même script : F5 et autosauvegarde à chaque image d'un `_passer` crypte/grotte, pendant le fondu de mort, avec une autosauvegarde en fil en cours (`_sauv_fil >= 0`) + `sauvegarder()` synchrone | JSON illisible, `.tmp` restant, position sauvée sous le sol ou dans le vide, `en_combat()` vrai >10 s sans ennemi proche |
| T3 | Chargement d'une sauvegarde mal typée (B-07) | test_migration_v2, test_sauvegarde | Fuzzing : pour chaque clé de premier niveau, charger avec `null`, `[]`, `"x"`, `-1` | SCRIPT ERROR dans `charger`, ou fichier d'origine réécrit après un chargement incomplet |
| T4 | Chargement après changement de zone : sauvé dans la grotte, la crypte, un intérieur (W1, W3) | test_grotte_acces, test_interieurs, test_sauvegarde | Écrire dans chaque lieu puis relire ; compter les constructions de grotte (une seule) ; collisions de l'intérieur présentes (rayon contre un mur) | 2 constructions, collisions absentes, gel > 1 s |
| T5 | Entrées/sorties rapides bâtiment/crypte/grotte (W1, W8, W9) | test_entree_crypte, test_gel_exterieur, test_interieurs | Boucle de 200 cycles : E répété pendant le fondu, entrée immédiate dans l'intérieur B pendant la construction de A | nœuds/orphelins en hausse, double `entree`, joueur hors des bornes, invariants KO |
| T6 | Attaque, projectile ou sort pendant le changement de zone | test_projectiles (réseau), repro_crypte_combat | Lancer boule de feu/flèche/coup lourd à l'image du `_basculer` | erreur sur nœud libéré, projectile qui survit sous terre |
| T7 | Mort pendant une interaction : dialogue, coffre, troc, crochetage, forge, sommeil, télékinésie, charge, arc bandé (C1-C3, C7-C9, W8) | test_crypte_mort, test_respawn_coop, test_pause_vote | `test_robustesse_mort.gd` : pour chaque état, `joueur.vie = 0` puis attente de la résurrection | dégâts infligés après `mort`, PNJ touché (prime > 0), fenêtre encore ouverte, `en_dialogue` ou `lenteur` bloqués, sort encore actif |
| T8 | Dialogue (E) pendant une charge lourde, un arc bandé ou une canalisation (C1-C3) | test_dialogue_filtre | Même script | coup, flèche ou sort partis, crime enregistré |
| T9 | Magie ↔ armes rapide, équipement pendant l'animation, sort + arme, deux sorts simultanés (C5, C6) | test_lancer_double, test_deux_mains, test_inventaire_mains, test_mage_bot | `test_robustesse_mains.gd` : changer d'arme à chaque image d'une attaque (1-0, menu), main gauche sort + main droite arme, pause au milieu d'une charge | SCRIPT ERROR, portée/dégâts incohérents avec le clip, `attaque_tenue` bloqué après la reprise |
| T10 | Arrêt du temps + entités libérées (C4) | test_arret_temps, test_arret_temps_coop | Arrêt du temps puis `queue_free` d'une bête pendant les 5 s | un ennemi reste `DISABLED` après la reprise |
| T11 | 50+ ennemis | audit_creation_ennemis, scene_test_degats (k ennemis), test_menace_bot | `stress_ennemis.gd` : 50/100/200 draugrs (`creer_draugr` avec `ident` explicite) autour du joueur, 10 min de bot | SCRIPT ERROR, IPS (mesure, pas verdict), nœuds non revenus après la mort de tous |
| T12 | 500 projectiles | `MAX_PROJECTILES=24` (magie), test_projectiles, test_projectiles_plantes | `stress_projectiles.gd` : 500 flèches/sorts tirés en salve | flèches/armes plantées non plafonnées (groupe `armes_plantees` qui grossit sans fin), orphelins |
| T13 | Cadavres, objets, sang accumulés | test_cadavres(+_couches, _visibles), test_sang_v3, test_casse_realiste | `stress_accumulation.gd` : 300 morts + 300 casses + 300 lâchers sur 30 min | dépassement des plafonds (10/zone, 64, 48), nœuds en hausse continue |
| T14 | Menus ouverts/fermés en rafale, pile de fenêtres (B-10) | test_menus.sh (fenêtre), test_menu_personnage, test_pause_vote | `test_robustesse_menus.gd` : Échap/Tab/I/E aléatoires toutes les 1-3 images ×2000, solo et coop | `paused` vrai sans fenêtre visible, ou monde actif avec fenêtre ouverte |
| T15 | PNJ spammés (E en rafale, plusieurs PNJ) | test_villageois, test_vie, test_metiers_pnj | E à chaque image près de 3 PNJ, troc ouvert/fermé ×500 | dialogue empilé, `en_dialogue` bloqué, doublon de récompense |
| T16 | Bot d'actions aléatoires (marche, saut, attaques, sorts, menus, E, F5, entrées crypte/grotte) | aucun bot générique (audit_bot_combat = combat seul) | `bot_aleatoire.gd` à graine fixe (reproductible), 30 min puis 1 h ; journal de la dernière action avant chaque erreur | SCRIPT ERROR, invariants, mémoire/nœuds qui ne se stabilisent pas |
| T17 | Duplication coop (B-02 à B-06, N1-N3) | test_rejoindre, test_tout_reseau, test_economie_quetes.sh, test_resilience (reconnexion), test_sauvegarde_multi_reseau | 2 instances en lockstep : prendre le même objet de décor ; coffre ouvert puis invité qui rejoint ; double vente ; reconnexion + pillage ; invité lent au salon | somme d'objets ≠ avant ; fichier personnage de l'invité réécrit au niveau 1 ; récompenses en double |
| T18 | Coop : hôte sous terre, invité en surface (W4) ; déconnexion pendant l'aggro (W6) | test_gel_exterieur (solo), test_combat_coop | 2 instances | ennemis de surface gelés alors que l'invité est attaqué ; erreurs sur cible libérée |
| T19 | Dragon + fuite sous terre (W5) | test_dragon_monde | Descendre dans le tertre en plein PIQUE | `en_combat()` toujours vrai au bout de 30 s ; autosauvegarde jamais faite |
| T20 | Rechargement du monde dans le même processus (B-08, W10) | repro_rc5_continuer.sh | `repro_rechargement.gd` : construire, libérer et reconstruire le monde ×3 dans un processus ; quitter pendant le chargement | rc 5, `ObjectDB leaked`, orphelins |
| T21 | Stabilité prolongée | banc_perf.sh (~75 min, fenêtre) | T16 en 4 h puis 8 h si possible, compteurs toutes les minutes | dérive mémoire ou nœuds > seuil, erreurs |

**Ordre conseillé** : T1, T3, T17, T7-T8, T5, T4, T10, puis le stress (T11-T13), puis le long terme (T16, T21). Les tests coop (T17, T18) passent par les `.sh` à deux instances existants (ports distincts). Godot toujours via `godot_slot.sh` avec `GODOT_TIMEOUT`.

---

## Note provisoire « Stabilité » : **52 / 100** (avant tests)

**Points positifs, réels :**
- Grande discipline défensive dans le code récent : `is_instance_valid`/`weakref` dans les minuteries, `FilVerrou` sans interblocage, écriture de sauvegarde atomique avec relecture, plafonds d'effets.
- 163 tests headless.
- Aucun chemin de ressource cassé ; aucune boucle infinie repérée.

**Ce qui fait perdre des points :**
- **8 P0**, dont 1 perte totale de partie solo en une ligne (B-01), 1 perte du personnage de l'invité (B-02) et 4 duplications/incohérences coop triviales en jeu normal.
- **2 écritures concurrentes sans verrou** dans les fils de construction (W1, W2), compatibles avec les minidumps connus.
- **Deux plantages moteur contournés** au lieu d'être corrigés (B-08 : sortie par `OS.kill`, relance du processus). C'est rédhibitoire pour un streaming par morceaux.
- Une famille d'états du joueur mal gérée : à la mort, en dialogue ou en pause, les entrées « tenues » partent au lieu d'être annulées (C1-C3, C5, C8).

**Non mesuré.** Aucune campagne de robustesse (T1-T21) n'a tourné ; les 5 échecs connus de `tous_les_tests.sh` ne sont pas analysés ici.

**Plafond de la note** : 60 tant que B-01, B-02, W1 et W2 ne sont pas corrigés ET que T1, T5, T17 et T20 ne sont pas passés.
