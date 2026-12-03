# Lot S2 — sauvegardes : les quatre P1 de l'audit contradictoire

Branche `audit/fix_sauvegardes_p1` (worktree `Jeux/nordique_lotS`), partie de `audit/avant_carte_1203` (521dc198).
Source des constats : `technical_audit/contradictoire/SAUVEGARDES_TESTS.md` (n° 2 à 5, plus le P2 n° 6).
Pas de nouvelle fonctionnalité ni d'interface : l'avis montré au joueur est celui qui existait déjà. Format des fichiers inchangé,
anciennes sauvegardes relues comme avant (T-S10 sur la vraie v1 archivée, test_migration_v2).

## Constats : vérification dans le code (521dc198)

| # | Constat | Verdict | Preuve |
|---|---|---|---|
| 2 | Retour arrière silencieux | **CONFIRMÉ** | `plus_recent`, `Jeu.sauvegarde_valide` et `resume` passent tous par `lire_partie`, qui appelait `reparer` puis recopiait le `.bak` sur la cible. Au moment de `Monde.charger`, la cible est déjà réparée : `source == chemin` et l'avis n'est jamais affiché. `derniere_recuperation` n'était lu nulle part. Mesuré avant correctif : « Continuer » charge le `.bak2` sans aucun avis (`S2-1 … (NON)`). |
| 3 | « Continuer » choisit l'emplacement réparé | **CONFIRMÉ** | `plus_recent` lisait la date APRÈS `valide()` ; `DirAccess.copy_absolute` récrit le fichier, donc la date devient celle de la réparation. Mesuré : `plus_recent() = 1` au lieu de 2. |
| 4 | Tmp complet plus récent supprimé | **CONFIRMÉ, y compris en conditions réelles** | `_reparer` effaçait tous les tmp dès que la cible était lisible. Mesuré sous Windows : la cible ouverte en lecture (`FileAccess.READ`, comme un antivirus) fait échouer `ecrire()` (`Failed`), le tmp complet reste sur le disque, puis la lecture suivante le supprimait (cible restée à 32 au lieu de 33). |
| 5 | Erreurs des importeurs imbriqués non vues | **CONFIRMÉ** | Une erreur de script n'interrompt que la fonction en cours. Exemple réel, et non théorique : `"dates": {"bienvenue": [[1], 2.0]}` dans `quetes` passe `valider_partie`, puis `int([1])` (quetes.gd:491) interrompt `quetes.importer`. `importer_monde` renvoyait quand même `true` : charger acceptait l'état partiel, et la sauvegarde restait permise. |
| P2 6 | Coupure entre deux renommages | **CONFIRMÉ** | Avec la cible absente et un tmp vide, `.bak` n'était jamais consulté et la partie était traitée comme une partie neuve. Corrigé au passage (simple). |

## Correctifs

`scripts/sauvegardes.gd`
- `_candidats(chemin)` : liste ordonnée des fichiers à lire, SANS rien modifier.
  1. Les tmp complets plus récents que la cible lisible (tous les tmp si la cible est absente ou illisible). À date égale (résolution d'une seconde), la cible l'emporte.
  2. La cible.
  3. `.bak`, puis `.bak2`, si la cible est présente, ou si un tmp prouve qu'une écriture a été interrompue (P2 6). Une cible absente SANS tmp n'est toujours pas ressuscitée : la décision du lot S est respectée.
- `lire_partie(chemin, migrer, reparer_fichiers := true)`.
  - Retourne `recuperation`, un texte non vide dès que la partie ne vient pas de la cible.
  - Avec `reparer_fichiers = false`, rien n'est écrit sur le disque.
  - `partie_valide`, `plus_recent` (qui date désormais le fichier qui serait réellement chargé), `Jeu.sauvegarde_valide`, `Jeu.resume_sauvegarde`, `Sauvegardes.resume` et `Jeu.restaurer_copie` sont devenus de simples consultations.
  - Conséquence : l'écran titre et le panneau Charger ne réparent plus rien. Le P3 24 (copie de secours de l'utilisateur modifiée par une lecture) disparaît aussi.
- `_adopter(chemin, source)` : la réparation proprement dite, faite seulement au chargement.
  - Tmp : rotation normale de la cible lisible vers `.bak`, sauf si `.bak` en est déjà la copie (cas « renommage refusé » de `_ecrire`), pour ne perdre aucune génération ; cible illisible gardée en `.corrompue` ; puis renommage.
  - `.bak` ou `.bak2` : la cible est copiée en `.corrompue`, puis la copie de secours est copiée à sa place.
  - En cas d'échec (cible verrouillée), rien n'est jeté et la partie est lue depuis le tmp.
