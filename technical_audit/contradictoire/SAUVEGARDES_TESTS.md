# Audit contradictoire — Sauvegardes (lot S + effets D/J) et tests (lots T, L, V)

Relecteur indépendant, lecture seule. Périmètre : `git diff 6fe6c391..9d994dc5` (branche `audit/avant_carte_1203`), rapports `technical_audit/lots/LOT_*.md`.
Aucun Godot lancé, aucun fichier du dépôt modifié, `user://sauvegarde.json` jamais lu.
Les lignes citées sont celles de 9d994dc5. Certitude : **certain** (lu dans le code, enchaînement sans ambiguïté), **probable** (logique sûre, déclenchement dépendant de l'environnement), **à vérifier** (le test est décrit).

---

## Synthèse

| # | Prio | Constat | Certitude |
|---|------|---------|-----------|
| 1 | P0 | Régression du lot D : après un rechargement, les sacs lâchés par le joueur (`lache:`) deviennent des dépouilles, puis sont supprimés automatiquement et effacés de la sauvegarde | certain |
| 2 | P1 | Retour arrière silencieux : l'écran titre répare les emplacements en place avant `charger`, et le joueur n'est jamais averti | certain |
| 3 | P1 | Après une réparation, l'emplacement restauré reçoit un mtime neuf : « Continuer » charge l'ancien au lieu du dernier | probable |
| 4 | P1 | Un renommage refusé sous Windows (antivirus, OneDrive) laisse le tmp complet ; le `reparer()` suivant SUPPRIME ce tmp plus récent | certain (logique) / probable (déclenchement) |
| 5 | P1 | `charger` ne détecte pas les erreurs dans les importeurs imbriqués : un état partiel est accepté puis réécrit par-dessus la bonne partie | probable |
| 6 | P2 | Coupure de courant entre les deux renommages : la cible est absente, le `.bak` n'est jamais consulté, la partie repart de zéro | certain |
| 7 | P2 | `_ecrire` ne passe pas `valider_partie` : un fichier invalide entre dans la rotation `.bak`/`.bak2` | certain |
| 8 | P2 | `premier_libre` traite un emplacement invalide (mais en JSON) comme libre, et une nouvelle partie l'écrase | certain |
| 9 | P2 | Les échecs d'autosauvegarde sont silencieux ; le résultat de la sauvegarde à la fermeture est ignoré | certain |
| 10 | P2 | Invité : `.nouveau.json` n'est jamais relu ni proposé ; la progression non confirmée est perdue | certain |
| 11 | P2 | `test_sauvegarde_multi\|--nouvelle` est mal configuré : faux diagnostic « ancien format non relu » (LOT_T, LOT_D) | certain |
| 12 | P2 | La liste blanche EOS est inconditionnelle et masque de vraies erreurs du greffon | certain |
| 13 | P2 | Le monde léger couvre des tests de sauvegarde et de butin, contre LOT_L §5 | certain |
| 14 | P2 | Scripts d'outillage jamais compilés par la suite ; c'est la même classe de trou que la panne `lot_t_commun.gd` | certain |
| 15 | P2 | La session longue ne vérifie jamais la relecture de ses sauvegardes et tourne avec `--test-butin` | certain |
| 16-25 | P3 | Voir la fin du document | — |

---

## P0

### 1. Les sacs lâchés deviennent des dépouilles après rechargement, puis disparaissent (régression du lot D)

**Code.**
- `scripts/butin.gd`, `restaurer` (l.335-357). Le lot D ajoute `b.depouille = true` à CHAQUE clé de `ButinTables.corps` restaurée. La base 6fe6c391 ne le faisait pas.
- `scripts/butin.gd`, `_ready` (l.67-92). `_noter_corps` inscrit toute `cle_sauvegarde` dans `ButinTables.corps`, y compris les clés `"lache:%d_%d"` de `scripts/lacher.gd:44`.
- Au rechargement, le sac lâché revient donc avec `depouille = true`. Avec `_inter`, il entre dans le groupe `depouille_butin`.
- `entretenir_depouilles` (l.238-282) le retire dans trois cas :
  - éloignement ≥ 60 m et hors de vue pendant 180 s ;
  - âge ≥ 1200 s et hors de vue 10 s ;
  - plafond de 30 atteint.
- `retirer_depouille` (l.306-326) l'efface ensuite de `restes` et de `corps`, donc de la prochaine sauvegarde.
- `garantie()` (l.228) ne protège que le butin de boss et les objets de quête. `lacher.gd` refuse justement de lâcher les objets de quête et les uniques, donc un sac lâché n'est JAMAIS garanti.

**Effet.** Le joueur dépose son stock (minerai, armes) dans un coffre improvisé au sol, sauvegarde, quitte, puis recharge. Vingt minutes plus tard, ou dès qu'il s'éloigne de 60 m pendant 3 minutes, le stock disparaît définitivement. C'est contraire à la décision utilisateur, qui ne vise que les dépouilles « non fouillées » d'ennemis (JOURNAL ~10h30, point 2).

**Pourquoi les tests ne le voient pas.**
- `outils/test_lacher.gd` l.92-102 recharge par `ButinTables.importer` + `Butin.restaurer`, mais ne contrôle que la position et le contenu, jamais le groupe `depouille_butin` ni le passage d'`entretenir_depouilles`.
- `outils/test_depouilles.gd` n'a aucun cas `lache:`.

**Certitude.** Certain (lecture du code).

**Test à ajouter, dans test_lacher après le rechargement :**
1. Vérifier que le sac n'est PAS dans `depouille_butin`.
2. Placer le joueur à plus de 60 m et la caméra dos au sac, puis appeler `Butin.entretenir_depouilles(scene, joueur, 1300.0)` (et une variante à 181 s).
3. Attendu : le sac existe toujours et sa clé est toujours dans `ButinTables.corps`/`restes`.
4. Le même test avec un cadavre d'ennemi non fouillé doit, lui, le supprimer.

**Correction probable.** Dans `restaurer`, ne mettre `depouille = true` que pour les clés qui ne commencent pas par `lache:`, ou mieux, sérialiser l'attribut `depouille` explicitement.

---

## P1

### 2. Le joueur n'est jamais averti d'un retour arrière

**Code.**
- `scripts/ecran_titre.gd`, `_ready` (l.99-101) appelle `Sauvegardes.plus_recent()`.
- `plus_recent` (`scripts/sauvegardes.gd` l.51-61) appelle `valide()` sur chaque emplacement, et `valide()` appelle `lire_partie(...)`.
- `lire_partie` (l.278-315) commence par `_reparer` (l.177-205). Quand la cible est illisible, `_reparer` recopie tmp, `.bak` ou `.bak2` PAR-DESSUS la cible. Le repli de `lire_partie` (l.295-302) fait de même : il déplace la cible vers `.corrompue` et copie le bak sur la cible.
- Le panneau Charger fait la même chose : `resume` (l.806), puis `sauvegarde_valide` (l.833, devenue `Sauvegardes.partie_valide` dans `scripts/jeu.gd` l.283-286).
- Quand `monde.charger()` s'exécute (`scripts/monde.gd` l.1894-1923), la cible est déjà réparée. On a donc `source == chemin`, et l'avis HUD de la l.1909 n'est pas affiché.
- `Sauvegardes.derniere_recuperation` (l.84) est écrite mais n'est lue nulle part (vérifié par grep).

**Scénario.**
1. Après une coupure, la cible est tronquée et le `.bak` aussi (cas : deux écritures interrompues), si bien que le seul fichier sain est le `.bak2`, qui date de deux sauvegardes.
2. Le joueur lance le jeu : l'écran titre remplace la cible par le `.bak2`.
3. « Continuer » charge la partie sans le moindre message. Le joueur a perdu jusqu'à deux sessions sans le savoir.
4. Il ne peut plus rien récupérer : la prochaine sauvegarde fait tourner la rotation, et l'unique `.corrompue` est écrasé à la réparation suivante.

**Certitude.** Certain : chemin normal, sans `--capture`.

**Test.**
1. Dans un emplacement de test, écrire une cible tronquée, un `.bak` tronqué et un `.bak2` sain.
2. Instancier `ecran_titre`, attendre `_ready`, puis lancer `monde` sur cet emplacement.
3. Attendu : un avis HUD (ou une boîte de dialogue au titre) mentionne la récupération. Aujourd'hui, aucun n'apparaît.

**Piste.** Ne pas réparer pendant les lectures de l'écran titre : passer un `reparer=false`, ou utiliser une lecture « à blanc ». Sinon, mémoriser `derniere_recuperation` par emplacement et l'afficher.

### 3. « Continuer » choisit l'emplacement restauré au lieu du dernier joué

**Code.**
- `plus_recent` (l.51-61) compare `FileAccess.get_modified_time` APRÈS `valide()`, donc après la réparation.
- La réparation utilise `DirAccess.copy_absolute` (l.146-147, l.295-302, `_reparer`). Selon toute vraisemblance, cette copie ne conserve pas le mtime : la cible réparée porte donc la date d'aujourd'hui.

**Scénario.**
1. Emplacement 1 : joué hier, corrompu, avec un `.bak` sain.
2. Emplacement 2 : joué il y a une heure, sain.
3. Au lancement, l'emplacement 1 est réparé et devient « le plus récent ».
4. « Continuer » charge l'emplacement 1. S'il sauvegarde, le joueur ne remarque rien, et le slot 2 semble perdu tant qu'il ne pense pas à regarder « Charger ».

**Certitude.** Probable : le comportement mtime de `copy_absolute` sous Windows reste à confirmer.

**Test.**
1. Créer deux emplacements avec des mtimes espacés de plus de 2 s, en corrompant le plus ancien (avec un `.bak` sain).
2. Appeler `Sauvegardes.plus_recent()`.
3. Attendu : l'emplacement non corrompu.

### 4. Le tmp complet plus récent est supprimé après un renommage refusé

**Code.** `scripts/sauvegardes.gd` `_ecrire` (l.116-152).
- Le tmp est écrit, vidé, puis validé avec `lire_dict`.
- Rotation : `.bak` → `.bak2`, puis cible → `.bak`. Si ce renommage échoue, la cible est COPIÉE vers `.bak` (l.146-147) et reste donc en place.
- Le renommage tmp → cible échoue alors (fichier verrouillé par l'antivirus, OneDrive ou l'indexeur). La cible existe toujours, d'où `remove` puis une nouvelle tentative (l.148-151).
  - Si le `remove` échoue (verrou) ou si la seconde tentative échoue, la fonction retourne `err` et laisse le tmp sur le disque.
  - Le cas le plus dangereux est `remove` réussi suivi d'un second renommage refusé : il ne reste plus aucune cible, voir constat 6.
- À la lecture suivante, `_reparer` (l.179-182) trouve la cible lisible (l'ancienne, verrouillée mais intacte) et SUPPRIME TOUS les tmp, y compris le tmp complet et plus récent.

**Effet.** Une sauvegarde manuelle ou une sauvegarde à la fermeture qui échoue ainsi est perdue en silence : l'autosauvegarde n'émet qu'un `push_warning` (constat 9) et la fermeture ignore le résultat. Note : `rename_absolute` de Godot sous Windows supprime la cible puis appelle `MoveFileW`, il n'est donc pas atomique. Le lot S suppose le contraire dans son analyse (« rename par-dessus »).

**Certitude.** Certain sur la logique ; probable et intermittent pour le déclenchement en conditions réelles (Defender sur `%APPDATA%`).

**Test.** Simuler l'échec en verrouillant la cible.
1. Ouvrir la cible avec `FileAccess.open(cible, READ)`. Sous Windows, Godot ne partage pas la suppression, donc le renommage échoue.
2. Appeler `Sauvegardes.ecrire(...)`, relâcher le verrou, puis `lire_partie`.
3. Attendu : le contenu du NOUVEAU tmp est récupéré, ou au minimum un tmp plus récent et valide n'est pas supprimé.
4. Correctif : dans `_reparer`, comparer les mtimes et le contenu ; ne jamais supprimer un tmp valide plus récent que la cible.

### 5. Les erreurs des importeurs imbriqués passent inaperçues

**Code.** `scripts/monde.gd` `charger` (l.1894-1923).
- Le contrôle d'étape `e is bool and e == true` (l.1916-1919) ne capte que les erreurs du corps de premier niveau de chaque étape.
- En GDScript, une erreur d'exécution n'interrompt que la fonction courante, qui retourne `null`, et l'appelant continue.
- Une erreur dans `quetes.importer`, `ButinTables.importer`, `objets_vivants.importer` ou un `_importer_*` imbriqué fait donc échouer l'importeur appelé, tandis que l'étape appelante retourne `true`.
- `sauvegarde_bloquee` reste vide, et l'autosauvegarde suivante écrit l'état partiel. Après deux rotations, plus aucune copie saine ne subsiste.

**Certitude.** Probable : le mécanisme GDScript est certain, l'existence d'une donnée réelle qui fait planter un importeur ne l'est pas.

**Test.**
1. Ajouter dans `test_sauvegarde_robuste` une sauvegarde contenant, dans `quetes`, une valeur du bon type de premier niveau mais d'un mauvais type interne qui fait planter `quetes.importer` (par exemple un tableau à la place d'un dictionnaire dans une étape).
2. Vérifier `charger() == false` ou `sauvegarde_bloquee != ""`.
3. Aujourd'hui : `true` et `""` attendus.
4. Correctif : chaque importeur retourne un booléen et le propage, ou un compteur d'erreurs est relevé avant et après.

---

## P2

### 6. Coupure entre les deux renommages : la partie repart de zéro

- `_ecrire` renomme d'abord cible → `.bak`, puis tmp → cible.
- Si une coupure survient entre les deux, la cible est absente. Le tmp est souvent vide ou partiel sous NTFS, car `flush` n'est pas un `fsync`.
- `_reparer` (l.177-205) n'examine alors que les tmp quand la cible est absente : le `.bak` n'est consulté que si la cible est présente et illisible (« absente jamais ressuscitée »).
- `lire_partie` ne trouve rien. `monde._ready` (l.256-259) appelle `charger()`, qui traite le cas comme une nouvelle partie, et l'autosauvegarde fait tourner la rotation : le `.bak` sain est perdu au bout de deux sauvegardes.
- Le LOT_S affirme que la coupure de courant est couverte par le `.bak`. C'est faux pour cette fenêtre.

**Certitude.** Certain.

**Test.** Supprimer la cible, laisser un tmp de 0 octet et un `.bak` sain, puis appeler `lire_partie`. Attendu : le contenu du `.bak`.

### 7. Aucune validation de type avant la rotation

- `_ecrire` contrôle seulement que le tmp est un objet JSON (`lire_dict`), sans `valider_partie` (l.238-272).
- Un bogue d'exportation qui produit un type invalide (par exemple un nombre à la place d'un dictionnaire) est donc écrit. Le fichier précédent part dans `.bak`. La lecture rejette la cible et retombe sur le `.bak`, mais deux sauvegardes plus tard, les trois fichiers sont invalides.

