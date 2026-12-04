# Lot C2 — Défauts coop P2/P3 (audit contradictoire)

Branche `audit/fix_coop_p2` (worktree `nordique_lotC`), partie de `audit/avant_carte_1203` (521dc198).
Constats : `technical_audit/contradictoire/STABILITE_COOP.md` (relecteur indépendant), §2, §3, §4, §6, §7 ; §5 documenté.
Le §1 (marionnette gelée par la distance) est déjà corrigé (33e2a3cf) : non traité ici.
Principe inchangé : l'hôte arbitre, l'invité demande. Solo inchangé (voir « Solo » plus bas).

## Constats vérifiés dans le code

| § | Constat | Verdict | Preuve (code) |
|---|---------|---------|---------------|
| 2 | Vente coop : objets réservés perdus si l'hôte tombe puis que la reconnexion est abandonnée | **confirmé** | `vendre_coop` retire les k objets avant la demande ; `ApportPersonnage._sur_hote_perdu` (et `_sur_deconnecte(1)`) écrit le personnage SANS eux ; ensuite `Monde.sauvegarder_personnage` refuse tant que `reconnexion_en_cours` ; `_abandonner` rend les objets en mémoire (`MarchandCoop._sur_abandon`) puis `Jeu.relancer()` sans écrire. |
| 3 | Renvoi marchand perdu si la confirmation ping échoue après `connexion_reussie` | **confirmé** | `connexion_reussie` part dans `_sur_poignee_ok` (reseau.gd:318) ; `MarchandCoop._sur_reconnexion` baissait `_a_renvoyer` dès ce signal ; un essai sans pong fait `r.deconnecter()` (resilience.gd:439), qui ne réémet pas `hote_perdu` ; l'essai suivant ne renvoyait plus rien. |
| 4 | Demandes « premier arrivé » jamais rappelées après une coupure | **confirmé** | `_sur_hote_perdu` vidait `_attente` sans prévenir l'appelant ; la méta `demande_reseau` (objets_vivants.gd) restait (`prendre` refuse d'emblée) ; `or_demande` (butin.gd) restait vrai, et en orphelin `reclamer` sortait sans rien appeler (pièces perdues pour la session). Pour l'objet de décor, le cas orphelin était déjà couvert (méta ôtée après `reclamer`) : seul le cas « demande en vol à la coupure » restait. **Extension trouvée en testant** : une demande partie pendant un essai de reconnexion raté après la poignée de main restait aussi dans `_attente` (même mécanisme que le §3) : `reclamer` ignorait ensuite cette clé. |
| 6 | `corps:<ident>` marqué pris à vie alors que des ids sont réutilisés | **confirmé** | `diffuser_retrait` (et toute fouille) inscrit la clé dans `ReseauLieux._attribue`, vidé seulement par `vider()` ; `faune.gd` reprend `faune_%03d_%d` à chaque repeuplement ; `cle_reseau = "corps:" + ident` n'est posé qu'à la mort (draugr.gd, ennemi_base.gd) et par l'import « cadavres ». Le corps suivant recevait `deja_pris` → « Ce corps a déjà été fouillé », hôte compris. |
| 7 | P3 : garde butin.gd:245 inefficace pour l'invité orphelin | **confirmé** | orphelin : `est_invite()` faux (hors ligne), `est_hote()` vrai (`deconnecter()`), donc `coop_actif() and not est_hote()` faux : `entretenir_depouilles` tournait sur le monde miroir. |
| 5 | Quêtes jouées localement par l'invité orphelin → récompense en double après la reconnexion | **confirmé, documenté seulement** | `QuetesCoop.invite()` faux pendant la reconnexion ; voir « Limites ». |

Aucun constat réfuté.

## Correctifs