- `_ecrire` est découpé en `_tourner`, `_garder_corrompue` et `_poser`, à comportement identique. `reparer` (fichiers personnage) passe par les mêmes `_candidats` / `_adopter`.

`scripts/monde.gd`
- `charger` : toute récupération (tmp, `.bak`, `.bak2`) déclenche l'avis existant « Sauvegarde abîmée : copie de secours chargée ».
- `_avis_joueur` : avant `pret`, l'avis est mis en attente et affiché à la fin du chargement. Il ne s'éteint donc plus derrière l'écran de chargement (l'avis du HUD dure 4 s). `_bloquer_sauvegarde` passe par le même chemin.
- `_ErreursImport`, un `Logger` Godot 4.5+ (`OS.add_logger`), est posé pendant les trois étapes d'import. Il ne relève que les erreurs de SCRIPT du fil principal, sans filtre sur la profondeur.
  - Une erreur relevée, ou une étape qui ne renvoie pas `true`, déclenche `_bloquer_sauvegarde`.
  - Effet : aucune écriture dans la session, donc les bonnes copies ne sont jamais écrasées par l'état partiel. `erreurs_chargement` en garde le détail.

`scripts/jeu.gd` : `resume_sauvegarde` lit les données et la date du fichier qui serait chargé, et fournit `niveau`. `restaurer_copie` copie le fichier réellement lisible.

`outils/tous_les_tests.sh` : un test peut annoncer `ERREURS DE SCRIPT ATTENDUES : n`. Les « SCRIPT ERROR » ne sont alors tolérées que si le journal en compte EXACTEMENT n. Sans annonce, rien ne change. C'est indispensable au cas S2-4, qui provoque volontairement une vraie erreur de script.

## Tests ajoutés

`outils/test_sauvegarde_robuste.gd` (`_lot_s2_fichiers`, `_lot_s2_monde`) :

| Cas | Ce qui est vérifié |
|---|---|
| S2-1 | Fichiers : une vérification ne répare rien (md5 identique, pas de `.corrompue`) ; le chargement répare et renvoie `recuperation`. Monde : cible et `.bak` tronqués, `.bak2` sain ; les lectures de l'écran titre ne touchent pas au fichier ; `charger` charge le `.bak2` et l'avis est dans `hud._avis`. |
| S2-2 | Emplacement 1 ancien et abîmé avec `.bak` sain, emplacement 2 plus récent : `plus_recent() == 2` ; `resume(1)` est lu depuis le `.bak` sans réparer. |
| S2-3 | État exact laissé par un double renommage refusé : tmp 31 adopté, `.bak` 30, `.bak2` 29. Un tmp plus ancien que la cible est jeté. Verrou RÉEL sous Windows (cible ouverte en lecture pendant `ecrire`) : la sauvegarde restée en tmp est adoptée. |
| S2-4 | `quetes.dates` mal typé en profondeur : `charger() == false`, `sauvegarde_bloquee` renseigné, F5, autosauvegarde et fermeture n'écrivent rien (md5 identique) ; l'erreur relevée est bien celle de `quetes.gd`. |
| S2-6 | Cible absente, tmp vide, `.bak` sain : le `.bak` est relu et remis en place. |

Autres modifications de tests :
- T-S1 et T-S2 : quatre assertions qui comptaient sur une réparation faite par `partie_valide` passent maintenant par `lire_partie` (comportement voulu : la vérification ne répare plus).
- `test_menu_titre` : l'assertion « l'illisible gardé en `.corrompue` à l'écran titre » est remplacée par « rien réparé par l'écran titre ».

## Résultats bruts (Godot 4.7.2 `--headless --fixed-fps 60`, un seul Godot à moi à la fois, via `tous_les_tests.sh`)