**Certitude.** Certain.

**Test.** Appeler `ecrire` avec un dictionnaire de type invalide sur une partie saine. Attendu : refus, et la rotation n'a pas lieu.

### 8. `premier_libre` écrase un emplacement invalide mais récupérable

- `premier_libre` (l.64-68) s'appuie sur `valide()`. Un emplacement en JSON valide mais rejeté par `valider_partie` (version future, un champ au mauvais type) est considéré comme libre.
- `ecran_titre._lancer` (l.660-665) y crée alors une nouvelle partie, et la rotation détruit l'ancienne en deux sauvegardes.
- L'exe plus ancien est protégé par `version_max` (`ERR_UNAVAILABLE`), mais seulement si `version` est lisible.

**Certitude.** Certain.

**Test.** Écrire dans l'emplacement 1 un JSON avec `argent: "abc"` et laisser l'emplacement 2 vide. `premier_libre()` doit retourner 2.

### 9. Les échecs de sauvegarde sont silencieux

- `_suivre_autosauvegarde` (monde.gd l.1691-1700) : un échec ne produit qu'un `push_warning`, sans message HUD.
- `autosauvegarder` (l.1662-1679) efface la demande à la l.1666, AVANT les vérifications, donc un refus n'est pas retenté.
- `sauvegarder` (l.1705-1725) retourne tôt (mort, ou `ecriture_permise` faux) avant `_suivre_autosauvegarde(true)` (l.1711).
- `_notification` WM_CLOSE (l.1621-1623) ignore le résultat de `sauvegarder()`.
- `Jeu.quitter` (jeu.gd l.369-380) appelle `OS.kill` en version publiée.
- Cas typique : un fichier AUTO écrit par un exe plus récent donne `ERR_UNAVAILABLE` à chaque autosauvegarde, et le joueur joue des heures sans rien enregistrer.