- **§2** `marchand_coop.gd` : chaque vente garde ses objets réservés (`_reserves`, paramètre `reserve` de `demander`) jusqu'à la réponse ou l'abandon ;
  `avec_reserves(perso)` les remet dans l'inventaire exporté. `monde.gd` (`sauvegarder_personnage`, 3 lignes) écrit
  `MarchandCoop.avec_reserves(exporter_personnage())` : la sauvegarde faite à la perte de l'hôte compte les objets réservés.
  `apport_personnage.gd` : sur `Resilience.reconnexion_abandonnee`, si des ventes ont été coupées (`transactions_coupees`), les réservations
  sont rendues (`abandonner_en_cours`) puis le personnage est réécrit (avant la relance du processus). Sans vente coupée, rien n'est écrit
  (comportement d'abandon inchangé). Le drapeau est baissé à une reprise confirmée (`reconnexion_reussie`).
- **§3** `marchand_coop.gd` : `_a_renvoyer` n'est plus baissé à `connexion_reussie` ; chaque nouvelle liaison renvoie les demandes encore sans
  réponse (l'hôte répond par jeton, journal du lot C : un double envoi est sans effet). Baissé quand plus rien n'attend, ou à l'abandon.
- **§4** `reseau_lieux.gd` : `reclamer(..., si_annule)` ; à `hote_perdu` ET à chaque nouvelle liaison (`connexion_reussie`), les demandes
  en attente sont annulées et leur `si_annule` appelé ; en orphelin, `si_annule` est appelé tout de suite. `objets_vivants.gd` ôte la méta
  `demande_reseau`, `butin.gd` (`_or_annule`) remet `or_demande` à faux : objet et pièces se redemandent après la reconnexion.
- **§6** `reseau_corps.gd` `enregistrer_butin` : un NOUVEL objet Butin qui prend une clé oublie les attributions `corps:<id>` et
  `corps:<id>:or` du corps précédent (le même corps réenregistré ne libère rien).
- **§7** `butin.gd` : garde `not ReseauCorps.autorite_locale()` (nouveau, lit `Reseau.autorite_locale()`, vrai sans Reseau) ;
  solo et vrai hôte : `autorite_locale()` vrai, comme avant.

### Solo
Aucun chemin solo ne change : `_reserves` est vide hors vente coop d'invité (`avec_reserves` renvoie le dictionnaire tel quel) ;
`ApportPersonnage` n'existe qu'en coop et ne fait rien sans vente coupée ; `reclamer` hors ligne non orphelin appelle `si_gagne` comme avant ;
`_attribue` est vide en solo (oublier n'y fait rien) ; `autorite_locale()` est vrai en solo.

## Tests

Ajouts dans `outils/test_duplication_coop.gd` (`_lot_c2`, après le scénario B-06). L'hôte du test « coupe » sa liaison avec un pair en
filtrant ses demandes (commerce, premier arrivé) : la réponse ne part jamais, sans course.
- §6 (hôte) : dépouille retirée → clé prise ; même corps réenregistré → clé toujours prise ; nouveau corps du même id → fouillable, refouille arbitrée.
- §3/§4/§7 (invité) : vente + objet de décor + pièces d'un corps en attente, coupure (`_serveur_perdu`), premier essai de reconnexion
  raté APRÈS la poignée de main (`delai_confirmation = -1` pour l'essai 1, l'hôte ne répond pas à ce pair), deuxième essai confirmé ;
  vérifie : drapeaux levés à la coupure, dépouille non entretenue en orphelin, vente renvoyée et payée une fois, pièces reçues une fois,
  objet de décor de nouveau pris ; hôte : stock +1 exactement.
- §2 (invité) : vente de 2 en attente, coupure avec `auto_reconnexion = false` → abandon ; un faux monde enregistre en mémoire ce
  qu'`ApportPersonnage` écrit (jamais de fichier) : sauvegarde à la perte = objets réservés comptés ; abandon = objets au sac et
  personnage réécrit, comptés une seule fois.

### Résultats (2026-12-04)

`TMPDIR=… PORT=25786 bash outils/test_duplication_coop.sh` :
- **avec correctifs** : `TEST DUPLICATION COOP : OK` (rc=0), hôte 24 vérifications ok, invité 48 ok, aucune SCRIPT ERROR.
- **sans correctifs** (scripts de `scripts/` remisés, test gardé) : `TEST DUPLICATION COOP : ÉCHEC` (rc=1), aucune SCRIPT ERROR ; échecs :
  - hôte §6 : « le corps suivant du même identifiant est fouillable (0 objet reçu) »
  - hôte §3 : « la vente renvoyée n'est comptée qu'UNE fois (stock 2, attendu 3) »
  - invité §4 : méta « demande envoyée » de l'objet de décor restée ; pièces du corps restées « demandées »
  - invité §7 : « les dépouilles ne sont PAS entretenues (âge 5.0, -1 = retirée) »
  - invité §3 : « vente renvoyée après l'essai raté, réglée (« ? », 1 en attente) » ; « vente payée (+0 sur 13) »
  - invité §4 : pièces non reçues, objet de décor non obtenu (0) ; « pièces = vente + bourse (+0, attendu +13) »
  - invité §2 : « sauvegarde à la perte : objets réservés comptés (1, attendu 3) » ; « abandon, personnage réécrit (1, attendu 3) »

`STRICT=1 bash outils/tous_les_tests.sh butin` : 5 OK, 0 ÉCHEC (test_butin, test_butin_l2, test_butin_corps, test_mode_butin, test_fenetre_butin).
`STRICT=1 bash outils/tous_les_tests.sh marchand` : 1 OK, 0 ÉCHEC (test_marchands).

Tests réseau (`test_tout_reseau.sh <nom>`, un à la fois, PORT_BASE=25600) : test_lieux OK, test_cadavres OK, test_sauvegarde_multi OK,
test_economie_quetes OK. test_resilience : 12 scénarios sur 13 OK (dont `reconnexion`, `hote_perdu`, `hote_perdu_enet`) ;
**debit4 (4 joueurs) ÉCHEC, préexistant** : le 3e invité rejoint mais ne voit que l'hôte (« 4 joueurs en ligne ([1]) », barrière
« connectes » jamais atteinte). Même échec, identique, sur la base 521dc198 sans les correctifs (`test_resilience.sh =debit4`, scripts
remisés), relancé 2 fois avec : pas une régression du lot C2 (machine chargée par une autre session Godot ; non investigué ici).

## Limites
- §5 (quêtes jouées localement pendant la reconnexion) : non corrigé. Router les opérations vers un hôte absent les perdrait (un
  déclencheur unique — dialogue, objet ramassé — ne se rejouerait pas, quête bloquée) ; refuser localement change ce que voit le joueur
  pendant ~2-30 s. Pas de correction petite et sûre : à traiter avec une file d'opérations de quête rejouée à la reprise.
- §2 : les marques « volé » d'objets réservés puis rendus à l'abandon ne sont pas restaurées (comportement de la restitution du lot C).
- §2 : une vente déjà réglée par l'hôte dont la réponse s'est perdue, puis abandon : l'objet reste au sac de l'invité ET dans le stock de
  l'hôte (limite du lot C, inchangée). Si la réponse est arrivée pendant un essai raté, elle est désormais écrite à l'abandon.
- §2 : l'abandon réécrit le personnage seulement quand des ventes étaient coupées ; la progression faite pendant la fenêtre orpheline
  est alors écrite aussi (sans vente coupée, elle reste perdue comme avant).
- §4 : une demande partie entre `rejoindre` et la fin de la poignée de main d'un nouvel essai est annulée à `connexion_reussie` ; si l'hôte
  l'a accordée, il répond « à toi » à la redemande suivante (`_attribue` + `reattribuer`) : récupérable.
- §6 : deux corps vivants du même identifiant en même temps (ancien non retiré) partagent une clé : la fouille de l'un ferme l'autre.
