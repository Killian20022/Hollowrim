# E — Sauvegardes, génération procédurale, couverture de tests (phase 1, constat)

Auditeur E, 2026-12-03. Worktree `nordique_audit` @ 6fe6c391. **Aucun fichier du jeu modifié, Godot NON lancé** (banc de référence en cours).
Toutes les affirmations ci-dessous viennent de la lecture du code (fichier:ligne) ou de journaux existants (chemins donnés).
Ce qui exige une exécution est marqué **[À PROUVER EN PHASE 4]** avec le test prévu en §4.

Fichiers lus en entier ou par fonctions : `scripts/monde.gd` (1530-1940, 1290-1460, 80-290), `scripts/sauvegardes.gd`, `scripts/rpg/migration.gd`,
`scripts/jeu.gd` (150-383), `scripts/reseau/sauvegarde_multi.gd`, `scripts/reseau/apport_personnage.gd`, `scripts/ecran_titre.gd` (90-120, 810-1020),
`scripts/menu_pause.gd` (165-190), `scripts/lancement.gd`, exporter/importer de `butin_tables.gd`, `objets_vivants.gd` (505-1060), `objet_vivant.gd` (148-160),
`marchand.gd`, `quetes.gd` (importer, signaler), `faune.gd`, `crime.gd` (exporter/restaurer), `vie/vie.gd`, `inventaire.gd`, `butin.gd` (restaurer),
`draugr.gd` (985-1050, 1170, 1646), `lacher.gd:44`, `tertre.gd` (300-330, 670-750), `donjon_kit.gd` (175-195), `grotte_jeu.gd` (100-150, 560-640),
`vegetation.gd` (40-110), `zone_biome.gd` (30-45), `villageois.gd` (280-290), graines de 25 scripts de génération ; `outils/tous_les_tests.sh`,
`outils/test_determinisme_monde.gd`, `test_autosave.gd`, `test_sauvegarde.gd`, `test_sauvegarde_multi.gd` (en-tête), `session_longue.gd/.sh`,
`audit_bot_combat.gd`, `scripts/pilote_lancement.gd` ; journaux `nordique_integ_1123/captures/tests/*.log` (dernière suite complète conservée, 2026-11-23/24).

---------------------------------------------------------------------------------------------------------------------------------

## 1. SAUVEGARDES

### 1.1 Chemin réel (ce qui existe et qui est BIEN)

- Format : un JSON unique par emplacement (`user://sauvegarde.json` = emplacement 1, `_2`, `_3`, `_auto`), monde + personnage de l'hôte fusionnés
  (`SauvegardeMulti.fusionner`, sauvegarde_multi.gd:44). Taille mesurée sur les fichiers du joueur (stat seulement, contenu non lu) : 8,9 à 15,9 Ko.
- `Sauvegardes.ecrire` (sauvegardes.gd:77-98) : écrit `<cible>.tmp`, vérifie `get_error()`, **relit et re-parse le .tmp**, puis renomme sur la cible.
  Un contenu illisible n'écrase donc jamais une bonne sauvegarde (testé : test_autosave.gd:39-43).