**Certitude.** Certain.

**Test.** Placer dans l'emplacement un fichier `version: 9999`, forcer `autosauvegarder()`, puis vérifier qu'un avis HUD apparaît.

### 10. Invité : `.nouveau.json` est écrit mais jamais relu

- `sauvegarde_multi.gd` `chemin_personnage(nom, nouveau)` (l.94) et `monde.sauvegarder_personnage` (l.1833-1850) écrivent `.nouveau.json` quand `apport_personnage.ecriture_permise(nom)` (l.100-108) refuse le fichier principal.
- Aucun code ne le relit (vérifié par grep). Par conséquent, la progression d'un invité dont l'hôte n'a jamais confirmé (cas « sans_reponse » à l'expiration, `_envoyer` l.55-67) est perdue pour lui, même si elle est sur son disque.

**Certitude.** Certain.

**Test.** Simuler `sans_reponse` et sauvegarder, puis appeler `lire_personnage` au lancement suivant. Attendu : la version `.nouveau` est proposée ou fusionnée.

### 11. `test_sauvegarde_multi|--nouvelle` mal configuré

- `outils/tous_les_tests.sh` (`TESTS_ETENDUS`) lance ce test avec `--nouvelle`.
- Or `monde._ready` (l.256-259) saute `charger()` avec `--nouvelle` : les vérifications « relit l'ancienne sauvegarde » échouent donc forcément.
- LOT_T §6.1 et LOT_D y voient un défaut de format (« format ancien non relu ») ; LOT_S le déclare OK, lancé sans l'option.
- Le diagnostic qui figure dans BUGS_AND_RISKS est donc probablement un faux positif, et la vraie compatibilité n'est pas testée par la suite étendue.

