# Lot Q (corrections) — double récompense de quête en coop (COOP #5)

Branche `corr/quete_coop` (worktree `Jeux/nordique_corrQ`), base 3aef5e82. Constat d'origine : `technical_audit/contradictoire/STABILITE_COOP.md`
§5 (« Quêtes jouées localement par l'invité orphelin »), laissé ouvert par le lot C2 (`technical_audit/lots/LOT_C2.md`, « Limites »),
repris dans BUGS_AND_RISKS.md (COOP #5). Godot 4.7.2 headless, via `/tmp/godot_slot.sh` (GODOT_MAX=3).

## 1. Cause (chemin exact)

Architecture LOT 5a : l'hôte détient l'état des quêtes ; chaque machine crédite la récompense de fin DANS SON PROPRE SAC
(l'hôte dans `_completer`, l'invité dans `_notifier_distant` quand l'état diffusé franchit la dernière étape).

1. L'invité perd l'hôte : `Reseau._serveur_perdu` pose `monde_miroir_orphelin = true` puis `deconnecter()` → `est_en_ligne()` faux,
   `est_hote()` vrai.
2. `QuetesCoop.invite()` (`est_en_ligne() and not est_hote()`) devient faux → `router()` renvoie faux → `Quetes.signaler` joue
   l'étape EN LOCAL : `_signaler` → `_completer` → `_donner_recompense` (XP, pièces, objets, réputation ; objets remis retirés du sac).
   L'hôte n'en sait rien.
3. Reconnexion : `Rejoindre.demander` (à `connexion_reussie`) → instantané « quetes » → `QuetesCoop._importer_instantane` →
   `appliquer_partage(d, false)` : l'état REVIENT à celui de l'hôte (quête à la dernière étape), sans retirer la récompense.
4. Le joueur refait l'étape (ou la refait par un autre déclencheur) : routée à l'hôte, qui finit la quête et diffuse `quete_etat` →
   `_sur_etat` → `appliquer_partage(d, true)` → `_notifier_distant` → `_donner_recompense` : **deuxième récompense**.
   Pour une quête à objet remis (ex. `expedition_sigrun`, broche), l'étape n'est même plus refaisable : l'objet est parti à l'étape 2
   (quête bloquée, défaut signalé par C2).

Preuve mesurée (test ci-dessous, sur la base 3aef5e82) : `A : invité : UNE seule récompense (+180 pièces, attendu +90)`.

Aucun autre chemin de double récompense trouvé : l'invité qui revient APRÈS une fin de quête faite par l'hôte reçoit l'état par
l'instantané (`notifier = false`, aucune récompense : correctif N1 du lot C) ; un `quete_etat` reçu avant l'instantané crédite une fois
(la fin a été manquée), l'instantané suivant ne crédite rien.

## 2. Pourquoi l'idempotence n'est pas « côté hôte »

La récompense en double est créditée par l'INVITÉ, dans son sac, pendant que l'hôte est absent : l'hôte ne peut ni la voir ni la
refuser. L'identité stable d'un joueur dans ce jeu est son PERSONNAGE (fichier `user://personnages/<nom>.json`) ; le peer id ENet change
à chaque reconnexion. La clé d'idempotence est donc (quête, personnage), tenue avec le personnage, et l'hôte reste l'arbitre de l'état :
ce qui a été fait pendant la coupure lui est renvoyé à la reprise.

## 3. Correctif

- `scripts/quetes.gd`
  - `recompenses_avancees` (id de quête → vrai) : récompenses créditées pendant une coupure (`QuetesCoop.orphelin()`).
  - `_donner_recompense` : orphelin → inscrit la quête ; sinon, quête inscrite → effacée et RIEN n'est recrédité (objets remis compris).
  - `appliquer_partage(…, false)` (instantané) : une quête inscrite que l'hôte a finie de son côté est effacée (la récompense avancée
    compte pour celle-ci).
  - `_notifier_distant` : pas de deuxième « Quête terminée » ni son de fin pour une quête déjà annoncée pendant la coupure.
  - `exporter_avancees()` / `importer_avancees()` pour la sauvegarde du personnage.
- `scripts/reseau/quetes_coop.gd`
  - `orphelin()` (lit `Reseau.monde_miroir_orphelin`).
  - `router()` : orphelin → l'opération reste jouée localement (rien ne change à l'écran) mais est gardée dans `_file` avec le sac du
    moment ; à `Resilience.reconnexion_reussie` (liaison confirmée par ping) elle est renvoyée à l'hôte (`quete_op`), qui l'arbitre avec ce
    sac (condition « objet:… » jugée sur les objets AVANT leur remise). À `reconnexion_abandonnee`, la file est vidée.
  - Branchement à Resilience à la PREMIÈRE opération gardée (`_brancher_resilience`) : le nœud Resilience n'est créé qu'à la première
    connexion (`Resilience.preparer`), après la construction du monde ; un branchement dans `_ready` ne se faisait jamais (trouvé par le
    test : une première version passait grâce au seul registre, mais la reprise ne partait jamais → corrigé en 229c1f82).
- `scripts/monde.gd` : `exporter_personnage` écrit `quetes_avancees` SEULEMENT s'il n'est pas vide (fichiers identiques sinon) ;
  `_importer_personnage_social` le relit (absent ou mauvais type = vide).
- `scripts/reseau/sauvegarde_multi.gd` : `quetes_avancees` ajouté à `CLES_PERSONNAGE` (il suit le personnage, pas le monde).

Sauvegardes existantes : aucune migration nécessaire, clé absente = registre vide = comportement d'avant. Solo et hôte : jamais
orphelins, registre toujours vide, aucun chemin modifié. Aucune `static var`, aucune borne nouvelle.

## 4. Tests

Nouveau : `outils/test_quete_coop.gd` / `.sh` / `.tscn` (2 Godot headless, hôte + invité, port 25391, style de test_duplication_coop).
Le `.sh` n'envoie les deux instances que lorsque DEUX places du slot sont libres (sinon l'hôte occupe une place et attend un invité
bloqué derrière les Godot des autres agents : vu au premier essai, hôte coupé à 240 s).
- A `expedition_sigrun` : étapes 1-3 en ligne, `_serveur_perdu`, dernière étape faite orphelin (+90), reconnexion réelle (Resilience),
  puis dernière étape refaite par le joueur → attendu : +90 une seule fois chez l'invité, +90 chez l'hôte, quête finie des deux côtés,
  registre vidé.
