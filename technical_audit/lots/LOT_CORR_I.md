# LOT CORR I — isolation des tests (ISO-1, ISO-2)

Branche `corr/isolation` (base 3aef5e82). Godot 4.7.2 headless via `godot_slot.sh`. Premier lancement du worktree : `--import` nécessaire
(sans `.godot/`, les autoloads ne sont pas reconnus : « Identifier "Jeu" not declared »).

## ISO-1 — test_sortie et le fichier `sauvegarde_test_<hash>`
**Cause** : `Sauvegardes.fichier_test()` = `user://sauvegarde_test_<hash du dossier du projet>.json`. Chemin vérifié par un script jetable :
`user://sauvegarde_test_87ecb3bf.json` pour les 3 instances lancées depuis ce worktree. test_sortie corrompt ce fichier (`{ corrompue`),
restaure une copie dessus, puis relit : tout voisin qui y écrit entre-temps le fait échouer.
**Correctif** : `Sauvegardes.suffixe_test` (static, vide par défaut) + `suffixe_processus()` (`_p<PID>`). `fichier_test()` ajoute le suffixe.
test_sortie le règle sur le PID en tête de `_init` et supprime à la fin le fichier de son processus (`.tmp`, `.corrompue`, `.avant_restauration`, `.bak`, `.bak2`).
Le défaut (suffixe vide) laisse le nom inchangé : les tests qui se passent la partie d'un processus à l'autre (relecture par un 2e processus, etc.) ne changent pas.
**Avant** (commit 3aef5e82) :
- 3 test_sortie en parallèle ×3 tentatives (9 runs) : 9 OK. La course est rare, je ne l'ai PAS reproduite par le seul parallélisme.
- Reproduction forcée : un voisin simulé (boucle bash qui réécrit `sauvegarde_test_87ecb3bf.json` en continu) pendant test_sortie →
  `ÉCHEC  restauration de la copie la plus récente`, `TEST SORTIE : ÉCHECS : 1`, exit=1. (Simulation du voisin, pas un vrai second test.)
**Après** : même voisin simulé actif + 3 test_sortie en parallèle : 3 × `TEST SORTIE : OK`, exit=0. Aucun fichier `_p<PID>` restant dans `%APPDATA%\Hollowrim`.

## ISO-2 — test_retour_combat et le vrai `options.cfg`
**Cause** : lisait `Jeu.FICHIER_OPTIONS` (const `user://options.cfg`), l'écrasait via `Jeu.regler`, puis le réécrivait octet par octet ;
un plantage entre les deux laissait les options du joueur modifiées.
**Correctif** : `Jeu.fichier_options` (static var, défaut = `FICHIER_OPTIONS`) remplace la constante dans `charger_options`, `ecrire_options`
et `copie_secours`. `Jeu.utiliser_options_de_test()` redirige vers `user://options_test_<PID>.cfg` ; `Jeu.fin_options_de_test()` le supprime et rétablit le chemin.
test_retour_combat travaille sur ce fichier, vérifie à la fin que le sha256 du vrai fichier est inchangé et que le fichier de test est supprimé.
Si le test plante, seul `options_test_<PID>.cfg` reste ; le vrai fichier n'a jamais été ouvert en écriture.
**Empreinte du vrai `%APPDATA%\Hollowrim\options.cfg`** (sha256 identique partout : 17f29ea3…8271) :
- Avant le lot : mtime 2026-12-05 01:21:29 ; après l'ANCIEN test_retour_combat : mtime 11:45:30 → le fichier a été réécrit (preuve d'ISO-2).
- Avant le NOUVEAU test : mtime 11:45:30 ; après : mtime 11:45:30 (inchangé). `RETOUR_COMBAT : 56 OK, 0 en échec` (dont les 3 nouvelles vérifications).

## Autres tests qui écrivent des fichiers réels du joueur (grep `user://`, `Jeu.regler`, `ConfigFile`)
- **test_ecran_multi** (l.121-134) : écrit puis SUPPRIME le vrai `user://eos.cfg` (seulement si le plugin EOS est présent). Détruirait la config EOS réelle du joueur. NON corrigé : il faudrait que le panneau accepte un `chemin_cfg` injecté (ReseauTransportEOS l'a déjà en variable). Priorité moyenne.
- **test_ecran_multi / écran multi** : `sauver_prefs` écrit `user://multijoueur.cfg` par défaut (chemin paramétrable `chemin`) — non vérifié si le test passe par le chemin réel.
- **test_sauvegarde_multi** : écrit/efface `user://personnages/Testeur 5b.json` seulement hors test (`dossier()` bascule sur `personnages_test_<hash>`) ; OK.
- **test_compteur_ips, test_reperes_allies, test_menu_titre** : `Jeu.regler(…, false)` = mémoire seulement, rien écrit sur disque ; OK.
- **test_transport_choix, test_eos_plugin** : fichiers temporaires nommés (`user://test_*_tmp.cfg`, `_faux_eos.cfg`) supprimés ; collision possible entre deux instances (noms fixes), sans toucher aux fichiers réels.
- Tous les tests utilisant `fichier_sauvegarde()` : inchangés (suffixe vide par défaut).
- `outils/banc_fps_exe.sh` (BANC_SORTS) modifie `options.cfg` du joueur par conception (banc sur exe) ; non touché.

## Reste ouvert
- Course ISO-1 reproduite seulement par injection simulée ; les autres tests partagent toujours le nom `sauvegarde_test_<hash>` entre instances d'un même dossier (seul test_sortie est isolé). Généralisation possible : argument `--suffixe-test`.
- test_ecran_multi / eos.cfg (ci-dessus).
- Non lancé : la suite complète (prévue après fusion).

## Fichiers touchés
`scripts/jeu.gd`, `scripts/sauvegardes.gd`, `outils/test_sortie.gd`, `outils/test_retour_combat.gd`, ce rapport.
