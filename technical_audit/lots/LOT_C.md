# Lot C — Duplications et incohérences coop (P0/P1)

Branche `audit/lot_C_coop` (worktree `nordique_lotC`), partie de `audit/avant_carte_1203` (cfa21d09).
Principe appliqué partout : l'hôte arbitre, l'invité demande ; aucun changement du jeu solo
(tous les nouveaux chemins sont derrière `Reseau.est_en_ligne()` / `ReseauLieux.coop_actif()`).

## Constats vérifiés (tous confirmés dans le code, aucun faux)

| Id | Constat | Correction | Commit |
|----|---------|------------|--------|
| B-03 | `ButinTables.importer` recopiait chez l'invité les restes des coffres de l'hôte (objets visibles en double) | `importer_instantane_coop` : restes de coffres locaux gardés, ceux de l'hôte non recopiés ; restes de corps/lâchés toujours repris de l'hôte | 62044595 |
| B-04 | `objets_vivants.prendre` sans arbitrage (chacun prend le même objet de décor) ; stock d'étal décrémenté par tous | décor : `ReseauLieux.reclamer("ov:"+id)` (premier arrivé) ; étal : op `etal` arbitrée par l'hôte (stock -1), l'invité ne touche pas son stock miroir | 392a7c6c |
| B-05 | vente : l'objet restait dans le sac pendant la demande → deux ventes du même objet | réservation (`inv.retirer`) avant la demande, restitution de la part refusée ; jeton de transaction + journal côté hôte (réponse identique à un renvoi) | 392a7c6c, acb79732 |
| B-06 | `deconnecter()` repasse `_hote = true` : pendant la reconnexion l'invité se croit hôte (pille, vend, arbitre seul) | `Reseau.monde_miroir_orphelin` : `autorite_locale()` faux, `monde_d_un_hote()` vrai ; coffres/décor/commerce refusés tant que la reprise n'a pas abouti | a13927f4, acb79732 |
| N1 | instantané de salon envoyé avant que le monde de l'invité existe → premier état de quêtes appliqué avec notification → récompenses redonnées | invité : instantané redemandé (relances 2 s, max 60) tant qu'aucun contributeur « monde » n'a été reçu ; premier état complet de quêtes appliqué sans récompense (`synchro`) ; relance limitée à « monde » (filtre côté hôte), seulement après un instantané sans monde | 45d25921, e0adc875 |
| N2 | objets remis d'une quête retirés du sac de tous les joueurs | `_remettants` : seul celui qui rend la quête perd ses objets (hôte : `_op_de`, invité : `remettants` du partage) | 36a67eeb |
| N3 | reconnexion : nouvel instantané efface les restes de coffres ; `_attente` de `reclamer` jamais vidée → coffres gelés | `_attente` vidée sur `hote_perdu` ; restes locaux gardés par `importer_instantane_coop` ; `ReseauLieux.reattribuer(ancien, nouvel)` à la reprise | a13927f4, 62044595, acb79732 |

## Fichiers d'autres lots touchés
- `scripts/monde.gd` (lot S) : 2 lignes, hors sauvegarder/charger — `_invite_coop()` vrai aussi en monde orphelin ;
  contributeur « monde » de `_brancher_rejoindre` : `ButinTables.importer` → `importer_instantane_coop`.
- Aucun fichier du lot F.

## Tests
Lanceur : `outils/test_tout_reseau.sh` (entrée `test_duplication_coop`, PORT_BASE+86) — c'est le lanceur des tests
réseau à 2 instances ; `tous_les_tests.sh` reste celui du solo.
Nouveau test : `outils/test_duplication_coop.{gd,tscn,sh}` (2 Godot headless, port 25386) — N1, restes (B-03 + N3,
second instantané), B-04 (décor + étal : somme == 1), B-05 (double vente : un seul paiement), N2, B-06 (vraie
reconnexion Resilience : refus en orphelin, vente en attente renvoyée une fois, or hôte == 600 − 2·prix, stock 2).

### Résultats (2026-12-03, headless, via godot_slot.sh, lanceur `test_tout_reseau.sh <nom>`)
Version finale (003c597f) :
- test_duplication_coop : **OK ×3** consécutifs (hôte 14 vérifs, invité 31 vérifs, 0 échec) ;
  extraits : « B-05 : renvoi idempotent, UN seul paiement (+4, attendu +4) », « hôte : la vente renvoyée n'est payée
  qu'UNE fois (stock 2, or 592, attendu 2 / 592) », « N2 : hôte, son amulette n'est PAS retirée (1) ».
- test_economie_quetes OK, test_lieux OK, test_integration6 OK, test_rejoindre OK, test_sauvegarde_multi OK.
- test_resilience : 12/13 scénarios OK (controle, cond_100/250, depart, hote_perdu, reconnexion, depart_enet,
  hote_perdu_enet, debit2_*) ; **debit4 ÉCHEC, identique sur la base cfa21d09** (un invité ne voit pas les 4 joueurs) :
  préexistant, hors lot C.

Régressions trouvées et corrigées en cours de route :
- test_sauvegarde_multi échouait (base OK) : l'hôte du test n'a pas de contributeur « monde » ; ma première relance
  redemandait TOUT l'instantané toutes les 2 s et le réappliquait → invité muet 12 s, déconnecté. Corrigé (e0adc875) :
  relance = « monde » seul, filtrée côté hôte, et seulement après un instantané reçu sans « monde ».
- test_duplication_coop instable (1 échec sur 3) : course du test lui-même (sync « n2_fin » envoyé puis coupure dans la
  même image). Corrigé dans le test (003c597f).

Sous forte charge (10 Godot d'autres agents), integration6 / rejoindre / economie_quetes échouaient à la connexion
(« 2 joueurs en ligne ») — la base cfa21d09 échouait de la même façon au même moment ; tous OK une fois la charge retombée.
Avertissement d'environnement : l'addon `addons/epic-online-services-godot` (non versionné) manque dans le worktree,
erreurs d'autoload EOS au démarrage, sans effet sur ces tests (ENet).

## Limites connues
- Un invité arrivant ne reçoit pas l'état des objets de décor déjà pris (refus à la tentative, puis objet masqué).
- `_pris_ailleurs` ne remet pas `_tenu` à zéro sur l'instance (sans effet observé).
- Progression de quête faite localement pendant la reconnexion : non couverte.
- Abandon de reconnexion : un objet réservé dont la vente a déjà été traitée par l'hôte peut exister dans les deux mondes
  (la restitution n'est faite qu'à l'abandon, sans réponse possible de l'hôte).
- Collisions de clés `lache:<n>` entre machines : hors périmètre.
- Restes de coffres propres à chaque joueur : un invité arrivant ne voit pas les restes laissés par l'hôte
  (cohérent avec le comportement des joueurs déjà présents).
- Rafraîchissement visuel de l'étal : dépend du code existant (`MarchandCoop.diffuser`).