**Certitude.** Certain (lecture). **Test.** Relancer sans `--nouvelle` et comparer.

### 12. La liste blanche EOS est inconditionnelle

- Le motif `epic-online-services-godot/` de `outils/erreurs_moteur_connues.txt` couvre toutes les lignes du greffon.
- Dans le dépôt principal (où le greffon EST présent), une vraie erreur EOS (connexion ou lobby) passe donc STRICT sans bruit.
- Il faudrait le restreindre aux messages « addon absent » (fichier ou GDExtension introuvable).

**Certitude.** Certain.

### 13. Monde léger sur des tests de sauvegarde et de butin

- 13 tests ont été basculés en `--monde=leger`, dont test_butin_corps, test_lacher, test_mode_butin et test_periode_test_equipement.
- LOT_L §5 dit justement de ne pas basculer ce qui touche à la sauvegarde.
- Le monde léger n'a ni village, ni crime, ni une partie des groupes. Ces tests ne vérifient donc plus l'exportation et l'importation d'un monde complet (`exporter_monde` l.1749-1777).
- La preuve d'équivalence (« empreinte du jeu normal identique », md5 7fdff0c7) porte sur le jeu normal, pas sur ce que voient ces tests.
- Il faudrait garder au moins une exécution complète de test_lacher et de test_butin_corps, par exemple en STRICT nocturne.