- Autosauvegarde (monde.gd:1610-1626) : export + `JSON.stringify` **figés sur le fil principal** (aucun dictionnaire du jeu n'est lu par le fil) ;
  seule l'écriture du texte part dans `WorkerThreadPool`. Pas de course « dictionnaire modifié pendant la sérialisation ». Mesuré (docs/OPTI_2026-11-20_saccades.md:33,71) :
  15-25 ms synchrone, 3,4-4,8 ms sur le fil principal en asynchrone.
- Garde-fous : pas d'autosauvegarde en combat, mort, dialogue, pause, monde pas prêt (monde.gd:1594-1598) ; jamais pendant `--capture`.
- Version : `"version": Migration.VERSION` (=2), migration v1→v2 pure et testée (test_migration_v2, deux processus). Version future : lue « au mieux » avec avertissement.
- Copie de secours horodatée (10 gardées) après chaque sauvegarde MANUELLE, écrite en .tmp + renommage (jeu.gd:221-258) ; restauration depuis l'écran titre,
  l'ancienne locale gardée en `.corrompue` / `.avant_restauration` (jeu.gd:300-311).
- Écran titre : « Continuer » et « Charger » refusent un fichier qui ne parse pas en Dictionary (ecran_titre.gd:103, 553, 833 ; jeu.gd:283-289).
- Invités coop : fichier `personnages/<nom>.json` (sauvegarde_multi.gd:100-117), nom assaini, validation côté hôte (types, plafonds, objets inconnus, NaN, DISTANCE_MAX 20 km).
- Importeurs globalement défensifs (`d.get(clé, défaut)`, `is Dictionary`) — crime.gd:1290-1304, butin_tables.importer, marchand.importer, quetes.importer sont propres.

### 1.2 Constats

Format : `ID | Px | fichier:ligne | cause | reproduction | conséquence | correction minimale | preuve`

**E-01 | P0 | monde.gd:1571-1573 + monde.gd:229-251 (+ lancement.gd:38-43, jeu.gd:372-379)**
Cause : `_notification(WM_CLOSE_REQUEST)` appelle `sauvegarder()` sans tester `pret` ni « partie déjà relue ». Pendant l'écran de chargement d'une partie
continuée, entre `_grotte_acces()` (l.229, dernier objet dont dépend `exporter_monde`) et `charger()` (l.250-251), le monde est complet mais encore NEUF
(sac vide, position de départ, quêtes à zéro, `ButinTables/Marchand/Stockage/ObjetsVivants.reinitialiser()` l.246-249). Plusieurs `await _souffle()` /
`await Dallage.poser` / `await AbordsProps.creer` laissent passer les évènements fenêtre dans cet intervalle. Avant l.229 l'export plante sur `tertre`
null (pas d'écriture) ; après l.251 l'état est relu (correct).
Reproduction : Continuer → fermer la fenêtre (croix / Alt+F4) pendant la fin de l'écran de chargement. En exporté, `Lancement` tue ensuite le processus (`OS.kill`).
Conséquence : l'emplacement actif est **remplacé par une partie neuve** ; secours désactivé par défaut (`dossier_secours: ""`, jeu.gd:78) → perte totale de progression.
Correction : `if not pret or not _partie_relue: return false` en tête de `sauvegarder()` (drapeau posé à la fin de `charger()` / d'une nouvelle partie).
Preuve : lecture du code ; **[À PROUVER EN PHASE 4]** test T-S7 (fermeture simulée à chaque `_souffle` du chargement, comparer le fichier avant/après).

**E-02 | P0 | apport_personnage.gd:62-73, 97-105 ; monde.gd:1658-1659, 1751-1760**
Cause : si l'hôte ne répond pas en 12 s (`DELAI_REPONSE`, l.16 — or l'hôte bloque sa boucle ~13 s pendant sa propre construction, monde.gd:105) ou refuse
(« trop volumineux »…), l'invité joue avec un personnage NEUF (`etat` = "sans_reponse"/"refuse") ; ensuite `_sur_hote_perdu`, `_sur_deconnecte`
(l.99, 104) **et** toute sauvegarde normale (F5, menu, fermeture, autosauvegarde → `sauvegarder_personnage`) écrivent ce personnage neuf sur
`personnages/<nom>.json`. Aucune copie de secours des personnages.
Reproduction : invité rejoint un hôte lent / refus → se déconnecte ou quitte.
Conséquence : le vrai personnage de l'invité (niveau, sac, sorts) est écrasé.
Correction : n'écrire le fichier personnage que si `etat == "ok"` OU si aucun fichier n'existait ; sinon écrire `<nom>.nouveau.json` ; garder un `.bak` du précédent.
Preuve : lecture du code (conditions explicites `etat in ["ok", "sans_reponse", "refuse"]`) ; **[À PROUVER]** T-S9.

**E-03 | P1 | sauvegardes.gd:94-97 (+ moteur Godot `DirAccessWindows::rename`)**
Cause : le « renommage atomique » n'est pas atomique sous Windows : Godot 4 (à confirmer dans la source 4.7.2) supprime la cible puis appelle `MoveFileW`
(pas `MOVEFILE_REPLACE_EXISTING`/`ReplaceFileW`) ; la branche de repli l.95-97 fait explicitement `remove` puis `rename`. Fenêtre : cible absente, seul le `.tmp` existe.
Aucun code ne récupère un `.tmp` orphelin au chargement (`sauvegarde_valide` / `charger` ne regardent que la cible).
Reproduction : tuer le processus (ou coupure) entre suppression et renommage — fenêtre de quelques µs à ms ; plus large si l'antivirus / OneDrive verrouille le fichier.
Conséquence : emplacement « vide », « Continuer » grisé, la prochaine partie neuve choisit cet emplacement (`premier_libre`, sauvegardes.gd:63-67) et écrase le `.tmp`.
Correction : (1) au chargement / au titre : si cible absente ou illisible et `.tmp` valide → le promouvoir ; (2) rotation locale `cible → .bak` puis `.tmp → cible`, lecture de secours du `.bak`.
Preuve : code du jeu ; comportement moteur **[À PROUVER]** T-S1 (écriture interrompue simulée) + lecture de `drivers/windows/dir_access_windows.cpp` 4.7.2.

**E-04 | P1 | sauvegardes.gd:79-84, jeu.gd:251-258 — pas de vidage disque (fsync)**
Cause : `FileAccess.close()` ne fait pas `FlushFileBuffers` ; le renommage (métadonnées NTFS journalisées) peut être durable avant les données.
Conséquence : coupure de courant / écran bleu juste après une sauvegarde → fichier de la bonne taille rempli de zéros, ou vide → « illisible ». Sans secours local (E-05), perte.
Correction : rotation `.bak` (E-03) suffit en pratique ; la lecture retombe sur `.bak`. Pas de fsync natif accessible en GDScript.
Preuve : API Godot ; non reproductible en test automatique (documenter comme risque résiduel).

**E-05 | P1 | jeu.gd:78, monde.gd:1667-1669 — aucune sauvegarde de secours par défaut**
Cause : la copie de secours n'existe que si le joueur choisit un dossier (défaut `""`), seulement après une sauvegarde MANUELLE (jamais l'automatique,
jamais la sauvegarde de fermeture quand l'emplacement actif est l'automatique — cas fréquent puisque « Continuer » prend le plus récent, ecran_titre.gd:99-101).
Conséquence : un seul exemplaire de la progression sur disque dans la configuration par défaut.
Correction : garder TOUJOURS N=2-3 générations locales (`.bak1`, `.bak2`) dans user:// ; le dossier externe reste une option.
Preuve : code.

**E-06 | P1 | monde.gd:1797-1837, 1846-1881 — chargement non transactionnel, types non validés**
Cause : `charger()` enchaîne ~25 importeurs sans validation de schéma ; plusieurs affectations typées plantent sur un type inattendu :
monde.gd:1846 `var j: Dictionary = d.get("joueur", {})`, :1847 `var p: Array`, :1878 `var parles: Array`, faune.gd:470, marchand.gd:361, progression.gd:458-470,
disposition.gd:80, rangs.gd:376, inventaire.gd (`objets`), objets_vivants.gd:718 (`var st: Dictionary = etats.get(...)` + indices `p[0..6]` non vérifiés),
butin.gd:199-211 (`e["pos"]` supposé de taille 3 — vérifié à l'import, OK). Une erreur GDScript interrompt la fonction : les importeurs suivants ne s'exécutent pas.
Reproduction : sauvegarde éditée / ancienne / migration boguée avec `"joueur": null` ou `"faune": {"tues": []}`.
Conséquence : monde à moitié relu (personnage relu, monde neuf ou l'inverse) PUIS écrit par la prochaine autosauvegarde / fermeture → corruption silencieuse durable.
Correction : valider le dictionnaire migré AVANT tout import (réutiliser `SauvegardeMulti._nettoyer` + validateurs existants, qui ne servent aujourd'hui qu'aux invités) ;
en cas d'échec : ne rien importer, renommer en `.corrompue`, proposer `.bak`. Interdire toute sauvegarde si le chargement a échoué.
Preuve : code ; **[À PROUVER]** T-S3 (clés manquantes / types faux).

**E-07 | P1 | monde.gd:1323 et 1343 — identifiants dépendant de l'ordre de création**
Liste exhaustive des identifiants persistés et de leur origine :
| Identifiant | Source | Stable ? |
|---|---|---|
| draugrs de surface `guerrier_0, sbire_1, sbire_2, guerrier_3, sbire_4` | monde.gd:1323 `"%s_%d" % [type, draugrs.size()]` via DRAUGRS_SURFACE (1365-1371) | **NON** : dépend de tout ce qui est inscrit dans `draugrs` avant (la faune y inscrit/retire ses bêtes, faune.gd:38/297/316) et de l'ordre du tableau. `draugrs.size()` peut DIMINUER (faune `erase`) → un id déjà pris peut être redonné et écraser l'entrée du dictionnaire. test_sauvegarde dépend lui-même de `sbire_4`. |
| ennemis `creer_ennemi` sans `ident` | monde.gd:1343 `basename_N` | NON (latent : tous les appels actuels passent un ident) |
| `draugrs_morts` du donjon / de la grotte | donjon_kit.gd:185 « identifiant FIXE obligatoire », grotte_donnees `bandit_N` | oui |
| boss `svanhild`, gardes `svanhild_garde_k` | tertre.gd:1066, draugr.gd:1041 | oui |
| objets vivants `lieu:genre:k` | objets_vivants.gd:540 (k = rang parmi les objets du même genre dans la liste du lieu) | **NON** : ajouter/retirer/réordonner un objet de décor décale pris/déplacés/cassés sur un autre objet |
| lieux d'objets vivants `pv_pq_rondin_-37_1_18`… | coordonnées arrondies dans le nom (journal test_cassables_partout) | fragile : bouger d'1 m change l'id |
| cassables crypte `préfixe:genre_x_y_z` (×10) | crypte_decor.gd:608 | fragile (y inclus) |
| corps fouillables `ennemi:<ident>` | draugr.gd:1646 | hérite de l'instabilité ci-dessus |
| sacs lâchés `lache:<unix>_<µs>` | lacher.gd:44 | unique, mais jamais purgé (E-11) |
| faune `faune_%03d_%d`, `tues` par slot entier | faune.gd:296, 466 | NON si data/vie/faune.json ou sa graine change (slots redistribués) |
| contenants `ButinTables.graine(id)` | butin_tables.gd:104 | oui si l'id du contenant est fixe |
| quêtes/étapes `etat[id] = index d'étape` | quetes.gd importer | fragile : insérer une étape dans data/quetes.json décale l'index |
| télékinésie réseau `p:<chemin de nœud>` | telekinesie.gd:1068-1074 | NON (noms auto `@Node3D@123` différents entre machines) — réseau, pas fichier |
Reproduction : ajouter un draugr en tête de DRAUGRS_SURFACE, ou un objet de décor dans un intérieur, puis charger une ancienne sauvegarde.
Conséquence : morts qui ressuscitent / mauvais ennemi supprimé, objets pris qui réapparaissent ou autres qui disparaissent ; avec des morceaux chargés
dans un ordre variable (carte agrandie), les ids changent **à chaque session** et entre hôte et invités (instantané `morts` de rejoindre, monde.gd:1891-1906).
Correction : ids explicites dérivés de données stables (`"surface:%s" % nom_du_poste`, `"%s:%s" % [lieu, id_stable_dans_les_données]`), `assert` dans
`creer_draugr/creer_ennemi` si `ident` absent hors tests ; table d'alias dans Migration pour les anciens ids.
Preuve : code + journal `nordique_integ_1123/captures/tests/test_cassables_partout.log` (ids `halle:q_tonneau:0`, `pv_pq_rondin_-37_1_18`).

**E-08 | P2 | monde.gd:1617-1622, 1552, 1571-1573, menu_pause.gd:182-189 — deux écritures du même .tmp**
Cause : quand l'emplacement actif est l'automatique (« Continuer » sur l'autosauvegarde), la fermeture / « Retour au titre » écrit `_auto.json` en
synchrone alors qu'une autosauvegarde en fil peut écrire le même `_auto.json.tmp`. En exporté, `Jeu.quitter` tue le processus sans passer par
`_exit_tree` → `_suivre_autosauvegarde(true)` n'est jamais appelé.
Conséquence : au pire « Sauvegarde impossible » à la fermeture (le .tmp de l'un supprimé par l'autre) → perte des dernières minutes ; la relecture JSON
empêche la corruption. Probabilité faible (fenêtre ~10-20 ms).
Correction : `_suivre_autosauvegarde(true)` au début de `sauvegarder()` ; .tmp à nom unique.
Preuve : code ; **[À PROUVER]** T-S6.

**E-09 | P2 | objets_vivants.gd:665-668 + objet_vivant.gd:148-160 — l'export MODIFIE le jeu**
Cause : `ObjetsVivants.exporter()` appelle `o.endormir()` sur tout objet éveillé : `freeze = true`, vitesses à zéro.
Conséquence : à chaque autosauvegarde (porte, quête…), un objet en chute ou lancé reste figé en l'air ; l'aller-retour sauvegarde→chargement n'est pas pur.
Correction : exporter `transform` sans endormir (ou n'exporter que les objets déjà endormis + dernière position stable).
Preuve : code ; **[À PROUVER]** T-S5 (objet lancé puis autosauvegarde).

**E-10 | P2 | jeu.gd:283-289, migration.gd:24-26 — validation minimale, version future rétrogradée**
`sauvegarde_valide` = « parse en Dictionary » seulement ; aucune clé/valeur vérifiée. Version future « lue au mieux » puis réécrite en v2 par la prochaine
sauvegarde (clés inconnues perdues) : un ancien exe peut détruire une partie d'un exe plus récent. Sous-versions présentes mais jamais lues (`crime.v`, `vie.v`).
`VERSION_PERSONNAGE` (sauvegarde_multi.gd:15) écrit, jamais vérifié ; `Migration.migrer` non appliqué au fichier personnage.
Correction : refuser d'écrire par-dessus une sauvegarde de version > VERSION (proposer un autre emplacement) ; migrer aussi le fichier personnage.

**E-11 | P2 | croissance du fichier (listes jamais purgées)**
Linéaire en contenu (pas exponentielle), mais sans aucune purge : `ObjetsVivants.etats` garde `casse`/`p` pour toujours ET les états d'objets
inexistants (objets_vivants.gd:662, « not vivants.has(ident) » = conservé) → les ids orphelins (E-07) s'accumulent ; `quetes.vus` enregistre TOUS les
évènements (`tue:faune_…`, `ramasse:…`, quetes.gd:187) ; `ButinTables.pilles` (tous les contenants ouverts, à 1 km² : milliers), `corps` + `restes`,
sacs `lache:*` ; `crime.morts`, `crime.voles`, `lieux_vus`. Aujourd'hui 15 Ko ; à 1 km² / 5 km² avec contenants par morceau : estimer 100 Ko-1 Mo, 
`JSON.stringify(…, "\t")` + relecture complète sur le fil principal à chaque autosauvegarde (export ~3 ms aujourd'hui, croît avec).
Correction : purge des états d'ids inconnus après une version de contenu, `pilles` par morceau, réapparition des contenants (déjà prévue ?), sortie sans indentation.

**E-12 | P2 | monde.gd:1653-1655 — mort = progression perdue depuis la dernière sauvegarde**
`sauvegarder` refuse si `joueur.mort` (choix de design, cohérent avec l'autosauvegarde) ; mais la fermeture pendant l'écran de mort ne sauvegarde rien
non plus : à documenter comme comportement voulu, pas un bug.

**E-13 | P2 | données à virgule non finies [À PROUVER]**
Si une valeur exportée devient NaN/INF (position du joueur après un bug physique, heure), `JSON.stringify` produit (à vérifier en 4.7.2) un texte non-JSON
→ la relecture l.89 refuse → **toutes** les sauvegardes échouent jusqu'à la fin de la session (seul un `push_warning` et un avis « Sauvegarde impossible »).
Correction : assainir les flottants à l'export (`is_finite`), test T-S8.

**E-14 | P3 | persistance absente (par conception, à valider)** : ennemis vivants (PV, position) remis au poste ; cadavres non sauvegardés (seul le
contenu fouillable) ; météo non sauvegardée (meteo.gd a un exporter réseau seulement) ; portes intérieures et mécanismes déduits des évènements `meca:`.
Pas de crash ni de duplication identifiés, mais à l'échelle d'une grande carte il faudra une persistance PAR MORCEAU (§2.3).

**E-15 | P3 | user:// encombré** : 276 fichiers `sauvegarde_test_<hash>.json` (+ `.corrompue`), 25 `relance_*.cfg`, 8 dossiers `personnages_test_*`
dans `%APPDATA%/Hollowrim` (un par worktree, jamais supprimés). Sans effet sur le joueur ; nettoyage d'outillage.

### 1.3 Ce qui n'a PAS pu être mesuré
Temps de chargement de `charger()` (synchrone, non chronométré), taille du fichier après une longue partie (pas de partie longue disponible),
comportement exact de `rename_absolute` sous Windows 4.7.2, sortie de `JSON.stringify(NAN)`. Tous prévus en §4.1.

---------------------------------------------------------------------------------------------------------------------------------

## 2. GÉNÉRATION PROCÉDURALE

### 2.1 Inventaire (graine, consommation, dépendances)

| Système | Fichier | Graine / RNG | Dépendance d'ordre | Compatible « graine + morceau » ? |
|---|---|---|---|---|
| Relief | monde.gd:485-577 `_hauteur_brute` + aplanissements | 2 FastNoiseLite (7, 11), formules analytiques en coordonnées absolues | aucune | **oui** (pure) mais coût linéaire en nombre d'aplanissements (chaque appel parcourt village, chemins, fermes, tumulus…) ; non thread-safe tant qu'elle lit des nœuds |
| Textures de base | monde.gd:116,135-139 | `monde.rng.seed = 1234`, 1ers tirages | consommateur n°1 de `monde.rng` | indifférent (globales) |
| Cercle runique | cercle_runique.gd:3,66 | `monde.rng` | « ne pas changer l'ordre » | non |
| Forêt (1500 sapins), couvre-sol (900) | vegetation.gd:45-104 | `monde.rng` séquentiel, **échantillonnage par rejet** sur ±116 m | chaque exclusion (chemin, village, tumulus) change le NOMBRE de tirages → toute la forêt ET tout ce qui suit (rochers) se re-mélange si on déplace un chemin ou une maison | **non** : à refaire en grille de cellules `rng.seed = hash(graine, cx, cz)` |
| Rochers (160) | rochers.gd:4,31 | `monde.rng` (après la forêt) | idem | non |
| Forêt de la zone témoin, sous-bois, détails du sol, traces, compo du tertre | vegetation.gd:185, sous_bois.gd, details_sol.gd, sol.gd, abords_tumulus.gd | `ZoneBiome.graine(nom)` (zone_biome.gd:37) propre au système | séquentielle DANS le système | partiel : graine par système, pas par cellule ; `alea_pos(x,z)` (zone_biome.gd:41) est déjà le bon outil (hachage de position sans RNG) |
| Rues / abords / mobilier du village | rues_village.gd, abords_village.gd, mobilier_village.gd | graines fixes (8801, hash("rues_village"), sous-graines `rng.randi()` chaînées) | sous-graines dépendent de l'ordre des segments | moyen : par segment si l'ordre des segments est figé |
| Bâti / intérieurs | village.gd (99, 7707, 4242, `graine`), batiments_ouverts.gd `id.hash()` | par bâtiment (`id.hash()`) | faible | **oui** pour le bâti ouvert ; objets vivants des intérieurs : ids d'ordre (E-07) |
| Eau du village | eau_village.gd 3712, hash("gue_c7c") | fixe | — | oui |
| Arrière-plan 150-2500 m | arriere_plan.gd 4141, 99, 2718, 31337 | fixe, centré (0,0) | — | à recentrer par morceau |
| Grotte | grotte.gd `def.graine/bruit`, grotte_kit.gd | données | séquentielle par grotte | oui (une grotte = un lieu) |
| Crypte / donjon | donjon_kit.gd:… `graine*100003 + id.hash()`, crypte_v2.gd `hash(Vector3i(pos*10))`, crypte_decor.gd 7007/4242/9157 | par module / par position | faible | **oui** |
| Faune (territoires, ~44 points) | faune.gd:8 `ZoneBiome.graine("faune")` | tirés sur toute la carte au démarrage | slots = index dans la liste | non : territoires par morceau |
| Comportement des bêtes/PNJ/ennemis | bete_quat.gd, draugr.gd, villageois.gd, garde_village.gd | **`randf()/randi()` GLOBAUX** (372 appels dans 67 fichiers, majorité FX/IA) | hôte ≠ invités | sans importance si l'hôte fait autorité ; **mais** bete_quat.gd:154 `{"pieces": randi_range(0,3)}` = butin non déterministe |
| Habitants (cap, délais) | villageois.gd:284-288 | `hash(id) ^ hash(position arrondie)` | — | oui (mais dépend de la position de départ) |
| Butin des contenants | butin_tables.gd:104 `hacher("%d:%s" % [graine_monde, id])` | par id | — | **oui** (modèle à généraliser) |
| Corps/vêtements des PNJ | humain.gd, realisme_pnj.gd, cache_persos | pas de RNG global trouvé à la création ; cache disque signé | — | oui |
| Audio procédural | monde.gd:2063-2072, meteo.gd:494 | `randf()` global | — | sans importance |
| Divers non déterministes | crochetage.gd:67 (`Time.get_ticks_usec`), reseau_corps.gd:110 (`Time.get_ticks_msec`) | horloge | — | voulu (gameplay / réseau) |

### 2.2 Ce que couvre réellement `outils/test_determinisme_monde.gd` (82 lignes)
- Textures de la palette (6 appels) et **état de naissance des villageois** (rotation, allure, délais, étape de métier), générés deux fois avec deux
  graines globales différentes (`seed(111)` / `seed(999)`).
- **Ne couvre PAS** : relief, forêt, rochers, sous-bois, village/bâti/rues/abords, intérieurs, grotte, crypte, faune, butin, PNJ/corps/vêtements, eau,
  arrière-plan, carte de sol. Le commentaire annonce les gardes du village : ils ne sont pas testés.
- **N'est pas dans `tous_les_tests.sh`** (absent de la liste) : il ne tourne jamais automatiquement.
- Il compare deux générations DANS LE MÊME PROCESSUS : il ne détecte ni un `hash()` instable entre processus, ni une dépendance à l'ordre des nœuds.

### 2.3 Pour une carte en morceaux et des invités identiques
1. Remplacer toute consommation de `monde.rng` par `rng.seed = hash([GRAINE_MONDE, systeme, cx, cz])` par cellule (20 m comme instanciation.gd:8,
   ou 80 m comme docs/SOCLE_TECHNIQUE.md) ; supprimer l'échantillonnage par rejet à nombre de tirages variable (tirer N candidats fixes par cellule, filtrer après).
2. `hauteur(x, z)` pure et sans nœuds (déjà analytique) + index spatial des aplanissements (aujourd'hui liste parcourue en entier).
3. Ids persistés = `systeme:cx:cz:indice_dans_la_cellule` ou id de données — jamais `size()` ni rang global.
4. Butin d'ennemi/bête via `ButinTables.graine("ennemi:"+id)` au lieu de `randi_range`.
5. Persistance par morceau : `{morceau: {pilles, objets, morts}}` pour ne charger que ce qui est proche.
6. Recentrer arrière-plan / `carte_rect` du shader / bornes ±116-120 (liste en 00_rapports_prealables.md §A).

---------------------------------------------------------------------------------------------------------------------------------

## 3. COUVERTURE DE TESTS

### 3.1 Faits
- `outils/tous_les_tests.sh` : **163 entrées, 162 tests distincts** (`test_chargement` deux fois : `--nouvelle` et `--etale`), tous en `--headless --fixed-fps 60`
  sauf 3 en temps réel (ragdoll), 2 essais pour ceux-là seulement. Délai 240 s (600-900 s pour 4 tests). Liste complète en annexe A.
- `outils/test_*.gd` : **235 fichiers** → **73 tests hors de la suite**, dont `test_determinisme_monde`, `test_sauvegarde_multi`, `test_relief`, `test_meteo`,
  `test_eau`, `test_son`, `test_torche`, `test_feu_v2`, `test_lieux`, `test_resilience`, `test_rejoindre`, `test_pvp`, tous les tests réseau / coop
  (lancés par 30 scripts `outils/test_*.sh` + `test_tout_reseau.sh`, à deux processus) et `test_biome`/`test_menus`/`test_gel_cache_persos` (option `AVEC_FENETRE=1`).
- **Verdict trop permissif** (tous_les_tests.sh:205) : seuls code de sortie, `SCRIPT ERROR`, `ÉCHEC`/`ECHEC`/`ECHECS : n` comptent. Les `ERROR:` du moteur sont ignorées.
  Dans la dernière suite complète conservée (`nordique_integ_1123/captures/tests`, 157 journaux, 2026-11-23/24) : **119 journaux contiennent des `ERROR:`**,
  **130 des fuites à la sortie** (RID, ObjectDB, ressources). Les plus fréquentes : `Parameter "m" is null` (260), `Attempting to use an uninitialized RID` (227),
  `Parameter "material" is null` (70), `Parameter "mem" is null` (78), RID Jolt fuités (94 journaux). Ce sont des erreurs silencieuses que la suite déclare « OK ».
- Journaux : la suite écrit dans `captures/tests/` du worktree, écrasés à chaque passage ; **aucun journal d'une suite complète postérieure au 2026-11-24**
  n'existe dans les worktrees (nordique_feux_v2 et nordique_meteo_v2 : 2 journaux chacun, 2026-12-02). Les « échecs connus » de 00_rapports_prealables.md
  ne sont donc vérifiables qu'en relançant.

### 3.2 Échecs connus / intermittents — cause probable (NON prouvée : journaux de l'échec absents)
| Test | Dernier journal | Ce qu'il montrait | Cause probable |
|---|---|---|---|
| test_arme_deux_mains | integ_1123, 2026-11-23 | `ECHEC claymore_longue : coup 1 (c2_a) touche le mannequin à 1,7 m (0 touche)` + RID non initialisés, 125 ObjectDB fuités | portée/tracé du coup 1 de la claymore après les reprises de gestes (55e66456, 582125fd du 12-02 a modifié le test) : critère ou geste |
| test_coups_tps | integ_1123 (KO par l'expression du verdict) | toutes les lignes visibles OK ; 130 ObjectDB fuités | probablement un `ECHEC` plus bas sur la claymore/hache (mêmes gestes v2 du 11-26, d9a844da) |
| test_combat_epee | integ_1123 passait | `Parameter "m" is null`, `Condition "!F"` (ressource manquante) | test non modifié depuis le 2026-11-04 alors que combo, gestes, recul du viewmodel ont changé plusieurs fois : attentes périmées (tracé, 30/60/144 i/s) |
| test_vie | integ_1123 passait | — | compte en dur de civils (« 18 civils », « 16 en soirée ») non mis à jour depuis le 11-11 alors que habitants/métiers ont évolué |
| test_shaders_sans_discard | integ_1123 passait | — | nouveaux shaders transparents avec `discard` (météo v2, PixelFX, eau v2) ajoutés plus vite que la liste blanche (commits 23d9ddd5, f6df1de9 = rattrapages) |
| test_escaliers_village (intermittent) | passait | — | trajectoire physique au pas fixe (montée/descente chronométrée, seuils de temps) sensible à la charge et à Jolt |
| test_cassables_partout (intermittent) | passait | 970 objets physiques, 742 meubles | réveil/sommeil Jolt dépendant du temps réel et de l'ordre ; RID fuités ; aucun nouvel essai prévu (pas dans TEMPS_REEL) |

### 3.3 Systèmes → tests → trous
| Système | Tests dans la suite | Trous majeurs |
|---|---|---|
| Sauvegarde solo | test_sauvegarde, test_autosave, test_migration_v2, test_coffre_l1, test_objets_uniques, test_sortie, test_menu_titre + clauses « sauvegarde » de ~15 tests | écriture interrompue, `.tmp` orphelin, JSON tronqué/corrompu au chargement réel, types faux, clés manquantes, ids inconnus, aller-retour octet pour octet, **chemin asynchrone du jeu** (`autosauvegarder(true)` jamais testé : les tests appellent la version synchrone), fermeture pendant le chargement (E-01), version future |
| Sauvegarde coop / invités | aucun (test_sauvegarde_multi hors suite) | E-02 (personnage écrasé), migration du fichier personnage |
| Génération / déterminisme | test_vegetation_biome, test_chemin_biome, test_collisions_biome, test_chargement (caches signés) | test_determinisme hors suite et partiel ; aucune empreinte relief/forêt/rochers/village/grotte/crypte entre DEUX processus |
| Terrain / relief | test_filet, test_escaliers_village, test_accessibilite_village | test_relief hors suite ; bornes ±120 non testées |
| Combat / magie / ennemis / RPG / quêtes | ~95 tests | bonne couverture fonctionnelle ; peu de tests de charge (nombreux ennemis, projectiles, cadavres accumulés) |
| PNJ / vie | 11 tests | navigation longue durée, accumulation |
| Réseau / coop | **0 dans la suite** (30 scripts séparés) | jamais lancés par la suite de fusion |
| Météo, eau, feu, torche, son, PixelFX | test_critters, test_liquides, test_musique | test_meteo, test_eau, test_feu_v2, test_torche, test_son, test_pixel_fx* hors suite |
| Mémoire / fuites | aucun | les fuites à la sortie sont ignorées ; aucun test de chargement/déchargement répété (intérieurs, crypte, grotte) avec relevé de nœuds/mémoire |
| Performance | banc_perf (option AVEC_BANC), banc_fps_exe.sh | pas dans la suite ; pas de seuil de pic d'image dans les tests |
| Stabilité prolongée | session_longue.sh (coop, ~5,6 min de phases, ETAT toutes les 5 s : FPS, mémoire statique) | aucune session 30 min / 1 h / 4 h / 8 h ; pas de nœuds, d'orphelins, de VRAM, de comptage d'erreurs |
| Morceaux / streaming | sans objet (le système n'existe pas) | tout |

---------------------------------------------------------------------------------------------------------------------------------

## 4. PRÉPARATION DE LA PHASE 4 (tests à écrire)

### 4.1 Sauvegardes (toutes sur le fichier de TEST du worktree, jamais `user://sauvegarde.json`)
- **T-S1 écriture interrompue** : processus enfant qui appelle `Sauvegardes.ecrire` sur un gros texte et se fait tuer (`OS.kill`) à des instants
  aléatoires (boucle 200×) ; vérifier ensuite que la cible est soit l'ancienne soit la nouvelle version valide, jamais absente/illisible ; compter les `.tmp` orphelins.
  Simulation déterministe en plus : déposer à la main `cible absente + .tmp valide` et `cible tronquée + .bak` → le chargement doit récupérer.
- **T-S2 JSON tronqué/corrompu** : tronquer une vraie sauvegarde de test à 10/50/90 %, octets aléatoires, fichier vide, UTF-8 invalide → titre « illisible »,
  `charger()` sans erreur GDScript, AUCUNE réécriture de l'emplacement tant que le joueur n'a pas choisi.
- **T-S3 schéma** : pour chaque clé de premier niveau : absente, `null`, mauvais type (`[]`, `"x"`, `0`), valeurs hors bornes (vie −5 / 1e9, heure 99,
  position à 1e7, quantité −3), id d'objet/marchand/quête inexistant → zéro `SCRIPT ERROR`, état cohérent, journal des corrections.
- **T-S4 aller-retour** : partie scriptée (tuer `sbire_4`, piller, acheter, prendre/déplacer/casser des objets, avancer une quête, lâcher un sac) →
  sauvegarder A → relancer (2e processus) → charger → sauvegarder B → `A == B` octet pour octet (après tri des clés) ; puis 3e processus idem.
- **T-S5 sauvegarde pendant l'action** : en combat (doit attendre), pendant une téléportation crypte/grotte (+0,1 s), objet lancé en vol (E-09),
  pendant un dialogue, à 0,5 PV, juste avant la mort.
- **T-S6 concurrence** : autosauvegarde en fil + `sauvegarder()` synchrone sur l'emplacement automatique dans la même image (E-08) ; 1000 autosauvegardes
  enchaînées (fuite de tâches `WorkerThreadPool`, temps).
- **T-S7 fermeture pendant le chargement** (E-01) : script qui envoie `NOTIFICATION_WM_CLOSE_REQUEST` au monde à chaque `_souffle()` du `_ready`, sur une
  partie relue ; le fichier doit rester identique (hachage).
- **T-S8 NaN/INF** : forcer `joueur.position.x = NAN` puis sauvegarder → comportement documenté, aucune sauvegarde perdue.
- **T-S9 invités** : (a) hôte muet > 12 s puis déconnexion → `personnages/<nom>.json` inchangé (E-02) ; (b) refus ; (c) objet inconnu de l'hôte.
- **T-S10 ancienne version** : charger les sauvegardes v1 et v2 archivées (figer 3 fichiers de référence dans `outils/donnees_test/`), et une v3 fictive (refus d'écrasement).
- **T-S11 taille / temps** : partie simulée de 50 h (10 000 évènements, tous les contenants pillés, 500 objets déplacés) → taille, temps d'export, de
  `stringify`, d'écriture, de `charger()` ; seuil à fixer (ex. < 16 ms sur le fil principal).

### 4.2 Déterminisme renforcé (`test_determinisme_monde` v2, à ajouter à la suite)
Deux PROCESSUS distincts (comme test_sauvegarde : étapes `empreinte;comparer`), même graine, graines globales `seed()` différentes et un `randf()` parasite
appelé entre les étapes. Empreinte par système, écrite dans un JSON :
relief (grille 1 m sur 240², `hauteur()`), forêt (transforms des 4 lots MultiMesh), couvre-sol, rochers, sous-bois, détails du sol, carte de sol (SHA déjà
calculé), rues/abords/mobilier (transforms), bâti et intérieurs (ids + transforms des objets vivants), eau, grotte (maillage : nb sommets + somme),
crypte (modules + gardiens + cassables), territoires de faune, tirages de butin (100 contenants), corps/tenues des PNJ (hachage des surfaces), ids des
`draugrs`. Sortie : une ligne par système `OK/ECHEC <hachage>`. Variante « morceau » à préparer : générer la même cellule seule puis dans l'ordre
inverse des cellules → même empreinte (échouera aujourd'hui : c'est le but, il mesure la dette).

### 4.3 Sessions longues 30 min / 1 h / 4 h / 8 h
Existant : `outils/session_longue.gd/.sh` (coop 1+3, calendrier fixe de 11 phases ≈ 337 s × `--echelle`, ETAT toutes les 5 s : FPS, FPS min, mémoire statique,
position, vie, avatars, ennemis, objets cassés, octets réseau) ; `outils/audit_bot_combat.gd` (bot de combat dans scenes/test_combat.tscn, pas le monde) ;
test_menace_bot / test_mage_bot (bancs de combat). `PiloteLancement` (scripts/pilote_lancement.gd) est le **pilote graphique** (repli de pilote GPU), pas un bot ;
les `_guerrier_pilote()`… de monde.gd sont des personnages de démonstration.
Manque pour une session longue solo headless :
1. un mode `--duree=<s>` qui **boucle** le calendrier (marche aléatoire bornée, combat contre ennemis réapparus, entrées/sorties crypte/grotte/intérieurs,
   sommeil, autosauvegarde + rechargement complet en 2e processus toutes les N minutes, menus ouverts/fermés vite) ;
2. un relevé par minute : `Performance.TIME_FPS`, `TIME_PROCESS`, `TIME_PHYSICS_PROCESS`, `MEMORY_STATIC`, `MEMORY_STATIC_MAX`, `OBJECT_COUNT`,
   `OBJECT_NODE_COUNT`, `OBJECT_ORPHAN_NODE_COUNT`, `OBJECT_RESOURCE_COUNT`, `RENDER_VIDEO_MEM_USED` (fenêtre seulement), `PHYSICS_3D_ACTIVE_OBJECTS`,
   nombre de nœuds par groupe (ennemis, cadavres, sang, projectiles, objets vivants éveillés), taille du fichier de sauvegarde ; en CSV ;
3. un compteur d'erreurs moteur (lecture du `godot.log` du processus — journal dédié par `--log-file`, pas le fichier partagé par tous les Godot) ;
4. un verdict : pente mémoire/nœuds sur la dernière heure ≈ 0 (tolérance à fixer), aucune `SCRIPT ERROR`, aucune image > 250 ms hors chargement ;
5. lancement via `godot_slot.sh` avec `GODOT_TIMEOUT` adapté (> 8 h) — en coordination avec Max (slots partagés).
Durées réalistes : 30 min et 1 h dans la phase 4 ; 4 h / 8 h la nuit, sinon déclarer « non exécuté » (consigne §11).

### 4.4 Correction de l'outillage de test (avant la phase 4)
- Ajouter à la suite : test_determinisme_monde (v2), test_sauvegarde_multi, test_relief, test_meteo, test_eau ; inclure `test_tout_reseau.sh` dans le passage de fusion.
- Verdict : compter les `ERROR:` (liste blanche explicite des erreurs moteur connues et justifiées) au lieu de les ignorer ; journal moteur par test (`--log-file`).
- Conserver les journaux de chaque suite (dossier horodaté) au lieu de les écraser.

---------------------------------------------------------------------------------------------------------------------------------

## 5. NOTES PROVISOIRES

**Robustesse des sauvegardes : 52 / 100.**
Pour : écriture .tmp + relecture JSON + renommage (une écriture ratée n'écrase jamais), export figé sur le fil principal (pas de course), versionnage +
migration testée, copie de secours horodatée optionnelle avec restauration à l'écran titre, invités validés côté hôte, fichiers petits (15 Ko).
Contre : deux chemins de perte de progression atteignables par un joueur normal (E-01 fermeture pendant le chargement, E-02 personnage invité écrasé) ;
renommage non atomique sous Windows sans récupération du `.tmp` (E-03) ; aucune génération de secours locale par défaut (E-05) ; chargement non
transactionnel qui peut réécrire un état à moitié relu (E-06) ; identifiants d'ordre incompatibles avec l'agrandissement (E-07). Aucun test d'injection de panne.

**Couverture des tests : 50 / 100.**
Pour : 162 tests sans fenêtre réellement automatisés, très bonne couverture fonctionnelle du combat, de la magie, du RPG, des quêtes ; tests en deux
processus pour la sauvegarde ; banc de perf à seuils ; session longue coop existante.
Contre : 73 tests hors de la suite (dont déterminisme, coop, météo, eau, relief) ; verdict qui ignore les erreurs moteur (119/157 journaux en contiennent,
130 fuient à la sortie) ; échecs connus non résolus et journaux de la dernière suite complète vieux de 10 jours ; aucun test de panne de sauvegarde, de
mémoire dans le temps, de charge ou de session > 6 min ; déterminisme testé sur 2 systèmes sur ~20, dans un seul processus.

---------------------------------------------------------------------------------------------------------------------------------

## Annexe A — les 162 tests de `tous_les_tests.sh` (système | test | ce qu'il vérifie, 1re ligne d'en-tête)

```
Combat | test_arc_joueur | Test sans fenêtre de l'ARC DU JOUEUR (ArcJoueur, ArcModele, data/arc/arc_joueur.json, Projectile.tirer_joueur) :
Combat | test_archer | Test headless : l'archer tire vraiment (armement annoncé, flèche en vol, dégâts), la flèche s'arrête dans un mur,
Combat | test_arme_deux_mains | Test sans fenêtre : armes à DEUX MAINS (famille « deux_mains », branche combat/claymore_2mains) — claymore n°05 et hybride
Combat | test_armes_catalogue | Armes du catalogue (data/armes/catalogue_armes.json, CatalogueArmes) : chaque arme se charge, a ses stats (famille x matériau),
Combat | test_armes_ennemis | Test sans fenêtre des VRAIES ARMES des ennemis (scripts/armes_ennemis.gd, data/armes/armes_ennemis.json, docs/ARMES_ENNEMIS.md) :
Combat | test_blocage_lame | Test sans fenêtre : « parfois je ne peux pas donner de coup d'épée dans un endroit pas si restreint » (retour du 2026-10-29
Combat | test_bouclier | Test sans fenêtre du BOUCLIER (main gauche) et des transitions de la main gauche, dans scenes/test_combat.tscn
Combat | test_bouclier_deux_mains | Bouclier et armes à DEUX MAINS (régression de l'exe 10, 2026-12-02 : « le bouclier reste en main avec la claymore ») :
Combat | test_camera_corps | Test sans fenêtre de la caméra « corps » et des mouvements passifs des mains (CameraCorps, MouvementsPassifs) :
Combat | test_collisions_lame | Test sans fenêtre des collisions de la lame (prompt §7, §15) dans la zone de collisions de scenes/test_combat.tscn
Combat | test_combat_epee | Test sans fenêtre du combat à l'épée (scène scenes/test_combat.tscn) :
Combat | test_combo_ordre | Test sans fenêtre de l'ORDRE DU COMBO D'ÉPÉE (exigence utilisateur : 1er clic = coup 1, 2e = coup 2, … 4e, puis retour au 1er) :
Combat | test_combo_une_main | coups_v5 : combo à UNE MAIN au rythme des clics (scène scenes/test_combat.tscn, mannequin, sans fenêtre) :
Combat | test_coups_tps | Test sans fenêtre des coups d'arme du corps à la 3e personne (CorpsCoupsTps, branche tps/coups) :
Combat | test_crypte_combat | Test sans fenêtre : combats enchaînés dans la VRAIE crypte (foret_test) contre des gardiens draugrs et squelettes — bug
Combat | test_defense | Test sans fenêtre de la défense du joueur (phase 3, docs/COMBAT.md) dans la scène scenes/test_combat.tscn :
Combat | test_degats | Test sans fenêtre du système de dégâts / gore (branche combat/degats_gore) :
Combat | test_degats_ragdoll | Test sans fenêtre des DÉGÂTS D'OBJETS lancés sur les ennemis (scripts/magie/degats_objets.gd) et du ragdoll des ennemis lancés
Combat | test_degats_sanctuaire | Test sans fenêtre : marche, course et sauts autour et à travers le cercle de pierres runiques
Combat | test_demembrement | Test sans fenêtre du DÉMEMBREMENT (Demembrement, étape 1 : draugrs et bandits), dans scenes/test_combat.tscn :
Combat | test_deux_mains | Test sans fenêtre des configurations des deux mains (prompt §12) et des profils des 5 épées (§11), dans
Combat | test_epees_longues | Épées longues (assets/modeles/armes/epees/*.glb et leurs versions HD epees/hd/*.glb) : nœuds prise / garde / pointe, repère et échelle communs avec
Combat | test_esquive | Test sans fenêtre de l'ESQUIVE du joueur (nuit 2026-11-05, docs/COMBAT.md « Esquive ») dans scenes/test_combat.tscn :
Combat | test_finishers | Test sans fenêtre des FINISHERS alignés (scripts/combat/finishers.gd, sequence_finisher.gd) dans scenes/test_combat.tscn :
Combat | test_furtivite | Test sans fenêtre de la FURTIVITÉ (docs/COMBAT.md « Furtivité ») dans scenes/test_combat.tscn :
Combat | test_gestes_familles | Test sans fenêtre : GESTES PAR FAMILLE (branche combat/gestes_lourds, GestesLourds) — haches, masse, marteaux, grand marteau.
Combat | test_hud_combat | Test sans fenêtre de l'interface de combat (scripts/hud_combat.gd, scripts/icones_combat.gd) :
Combat | test_impacts_lances | Test sans fenêtre des IMPACTS D'OBJETS LANCÉS (ImpactsLances, SuiviLancer, ArmeLancee), dans scenes/test_combat.tscn :
Combat | test_mage_bot | BANC « BOT MAGE » (nuit 2026-11-05, docs/MAGIE.md « Équilibrage »). Pendant magique de outils/test_menace_bot.gd : un bot qui ne
Combat | test_menace_bot | BANC « BOT » de la menace des ennemis courants (nuit 2026-11-05, docs/COMBAT.md « Menace des ennemis courants »).
Combat | test_retour_combat | Test sans fenêtre du RETOUR DE COMBAT au corps à corps (lot L6) — décor scenes/test_degats.tscn en mode --test :
Combat | test_rythme_joueur | Rythme des coups du joueur (retour exe 5 : coups plus posés, plus lourds ; ReglagesCombat.JOUEUR_LENTEUR*).
Combat | test_sang_v2 | Test sans fenêtre du SANG V2 (combat/sang_v2) dans scenes/test_combat.tscn :
Combat | test_sang_v3 | Test sans fenêtre du SANG V3 (combat/sang_v3, docs/SANG_V3.md) dans scenes/test_combat.tscn :
Donjons (crypte/grotte) | test_crypte | Test headless de la crypte (kit de donjon) : le décor ne doit pas gêner le parcours. Remplissage de la crypte par une capsule (grille de
Donjons (crypte/grotte) | test_crypte_mort | Test headless : mort du joueur dans la crypte. La crypte revient à un état cohérent avec la sauvegarde : gardiens tués
Donjons (crypte/grotte) | test_entree_crypte | Test headless de l'entrée / sortie de la crypte et de la grotte, depuis le monde : le joueur posé devant la porte, l'interactif
Donjons (crypte/grotte) | test_gel_exterieur | Test headless du gel du monde extérieur sous terre (monde._geler_exterieur) : villageois, village, draugrs de dehors gelés à l'entrée
Donjons (crypte/grotte) | test_grotte | Test headless de la grotte en arbre : étanchéité (rayons depuis chaque anneau de CHAQUE branche), sol sous chaque point, séparation des
Donjons (crypte/grotte) | test_grotte_acces | Test headless de l'entrée de la grotte : la roche est solide (pas de trou, on ne traverse pas le front de roche, le boyau
Donjons (crypte/grotte) | test_grotte_jeu | Test headless du gameplay de la grotte (GrotteJeu) : coffres (bourse, état sauvegardé, refermés à la mort), ressources, journal de Solveig
Donjons (crypte/grotte) | test_mecanismes | Test headless des mécanismes de donjon (scripts/mecanisme.gd, scripts/piege.gd) : statues, braseros (mauvais ordre, extinction),
Donjons (crypte/grotte) | test_salle_active | Test de SalleActive (crypte) et des gabarits d'ennemis (duplicate au lieu de reconstruire).
Ennemis/persos/faune | test_betes_quat | Test sans fenêtre des bêtes Quaternius (scripts/bete_quat.gd, socle EnnemiBase ; persos/quaternius_jeu 2026-11-04) :
Ennemis/persos/faune | test_boss_phases | Test headless : chefs. Svanhild (phase 2 à mi-vie : 2 squelettes aux identifiants fixes, puis souffle de givre annoncé et
Ennemis/persos/faune | test_capuche_mage | Test de la capuche v3 des mages (persos/capuche_v3) : mage ennemi (ombre), völva et ancienne (visage montré).
Ennemis/persos/faune | test_chasseresse | Test de la Chasseresse nordique (ChasseresseNordique) : contrat de Humain.creer (mêmes 65 os, AnimationPlayer « Animations »,
Ennemis/persos/faune | test_chasseresse_homme | Variante corps homme de la Chasseresse (archers bandits) : mêmes 65 os, clips, budget, surfaces, shader PS1 ; défaut inchangé.
Ennemis/persos/faune | test_critters | Test sans fenêtre des PETITES BÊTES d'ambiance (scripts/fx/pixel_critters.gd, docs/PIXELFX.md « Petites bêtes ») :
Ennemis/persos/faune | test_dragon | Test headless : godot --headless -s res://outils/test_dragon.gd
Ennemis/persos/faune | test_dragon_monde | Test sans fenêtre : finir la quête principale fait venir le dragon ; on le tue à l'épée.
Ennemis/persos/faune | test_draugr | Test du Draugr nordique (DraugrNordique), calqué sur test_guerrier : contrat de Humain.creer, clips, ragdoll, budget,
Ennemis/persos/faune | test_draugr_zombie | Draugr « zombie » (draugr.gd, option zombie ; clips Zombie_* reportés du Mixamo « Not So Scary Zombie Pack » par
Ennemis/persos/faune | test_ennemis_nordiques | Test du lot ENNEMIS (pnj/ennemis) : chaque variante d'EnnemisNordiques est créée, du bon archétype, avec 65 os, les clips
Ennemis/persos/faune | test_ennemis_tripo | Test sans fenêtre des ennemis Tripo (scripts/ennemi_tripo.gd) : chaque corps est créé, 65 os, clips de l'IA, budget de triangles, arme en main
Ennemis/persos/faune | test_factions | Test sans fenêtre des FACTIONS (data/factions.json, scripts/combat/factions.gd, retours exe 5) :
Ennemis/persos/faune | test_faune | Test sans fenêtre de la faune vivante (scripts/faune.gd, data/vie/faune.json) :
Ennemis/persos/faune | test_gardien | Test du Gardien nordique (GardienNordique) : contrat de Humain.creer (mêmes 65 os, AnimationPlayer « Animations », clips + alias
Ennemis/persos/faune | test_gobelin_tripo | Gobelin Tripo EN COMBAT dans la vraie grotte des bandits (foret_test) : par défaut il remplace le guetteur de l'entrée (bandit_4).
Ennemis/persos/faune | test_guerrier | Test du Guerrier nordique pilote (GuerrierNordique) : contrat de Humain.creer (mêmes 65 os, AnimationPlayer « Animations »,
Ennemis/persos/faune | test_mage | Test du Mage nordique (MageNordique) : contrat de Humain.creer (65 os, AnimationPlayer « Animations », clips dont Spell_Simple_*),
Ennemis/persos/faune | test_mage_ia | Test sans fenêtre de l'IA du Mage nordique (scripts/mage_nordique_ia.gd, socle EnnemiBase) :
Ennemis/persos/faune | test_patrouille | Test headless : patrouille par points (marche entre les points, détection, retour après abandon) et réveil sur événement
Ennemis/persos/faune | test_persos_base | Test des personnages « base unifiee » : fabrique, squelette (RIG18 + os secondaires <= 26), budgets de triangles, animations existantes, atlas,
Ennemis/persos/faune | test_persos_tous | Test headless de l'option --persos-tous (essai « voir les 6 nouveaux persos ») : le monde démarre, les 6 persos existent,
Ennemis/persos/faune | test_secousse_boss | Test headless : après la mort du boss (Svanhild), l'écran ne doit pas trembler à l'infini (bug : _porte_haut était appelée
Ennemis/persos/faune | test_squelette | Test sans fenêtre du squelette nordique guerrier : apparition (modèle, budget de triangles, arme), coup léger et puissant
Ennemis/persos/faune | test_squelette_traversees | Mesure des traversées du squelette guerrier EN MOUVEMENT : sur chaque animation, 32 poses d'un cycle ; bouclier (points du disque,
Ennemis/persos/faune | test_troll | Test du Troll de givre (TrollGivre) : contrat de Humain.creer (mêmes 65 os, AnimationPlayer « Animations »), clips du troll,
Ennemis/persos/faune | test_troll_ia | Test sans fenêtre de l'IA du Troll de givre (scripts/troll_givre_ia.gd, socle EnnemiBase) :
Entrées/UI | test_hud_l7 | Test sans fenêtre du lot L7 (HUD et police des titres) :
Entrées/UI | test_manette | Manette (scripts/manette.gd, docs/OPTIONS_SAUVEGARDES.md « Manette ») dans le vrai monde, avec des événements InputEventJoypad*
Entrées/UI | test_remappage | Test sans fenêtre du remappage des touches (scripts/touches.gd) et des options graphiques (scripts/graphismes.gd) :
Magie | test_arret_temps | Sort « Arrêt du temps » (scripts/magie/arret_temps.gd, docs/ARRET_TEMPS.md), sans fenêtre, scène test_magie :
Magie | test_articulations_magie | Continuité des bras pendant les GESTES DE MAGIE (GestesMagie + IK de main_sort.gd) : pas d'avant-bras « disloqué ».
Magie | test_effets_magie | Test sans fenêtre des visuels de la magie (scripts/magie/effets_magie.gd, contrat avec la branche magie/sorts) :
Magie | test_gestes_magie | Test sans fenêtre des GESTES DE MAGIE capturés (GestesMagie, data/magie/gestes_mixamo.json, docs/MAGIE.md) :
Magie | test_impact_corps | Test sans fenêtre du SOCLE « impact des sorts sur les corps » (scripts/magie/impact_corps.gd, surface_corps.gd,
Magie | test_magie | Test sans fenêtre de la magie et des deux mains (scènes/test_magie.tscn, docs/MAGIE.md) :
Magie | test_rayon_noir | Test sans fenêtre du RAYON NOIR (sort continu des ténèbres : data/sorts/rayon_noir.tres, scripts/magie/rayon_noir.gd ;
Magie | test_sons_magie | Test sans fenêtre des SONS de la magie (scripts/magie/sons_magie.gd) : chaque sort (joueur et mage ennemi) a ses sons, tout est
Magie | test_sorts_charges | Test sans fenêtre de la CHARGE COMMUNE des sorts lancés (ChargeSort, data/magie/charge_sorts.json ; docs/MAGIE.md) :
Magie | test_sorts_esprit | Test sans fenêtre des SORTS DE L'ESPRIT (scripts/magie/sorts_esprit.gd ; docs/MAGIE.md, « Sorts de l'esprit ») :
Magie | test_telekinesie | Test sans fenêtre de la TÉLÉKINÉSIE (scripts/magie/telekinesie.gd ; docs/MAGIE.md, « Télékinésie ») :
Magie | test_torsion_avant_bras | Os de torsion des avant-bras (bras_fps.glb + TorsionAvantBras) : la pronation va en douceur du coude au poignet.
Magie | test_tps_mains | Test sans fenêtre des MAINS DU CORPS à la 3e personne (scripts/corps_mains_tps.gd, branche tps/mains_sorts) :
Monde/terrain/chargement | test_accessibilite_village | Accessibilité autour du village (piège du moulin, 2026-10-26) : aucune POCHE où l'on entre sans pouvoir en ressortir.
Monde/terrain/chargement | test_cassables | Test des objets cassables (lot L5, scripts/cassable.gd) : urnes et tonneaux du décor de la crypte et de la grotte.
Monde/terrain/chargement | test_cassables_partout | CASSABLES PARTOUT (scripts/casse_objets.gd, objet_vivant.gd, objets_vivants.gd MEUBLES/FRAGILES, cassable.gd recevoir_choc) :
Monde/terrain/chargement | test_chargement | Garde-fous du chargement (chargement de la nuit du 2026-11-05) :
Monde/terrain/chargement | test_chemin_biome | Accessibilité des sentiers de la zone témoin : une capsule (r 0,35 ; h 1,8) avec gravité suit
Monde/terrain/chargement | test_collisions_biome | Test headless des collisions du lot B (tumulus, rochers, arbres de la zone, exclusions) :
Monde/terrain/chargement | test_cycle_midi | Lot C3 « midi » : vérifie le cycle jour/nuit sans fenêtre.
Monde/terrain/chargement | test_escaliers_village | C7a : le vrai joueur monte et descend les 3 volées de l'escalier de la haute rue (rampes de collision invisibles),
Monde/terrain/chargement | test_fil_verrou_headless | FilVerrou.lancer en --headless (correctifs/rid_lit) : le stockage factice des maillages de Godot 4.7.2 n'est pas sûr entre fils ;
Monde/terrain/chargement | test_filet | Filet anti-chute (joueur.gd) : un joueur tombé de plus de 25 m sous le terrain revient au dernier point sûr (ou au départ) ;
Monde/terrain/chargement | test_interieurs | Test headless des intérieurs enterables de Skarnholt (lot « kit intérieur »), sans fenêtre :
Monde/terrain/chargement | test_liquides | Test sans fenêtre des LIQUIDES RÉALISTES (monde/liquides, docs/LIQUIDES.md) dans scenes/test_combat.tscn :
Monde/terrain/chargement | test_objets_vivants | Petits objets de décor VIVANTS (scripts/objets_vivants.gd, objet_vivant.gd, data/objets/decor.json) :
Monde/terrain/chargement | test_palissade | Palissade prolongée du village v2 (lot C7b, plan docs/PLAN_VILLAGE_V2.md : 228 m, ReliefVillage.PALISSADE) — visuel
Monde/terrain/chargement | test_primitives | PrimGeo.boite / PrimGeo.cylindre = BoxMesh / CylinderMesh du moteur (sommets, normales, UV, indices).
Monde/terrain/chargement | test_rondins_joints | Retours exe 5 (« les murs des maisons font des vagues ») : la texture des rondins vus de près (intérieurs) doit avoir ses
Monde/terrain/chargement | test_vegetation_biome | Test headless de la végétation écologique du lot E (zone témoin) :
PNJ/vie | test_gardes_maison | Gardes en armure maison (scripts/garde_maison.gd), sans le monde :
PNJ/vie | test_gardes_village | D/gardes_village : la garde de Skarnholt dans le vrai monde.
PNJ/vie | test_habitants_pnj | Test headless des habitants anonymes (retours6/pnj) : godot --headless -s res://outils/test_habitants_pnj.gd
PNJ/vie | test_marche_pnj | Test headless : godot --headless -s res://outils/test_marche_pnj.gd
PNJ/vie | test_metiers_pnj | Lot vie/metiers : gestes de métier au poste et causeries entre PNJ.
PNJ/vie | test_musique | Test sans fenêtre : musique.gd choisit la bonne piste selon la situation.
PNJ/vie | test_pnj_village | Test headless des PNJ du village : godot --headless -s res://outils/test_pnj_village.gd
PNJ/vie | test_realisme_pnj | [pnj/realisme_v1] Test de la passe « moins Playmobil » (RealismePnj / VisagePnj), headless :
PNJ/vie | test_sommeil | Lot sommeil : lits, PNJ qui se couchent et se lèvent, joueur qui dort / attend.
PNJ/vie | test_vie | Lot vie_pnj (P1-P3) : le village vit, dort, fuit et se souvient.
PNJ/vie | test_villageois | Test headless : godot --headless -s res://outils/test_villageois.gd
Quêtes/social/économie | test_combat_guide | Test sans fenêtre : premier combat guidé (bloquer → frapper → coup puissant → se soigner, une seule fois, sautable, sauvegardé) et bulles
Quêtes/social/économie | test_crime | Crime et justice (scripts/crime.gd, scripts/pnj_combat.gd) dans le vrai monde, à midi :
Quêtes/social/économie | test_crime_sommeil | Interaction crime x sommeil : un PNJ couché dans son lit est frappé puis agressé ;
Quêtes/social/économie | test_crochetage | Crochetage (scripts/crochetage.gd, Crime.demander_crochetage, DemoCrime) dans le vrai monde :
Quêtes/social/économie | test_dialogue_filtre | Test sans fenêtre : répliques filtrées (scripts/repliques_filtrees.gd, data/dialogue/repliques.json) et journal à index entier
Quêtes/social/économie | test_disposition | Disposition des PNJ (scripts/disposition.gd) et réputation légale (scripts/crime.gd) dans le vrai monde, à midi :
Quêtes/social/économie | test_economie | ÉCONOMIE (gameplay/economie, docs/ECONOMIE.md) :
Quêtes/social/économie | test_factions_vivantes | Factions « vivantes » : le rang se sent, chaque faction a sa quête, le crime coûte de la réputation de faction.
Quêtes/social/économie | test_marchands | Lot L8 « marchands » (scripts/marchand.gd, data/marchands.json, docs/BUTIN.md §9) :
Quêtes/social/économie | test_prologue | Test sans fenêtre : accueil du joueur (prologue, premier objectif, bulles d'aide), quêtes qui se répondent (Sigrún donneuse des
Quêtes/social/économie | test_quetes | Test sans fenêtre : joue les trois quêtes de bout en bout en appelant le jeu directement.
Quêtes/social/économie | test_quetes_sans_combat | Test sans fenêtre : les deux quêtes sans combat (data/quetes.json « grenier_maigre » et « fil_rouge », docs/ACCUEIL_ET_QUETES.md),
Quêtes/social/économie | test_rangs_faction | Factions humaines jouables et rangs (scripts/rangs.gd, data/factions_joueur.json), dans le vrai monde :
RPG/objets/butin | test_armure_visible | Test de l'ARMURE PORTÉE VISIBLE (scripts/rpg/armure_visible.gd, branche rpg/armures_legeres) :
RPG/objets/butin | test_armures_hd | Armures HD — DONNÉES (branche armures_hd/donnees, 2026-11-02 ; charte conception_rpg/CHARTE_ARMURES_HD.md) :
RPG/objets/butin | test_butin | Test des tables de butin à graine fixe (scripts/butin_tables.gd, data/butin/*.json) et des consommables
RPG/objets/butin | test_butin_corps | Butin des corps sauvegardé (scripts/butin.gd cle_sauvegarde, ButinTables.corps / restes, Butin.restaurer) :
RPG/objets/butin | test_butin_l2 | Lot L2 « Or lisible et pièces qui jaillissent » (docs/INSPIRATION_IGNITE.md §2.7, §2.18) :
RPG/objets/butin | test_fenetre_butin | Lot L3 « fenêtre de butin » (scripts/fenetre_butin.gd, docs/BUTIN.md §8) :
RPG/objets/butin | test_icones_objets | Icônes d'objets dessinées depuis les modèles 3D (IconesObjets, atlas d'outils/generer_icones.gd) et aperçu 3D tournant des
RPG/objets/butin | test_inventaire_mains | Test de l'écran d'inventaire des deux mains (scripts/inventaire_mains.gd) dans scenes/test_combat.tscn :
RPG/objets/butin | test_jambieres | Test des JAMBIÈRES (emplacement « jambes » d'EquipementCorps, scripts/rpg/armure_visible.gd _poser_chausses) :
RPG/objets/butin | test_lacher | « Lâcher » dans l'inventaire (scripts/lacher.gd, inventaire_mains.gd) :
RPG/objets/butin | test_menu_personnage | Menu du personnage (lot C, docs/RPG.md §8-9 ; scripts/menu/menu_personnage.gd + onglets Équipement / Sac / Magie) dans
RPG/objets/butin | test_mode_butin | Mode --test-butin (Jeu.test_butin, Monde._test_butin) : 5000 pièces, toutes les armures de armures.json, tous les tomes,
RPG/objets/butin | test_objets_monde | Objets physiques dans le monde (scripts/rpg/objet_monde.gd, etal_marchand.gd, bijoux_materiaux.gd, objets_divers_materiaux.gd ;
RPG/objets/butin | test_onglet_carte | Test sans fenêtre de l'onglet Carte (branche rpg/carte) : registre Lieux (positions = constantes du monde, découverte,
RPG/objets/butin | test_onglets_rpg | RPG lot D (rpg/onglets) : onglets Compétences / Personnage / Quêtes, annonce de niveau et gains de compétence discrets.
RPG/objets/butin | test_periode_test_equipement | Période de test de l'équipement (intégration n°3, 2026-11-12) : Jeu.PERIODE_TEST_EQUIPEMENT = l'exe se comporte comme
RPG/objets/butin | test_potions | Potions à effet progressif (scripts/effets_potions.gd, scripts/consommables.gd) et poids du sac limité
RPG/objets/butin | test_progression | RPG lot B (docs/RPG.md §13) : progression et arbre de compétences.
RPG/objets/butin | test_rpg_objets | RPG lot A (objets et armures, docs/RPG.md §2-§4, §12) : gamme d'armures 4 emplacements × matériaux (progression d'armure
RPG/objets/butin | test_rpg_socle | Socle RPG (lot 0, docs/RPG.md) : registre unique des objets (data/objets/), catégories, emplacements, Conteneur / Stockage,
RPG/objets/butin | test_stockage | Lot E RPG « stockage, marchands, forge » (scripts/rpg/stockage.gd, fenetre_coffre.gd, forge.gd, services_pnj.gd, docs/RPG.md) :
Rendu/shaders | test_shaders_sans_discard | Test sans fenêtre : généralisation de test_terrain_sans_discard à TOUS les shaders (shaders/*.gdshader[inc], outils/*.gdshader).
Rendu/shaders | test_shaders_tiers | Test sans fenêtre : reprises de shaders PS1 libres (THIRD_PARTY.md).
Rendu/shaders | test_terrain_sans_discard | Test sans fenêtre : le TERRAIN ne doit jamais utiliser un shader avec `discard`.
Sauvegarde/menus | test_autosave | Test sans fenêtre des emplacements de sauvegarde et de l'autosauvegarde (scripts/sauvegardes.gd, Monde.autosauvegarder) :
Sauvegarde/menus | test_coffre_l1 | Lot L1 « coffre à couvercle » (docs/INSPIRATION_IGNITE.md §2.6), en deux processus comme test_sauvegarde :
Sauvegarde/menus | test_menu_titre | Test sans fenêtre du menu principal (scripts/ecran_titre.gd, mode_test : ni relance ni monde) :
Sauvegarde/menus | test_migration_v2 | Sauvegarde v2 et migration v1 -> v2 (scripts/rpg/migration.gd, docs/RPG.md §7), en deux processus :
Sauvegarde/menus | test_objets_uniques | Lot L9 « objets uniques et armes exposées » (docs/INSPIRATION_IGNITE.md §2.14, §2.18), en deux processus comme test_sauvegarde :
Sauvegarde/menus | test_sauvegarde | Test sans fenêtre de la sauvegarde, en deux processus (comme F9, qui relance le jeu) :
Sauvegarde/menus | test_sortie | Test sans fenêtre des briques de la sortie Hollowrim (scripts/jeu.gd), sur des dossiers TEMPORAIRES
divers | test_cadavres_couches | Test « cadavres debout » (bug 2026-11-11) : chaque type de draugr est tué, on mesure la hauteur de la tête et du bassin au-dessus du terrain
divers | test_mort_ragdoll | Test sans fenêtre : godot --headless -s res://outils/test_mort_ragdoll.gd
divers | test_ragdoll | Test headless : godot --headless -s res://outils/test_ragdoll.gd
divers | test_ragdoll_esprit | Test sans fenêtre du RAGDOLL DE PROJECTION + RELEVÉ des sorts de l'esprit (scripts/magie/ragdoll_esprit.gd ; docs/MAGIE.md) :
```
