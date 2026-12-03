# Lot S — failles de sauvegarde P0/P1

Branche `audit/lot_S_sauvegardes` (worktree `Jeux/nordique_lotS`), partie de `audit/avant_carte_1203` (cfa21d09).
Aucune nouvelle fonctionnalité, gameplay et direction artistique inchangés. Le format du contenu (JSON versionné + Migration v1→v2)
ne change pas : les anciennes sauvegardes se lisent telles quelles (vérifié sur la vraie v1 archivée, T-S10).

## Corrections

| Constat | Correction | Fichier |
|---|---|---|
| B-01 / E-01 : la fermeture, F5 ou l'autosauvegarde pendant le chargement écrivait un état NEUF sur la partie | `Monde.partie_relue` (vrai seulement après `charger()`), `ecriture_permise()` vérifiée par `sauvegarder`, `autosauvegarder`, `_autosauvegarde_possible`, `sauvegarder_personnage` | monde.gd |
| B-02 / E-02 : un invité sans réponse / refusé écrasait son vrai personnage | `ApportPersonnage.ecriture_permise(nom)` (+ `fichier_existait`) : sans accord de l'hôte, le personnage neuf joué va dans `<nom>.nouveau.json`, le vrai fichier n'est pas touché ; écriture par `Sauvegardes.ecrire` donc `.bak` | apport_personnage.gd, sauvegarde_multi.gd, monde.gd |
| E-03 / E-04 / E-08 : temporaire au nom fixe partagé entre le fil d'autosauvegarde et le fil principal, pas de flush, ancien fichier détruit avant le renommage, `.tmp` orphelin ignoré | `Sauvegardes.ecrire` : verrou (Mutex), temporaire unique `<cible>.<pid>_<n>.tmp`, `flush()`, relecture, ancienne cible gardée en `.bak` AVANT le renommage, repli Windows ; `reparer()` au chargement promeut un temporaire complet ; `sauvegarder()` attend une autosauvegarde en fil avant d'écrire (le plus récent gagne) | sauvegardes.gd, monde.gd |
| E-05 : pas de copie de secours locale | rotation `.bak` / `.bak2` (2 générations) pour les 4 emplacements et les fichiers personnage ; un fichier illisible n'entre jamais dans les copies (gardé en `.corrompue`) | sauvegardes.gd |
| E-06 / B-07 : import sans validation, partie à moitié chargée réécrite | `Sauvegardes.lire_partie` : réparation, JSON, version, types des clés principales (`valider_partie`) AVANT tout import ; cible invalide → `.bak` puis `.bak2` ; refus → rien d'importé, écriture bloquée pour la session (`sauvegarde_bloquee`, avis au joueur) ; étape d'import qui ne renvoie pas `true` → idem. Écran titre (`Jeu.sauvegarde_valide`, `Sauvegardes.valide`) : même validation | sauvegardes.gd, monde.gd, jeu.gd |
| E-06 : importeurs fragiles aux types faux | relecture tolérante (type faux = valeur par défaut) : faune, marchands, progression, compétences, magie, objets vivants, quêtes, corps/social du joueur | faune.gd, marchand.gd, rpg/progression.gd, competences.gd, magie/main_sort.gd, objets_vivants.gd, quetes.gd, monde.gd |
| E-10 (P2) : une version future écrasée | `ecrire(..., version_max)` refuse (ERR_UNAVAILABLE) d'écraser un fichier de version supérieure ; partie de version future chargée en lecture seule ; version du fichier personnage vérifiée | sauvegardes.gd, monde.gd, sauvegarde_multi.gd |
| E-13 : NaN — RISQUE RÉEL, mesuré | Godot 4.7.2 écrit NaN en `null` et INF en `1e99999` (fichier lisible, mais `float(null)` interrompait l'import et la position devenait illisible). Partie et personnage passent par `Sauvegardes.assainir` (NaN/INF -> 0) avant l'écriture (0,46 ms mesurés, autant que le `JSON.stringify` existant) ; à la lecture, un `null` à la place d'un nombre/booléen = valeur par défaut (`Monde._nombre`) | sauvegardes.gd, monde.gd |
| B-06 (côté sauvegarde) | invité / monde miroir : jamais d'écriture de partie ; aucune écriture pendant une reconnexion | monde.gd |

Décision : une cible ABSENTE n'est jamais recréée depuis un `.bak` (effacement voulu, outils de test) ; seul un temporaire complet
est promu. `fsync` n'existe pas en GDScript : la coupure de courant après renommage est couverte par le `.bak`.

## Tests

`outils/test_sauvegarde_robuste.gd` (ajouté à `tous_les_tests.sh` : `test_sauvegarde_robuste|robuste`) : T-S1, T-S2, T-S3, T-S4,
T-S6, T-S7, T-S9, T-S10 (vraie v1), E-08, E-10, E-13. Fichiers de test uniquement ; vérifie avant tout qu'il ne vise pas
`user://sauvegarde.json`.

Résultats réels (Godot 4.7.2 `--headless --fixed-fps 60`, un seul Godot à la fois via `godot_slot.sh`, journaux `/tmp/lotS_avant`, `/tmp/lotS_apres`) :

| Test | Avant (cfa21d09) | Après (2c9a91a2) |
|---|---|---|
| test_sauvegarde (ecrire;verifier) | OK | OK |
| test_autosave | OK | OK |
| test_migration_v2 (v1;v2) | OK | OK |
| test_sauvegarde_multi (solo) | OK | OK |
| test_butin_corps | OK | OK |
| test_mode_butin | OK | OK |
| test_lacher | OK | OK |
| test_objets_vivants | OK | OK |
| test_marchands | OK | OK |
| test_progression | OK | OK |
| test_quetes | OK | OK |
| **test_sauvegarde_robuste** (nouveau) | — | **OK, 68/68** |

Premiers essais du nouveau test : erreur d'analyse (`NOTIFICATION_WM_CLOSE_REQUEST` -> `Node.`), puis 1 échec réel (cas « UTF-8 invalide » : Godot remplace les octets par U+FFFD, l'objet reste lisible ; cas remplacé par un fichier UTF-16 + un test dédié), puis la découverte E-13 ci-dessus (corrigée).

Non lancé : `test_sauvegarde_multi_reseau` (deux Godot simultanés, contraire à la règle « 1 Godot à la fois »). Le vrai `user://sauvegarde.json` n'a pas été modifié (date 07:23, avant le premier lancement à 09:45).

Restes connus : les tests existants qui effacent le fichier de test par `remove_absolute` laissent ses `.bak/.bak2` dans le dossier user (sans effet : une cible absente n'est jamais recréée depuis un `.bak`) ; `fsync` impossible en GDScript.