SANS correctif (code 521dc198 + nouveaux tests ; journaux `/tmp/lotS2_sans_garde`) :
```
ÉCHEC  test_sauvegarde_robuste (52 s) [SE 1 ERR 12 WARN 239 FUITE 3 RID 8 ORPH 0]   ECHECS : 11  (82 vérifications)
  ECHEC  S2-1 : vérification (écran titre) : partie vue valide grâce au .bak, mais RIEN réparé sur le disque
  ECHEC  S2-1 : le chargement répare ET signale la récupération («  »)
  ECHEC  S2-2 : plus_recent() = 1 (attendu 2, …)
  ECHEC  S2-3 : vérification : temporaire plus récent gardé, rien touché
  ECHEC  S2-3 : temporaire complet plus récent ADOPTÉ (lu 30.0, cible 30) ; .bak 30, .bak2 29
     verrou de lecture sur la cible pendant ecrire() : Failed, temporaires restants 1, cible 32
  ECHEC  S2-3 : verrou réel (renommage refusé) : … adoptée au chargement (cible 32)
  ECHEC  S2-6 : cible absente + temporaire vide + .bak sain : …
  ECHEC  S2-1 : l'écran titre voit la partie (.bak2, 701 pièces …) sans rien réparer
  ECHEC  S2-1 : « Continuer » charge le .bak2 (701 pièces) ET l'avis … est affiché (NON)
  ECHEC  S2-4 : erreur dans un importeur imbriqué -> chargement refusé («  »), …
  ECHEC  S2-4 : l'erreur relevée est celle de quetes.gd (<null>)
ÉCHEC  test_menu_titre (23 s) : ÉCHEC sauvegarde illisible avec .bak sain : rien réparé par l'écran titre
```
Aucun échec hors des nouveaux cas S2 (71 vérifications OK sur 82).

AVEC correctif (journaux `/tmp/lotS2_avec`), `STRICT=1` :
```
OK     test_sauvegarde_robuste (49 s) [SE 1 ERR 12 WARN 275 FUITE 3 RID 8 ORPH 0]   ECHECS : 0  (82 vérifications)
OK     test_sauvegarde (118 s) [SE 0 ERR 24 WARN 434 FUITE 6 RID 16 ORPH 0]     # motif « sauvegarde »
OK     test_sauvegarde_robuste (53 s) [SE 1 ERR 12 WARN 275 FUITE 3 RID 8 ORPH 0] # motif « sauvegarde »
OK     test_menu_titre (23 s) [SE 0 ERR 0 WARN 0 FUITE 0 RID 0 ORPH 0]
OK     test_autosave (94 s) [SE 0 ERR 11 WARN 107 FUITE 3 RID 7 ORPH 0]
OK     test_sortie (31 s) [SE 0 ERR 1 WARN 1 FUITE 0 RID 0 ORPH 0]
OK     test_migration_v2 (101 s) [SE 0 ERR 24 WARN 435 FUITE 6 RID 16 ORPH 0]
```
- `SE 1` est l'erreur volontaire annoncée de S2-4.
- Les `ERR` sont des fuites de sortie du rendu factice (STRICT=2 seulement), identiques avant et après : 0 hors liste blanche.
- WARN passe de 239 à 275 : ce sont les `push_warning` des récupérations, qui sont maintenant faites et tracées.
- Pas d'`ecran_titre` séparé dans la suite : c'est `test_menu_titre` qui instancie l'écran titre.

## Limites

- La détection S2-4 passe par un `Logger` et dépend donc du signalement de l'erreur par le moteur.
  - En build exporté (release), la VM GDScript fait moins de vérifications : certaines erreurs peuvent ne pas être signalées.
  - Le contrôle historique (« étape qui ne renvoie pas `true` ») reste en place.
  - Une erreur dans un appel différé (`call_deferred`) lancé par un importeur survient après `charger` et n'est pas vue.
- Après une réparation au chargement, la date de l'emplacement devient celle du chargement, puisque Godot ne sait pas conserver la date d'une copie. C'est sans conséquence : c'est la partie que le joueur vient de charger, donc la dernière jouée. La simple consultation, elle, ne change plus aucune date.
- Le tmp n'est adopté que s'il est un objet JSON complet ET strictement plus récent (d'au moins une seconde) que la cible. Une écriture refusée dans la même seconde que la précédente réussie est jetée, comme avant.
- `.corrompue` n'a toujours qu'une génération (P3 20, hors périmètre).
- Restent hors périmètre : P2 7 (`valider_partie` avant rotation), P2 8 (`premier_libre`), P2 9 (échecs d'autosauvegarde silencieux), P2 10 (`.nouveau.json`).
- Un dossier d'essai sans rapport avec le jeu a été créé pour vérifier l'API `Logger` : `%LOCALAPPDATA%\Temp\essai_logger_s2`. La suppression a été refusée par les permissions, il reste à effacer à la main.