**Certitude.** Certain pour la bascule ; la perte de couverture effective reste à vérifier : lancer les 4 tests dans les deux profils et comparer le nombre de vérifications.

### 14. Les scripts d'outillage ne sont jamais compilés

- `outils/lot_t_commun.gd`, `stress_charge.gd`, `audit_memoire_cycles.gd` et `session_longue_solo.gd` ne passent que par `lot_t_outil.sh` ou `session_longue_solo.sh`.
- `empreinte_monde.gd`, `technical_audit/outils/sonde_echelle.gd`, `mesure_sauvegarde.gd` et de nombreux `mesure_*`, `galerie_*` et `generer_*` ne sont référencés par aucun `.sh`.
- C'est exactement le trou par lequel la fusion du lot J a cassé `lot_t_commun.gd` (`Palette.materiaux` supprimé), ce qui a tué la session de 8 h (JOURNAL 23:06).
- Par ailleurs, depuis le lot J, `nb_materiaux()` compte les matériaux VIVANTS (références faibles). Le critère d'`audit_memoire_cycles` (l.364) n'a donc plus le même sens et doit être revu.

**Certitude.** Certain.

**Proposition.** Ajouter une étape à la suite : `godot --headless --check-only -s <script>` (ou un chargement par `load()` dans un test unique) pour chaque `outils/*.gd` et `technical_audit/outils/*.gd`.