- B `veille_mine` : idem, mais l'hôte JETTE tout ce que l'invité renvoie à la reprise, et le registre de l'invité passe par
  export → `SauvegardeMulti.separer` → import (simule personnage écrit puis rechargé) → attendu : +80 une seule fois.

### Résultats (commande : `GODOT_MAX=3 bash outils/test_quete_coop.sh`)

| Version | Résultat | Détail |
|---|---|---|
| Base 3aef5e82 (scripts de la base remis le temps d'un lancement, test final) | **ÉCHEC** | invité A : `+180 pièces, attendu +90` ; A : quête non arbitrée à la reprise (index 3 / 4) ; invité B : `+160 pièces, attendu +80`, registre `[]` ; hôte B : 0 opération de reprise reçue |
| Correctif (229c1f82) | **OK** | 38 « TEST ok », 0 ÉCHEC ; A : `l'hôte a arbitré la fin faite pendant la coupure (index 4 / 4)`, `+90` chez l'invité et chez l'hôte ; B : 7 opérations de reprise jetées par l'hôte, registre `["veille_mine"]` passé par `SauvegardeMulti.separer`, `+80` une fois ; registre vidé à la fin des deux scénarios |

Premier essai sur la base (version du test sans l'étape « reprise ») : même `+180 pièces, attendu +90` (11h45).

### Tests relancés avec le correctif

| Test | Résultat |
|---|---|
| `test_duplication_coop` (2 instances, port 25397) | **OK** : hôte 24 « TEST ok », invité 48, 0 ÉCHEC (mêmes nombres que le lot C2) |
| `test_sauvegarde_multi.sh solo` (fonctions pures, ancienne sauvegarde v1 dans le vrai monde, hôte, fichier personnage) | **OK** : `ECHECS : 0`, `RESULTAT : OK` |
| `test_sauvegarde_multi_reseau` phases 1 et 2 (invité dans le VRAI monde : `exporter_personnage` / `importer_personnage`) | **OK** : phase 1 hôte 9 / invité 15 « TEST ok », phase 2 hôte 10 / invité 14, `TEST_SAUVEGARDE_MULTI … OK` des deux côtés, 0 ÉCHEC, 0 SCRIPT ERROR |
| `test_economie_quetes` (quêtes partagées en coop, 2 instances, port 25027) | **OK** : hôte 34, invité 31 « TEST ok », 0 ÉCHEC |

Lancement : la machine était saturée (3 places du slot prises par d'autres lots). Les tests à 2 instances partaient en famine (l'hôte
prend une place, l'invité attend derrière d'autres Godot, l'hôte abandonne à 240 s : vu 3 fois). Pour `test_duplication_coop` et
`test_sauvegarde_multi_reseau`, lancement par un script temporaire (`/tmp/lotq_outils/coop2.sh`, non commité) qui PREND deux verrous
du slot (`/tmp/godot_slot_N.lock`) et les garde pendant les deux Godot : même limite de 3 Godot, sans famine.
`outils/test_quete_coop.sh` fait la même chose en version commitée (prend deux verrous, les rend et lance aussitôt ; l'invité réessaie
de rejoindre).

## 5. Ce qui reste ouvert

- Le registre est par personnage, sans identifiant de monde (il n'en existe pas) : un personnage qui a avancé une récompense pendant une
  coupure, abandonné la reconnexion (personnage réécrit) puis rejoint un AUTRE hôte où il finit la même quête n'y est pas récompensé une
  fois. Cas rare (coupure + abandon avec écriture + autre monde) ; c'est le même personnage, il a déjà reçu cette récompense.
- Une opération renvoyée pendant un essai de reconnexion qui échoue après la confirmation n'existe pas (renvoi seulement après
  `reconnexion_reussie`). Si le renvoi se perd quand même (nouvelle coupure juste après), la quête reste à refaire, mais sans double
  récompense (registre).
- Les annonces d'étapes INTERMÉDIAIRES faites pendant la coupure sont rejouées une fois quand l'hôte les arbitre (annonce, pas de
  récompense).
- Abandon de la reconnexion : la progression de quête faite pendant la coupure est perdue comme avant (les quêtes sont au monde de
  l'hôte) ; la récompense reste au sac si le personnage est réécrit (cas du lot C2) et le registre empêche qu'elle soit redonnée.
- Test 2 PC réel non joué (tous les tests réseau sont en 127.0.0.1).

## 6. Fichiers touchés (risques de fusion)

- `scripts/quetes.gd` (`_donner_recompense`, `appliquer_partage`, `_notifier_distant`, + 2 fonctions) ;
  `scripts/reseau/quetes_coop.gd` (`router`, + 4 fonctions) ; `scripts/monde.gd` (`exporter_personnage` : `return {…}` devenu
  `var p := {…}` … `return p`, et 2 lignes dans `_importer_personnage_social`) ; `scripts/reseau/sauvegarde_multi.gd` (1 clé ajoutée à
  `CLES_PERSONNAGE`).
- Nouveaux : `outils/test_quete_coop.gd`, `.sh`, `.tscn` ; ce rapport. Le test n'est pas ajouté à `outils/tous_les_tests.sh` (à faire à
  la fusion si voulu ; 2 instances, ~1 min 30 s quand deux places sont libres).