### 15. La session longue ne vérifie pas ses sauvegardes

- `outils/session_longue_solo.sh`/`.gd` tourne avec `--nouvelle --test-butin`, c'est-à-dire avec le sac de test complet, ce qui n'est pas représentatif.
- Les sauvegardes des l.672-687 ignorent leur résultat et ne sont jamais relues ni validées ; `--avec-f9` est désactivé par défaut.
- Ainsi, « 8 h sans incident » ne dit rien de la persistance sur la durée, et ne pouvait pas détecter le constat 1.
- Il faudrait relire chaque sauvegarde (`valider_partie` + rechargement dans une instance) et compter les dépouilles et sacs avant et après.

**Certitude.** Certain.

---

## P3

16. **Motif `Parameter "material" is null`** (liste blanche). La preuve « dummy headless » repose sur la ligne `at:` suivante, que le filtre ne contrôle pas : toute erreur réelle de matériau null passe. Il faudrait l'ancrer sur le contexte, avec un filtre sur deux lignes. Certain.
17. **Motif Jolt `Failed to correctly scale body ... PhysicalBone3D`.** Il couvre toute poupée de chiffon, pas seulement les gardes de l'arbitrage. Certain.
18. **Ordre des tests.** Le fichier de test est partagé : les `.bak`/`.bak2` laissés par un test influencent le suivant. Seul test_menu_titre a été isolé (LOT_V §1). Tout test qui écrit un fichier illisible peut encore rendre la suite dépendante de l'ordre. Il faudrait que `test_sauvegarde_robuste` et les autres nettoient tmp, `.bak`, `.bak2` et `.corrompue`. Probable.
19. **Égalité dans `plus_recent`.** La résolution du mtime est d'une seconde ; préexistant. Certain.
20. **`.corrompue` n'a qu'une génération**, écrasée à chaque réparation (l.145, l.295-302). Certain.
21. **INF dans les anciennes sauvegardes.** `nombre_fini` les rejette désormais, alors qu'elles étaient acceptées avant. Une vieille partie qui contient `1e99999` au niveau supérieur bascule sur le `.bak`, ou est refusée. Rare. Certain.
22. **`OS.kill` sans attendre le fil.** Après une sauvegarde refusée (joueur mort, `menu_pause.gd` l.170-191), il n'attend pas le fil d'autosauvegarde. Une autosauvegarde en cours peut être tuée, avec récupération par tmp ou `.bak`, sauf les cas 4 et 6. Probable.
23. **Coût à l'écran titre.** Nombreux `lire_partie` et `get_files_at` par emplacement, et chacun peut réécrire des fichiers. Certain, impact faible.
24. **`sauvegarde_valide` sur une copie externe** (`restaurer_copie`, jeu.gd l.297-308). Elle lance désormais `reparer` sur la copie de secours de l'utilisateur, qui est donc modifiée par une simple lecture. Certain.
25. **Format.**
    - Lot J : le filtre des marques `lache:` vides dans `ButinTables.exporter` (l.309-312, également utilisé par l'instantané coop, monde.gd l.2026) est cohérent ; risque faible.
    - Lot D : `morts_purges` a une sémantique équivalente à l'ancienne. Les identifiants de morts (`tertre`/`grotte`) grossissent toujours sans borne, comme avant.
    - Les importeurs (`importer_monde` l.1926-1954, `objets_vivants.importer`) restent tolérants : les anciennes sauvegardes sont relues.
    - Pas de régression de format constatée hors constat 1.

---

## Verdict du lanceur de suite

- La regex du verdict par défaut de `tous_les_tests.sh` est inchangée ; STRICT, SUITE et HORODATE ne font qu'ajouter des contrôles.
- `test_sauvegarde_robuste` couvre bien la rotation, la corruption, les types, la concurrence, NaN et la version future.
- Il ne couvre pas :
  - l'avis au joueur (constat 2) ;
  - `plus_recent` après une réparation (3) ;
  - un renommage refusé avec une cible lisible (4) ;
  - les erreurs imbriquées (5) ;
  - la cible absente avec un `.bak` sain (6) ;
  - `premier_libre` sur un emplacement invalide (8) ;
  - les sacs lâchés après rechargement (1).
