# Lot E3 — invariants « pause_bloquee » ×5 et « sortie_lieu_ratee » ×1 (session 8 h s8h_521dc198)

Branche `audit/fix_e3_pause` (worktree `nordique_lotR`), partie de 7c09a96f. Godot 4.7.2, tous les essais en headless via
`godot_slot.sh`.

## 1. pause_bloquee ×5 (crypte t=2808, 2951, 18255 ; grotte t=23098, 23338)

**Constat (journal 8 h).** Les 5 cas tombent tous pendant l'attente de l'entrée (`lieu=dehors`) qui suit l'E du bot devant la porte
(`_donjon`). Le journal ne dit pas quelle fenêtre tenait la pause : la cause exacte de chaque cas n'est **pas observable**.

**Mécanisme établi (code + reproduction).**
- La pose du bot (`porte_dehors`) est à ~2,5 m de l'objet « porte », alors que le rayon est de 2,3 m. L'E à la pose n'entre donc
  presque jamais : 116 entrées sur 117 en crypte et 103 sur 103 en grotte passent par `_passer`.
- E prend l'interactif LE PLUS PROCHE (`Dialogue._plus_proche`). Un sac (`ramasser_jeter` lâche des sacs près de la porte, où le
  bot reste après une sortie) ou un corps posé entre la pose et la porte ouvre donc la fenêtre de butin, ce qui met l'arbre en pause.
- Le fondu de `_passer` est un tween de l'arbre : il reste figé, et l'outil attend 30 s → `pause_bloquee`.
- Côté jeu, aucun blocage : Échap referme la fenêtre de butin (vérifié dans le test). **Verdict : artefact de l'outil.**

**Correctif (outil uniquement, `outils/session_longue_solo.gd`).**
- `_taper_e_hors_menu` : si un E du bot (porte, donjon, intérieur) met le jeu en pause, le bot ferme la fenêtre par Échap, comme le
  ferait un joueur, et l'événement est compté (`e_fenetre_*`, ligne `LT E_FENETRE`).
- Rien n'est forcé et la tolérance est inchangée : si Échap ne ferme pas la fenêtre, `pause_bloquee` se déclenche comme avant.
- `pause_bloquee` liste désormais les fenêtres ouvertes (`fenetres=[…]`), pour qu'un prochain cas soit diagnostiquable.

## 2. sortie_lieu_ratee ×1 (action interieur, `interieur:grima`, t=2756)

**Constat.**
- La sortie d'intérieur de l'outil n'est PAS la porte de la maison : `_sortir_lieu` téléporte le joueur hors du village, puis ne
  vérifie que `tertre.dedans` / `grotte_acces.dedans`. L'anomalie voulait donc dire « la crypte était allumée alors que l'outil
  croyait `lieu=dehors` ».
- Preuve dans le journal : `ENVNUEE colonie posée en (-38.35, -137.0, -31.77)` est imprimé juste après `ACTION t=2743 menus`. La nuée
  ne se pose que sous terre (`env_nuee.gd`, `_sous_terre_actif`). La crypte a donc été rallumée pendant l'action « menus » : touches au
  hasard, dont E et les flèches (= déplacement), joueur resté à la sortie de la crypte.
- Seuls l'E de l'objet « porte » ou `restaurer()` mettent `dedans` à vrai ; le menu pause n'a pas de chargement. Le geste exact n'est
  pas dans le journal.

**Verdict : artefact de l'outil** : son `lieu` ne suivait que ses propres bascules.

**Correctif.** L'outil écoute le signal `entree` du tertre et de la grotte (`_brancher_lieux`, `_sur_bascule`). Une bascule qu'il n'a
pas faite est notée (`LT LIEU_HORS_OUTIL`) et `lieu` suit. Cela couvre aussi la mort sous terre (réapparition dehors), constatée
3 fois dans l'essai B et 1 fois dans l'essai A.

## 3. Recherche demandée : une sortie de maison peut-elle échouer ? — OUI, vrai défaut du jeu, corrigé

**Défaut.** `Interieur.activer` demandait le crochetage d'une porte verrouillée sans distinguer dedans et dehors. La nuit (règle
« nuit », foyer rentré : grima verrou 1, halle 2, sigrun 3, chasseurs 2, forge 2…), si la porte est fermée derrière le joueur (par lui,
ou par l'habitant : `Villageois._refermer_porte` ne regarde que l'embrasure), l'invite devient « Crocheter la porte » :
- sans crochet : le joueur ne peut PAS sortir avant le matin ;
- avec un crochet : la sortie est un crochetage compté comme intrusion.

**Correctif (`scripts/interieur.gd`).** `_joueur_dedans()` : vu de l'intérieur, la porte s'ouvre et le verbe affiché est « Ouvrir la
porte ». Vue du dehors, la serrure, les metas `verrou` / `proprietaire` et le contrat crime sont inchangés.

**Autres conditions examinées (code).**
- Arme tirée, sprint, télékinésie, sort : l'invite (`interactif.gd`) ne dépend que de la mort, du rayon et du cône caméra.
- Objet tenu en main (`ObjetsVivants`) : le premier E lâche l'objet, le second ouvre la porte. Ce n'est pas un blocage.
- Mort : aucune interaction, mais la réapparition sort du lieu.

## Tests de reproduction (échouent sans le correctif, passent avec)

| Test | Sans correctif | Avec correctif |
|------|----------------|----------------|
| `outils/test_lot_e3_porte_maison.gd` (grima, 0 h, 0 crochet, vraie touche E) | **E3M ECHEC** : dedans, porte ouverte=false, invite « Crocheter la porte (Apprenti) » | **E3M OK** : dedans, invite « Ouvrir la porte », porte ouverte ; contrôle dehors toujours fermé à clé |
| `outils/test_lot_e3_outil.gd --scenario-e3=porte_butin` (sac devant la porte, vrai `_a_crypte`) | **E3O ECHEC** : `pause_bloquee` ×1 (t=35 s) | **E3O OK** : `e_fenetre_porte: 1`, entrée normale, aucune anomalie |
| `outils/test_lot_e3_outil.gd --scenario-e3=lieu_hors_outil` (E à portée de la porte pendant « menus », puis vrai `_a_interieur`) | **E3O ECHEC** : `sortie_lieu_ratee` ×1 | **E3O OK** : `LIEU_HORS_OUTIL crypte entrée pendant « menus »`, sortie par la crypte |

« Sans correctif » veut dire :
- pour le test de la maison : `scripts/interieur.gd` de 7c09a96f ;
- pour les deux tests de l'outil : `outils/session_longue_solo.gd` de 7c09a96f, remis en place le temps de l'essai puis restauré.

Lancement :

```
bash godot_slot.sh Godot…console.exe --headless --path . --script res://outils/<test>.gd -- --nouvelle --test-butin [--scenario-e3=…]
```

## Essais longs de diagnostic (2400 s, outil instrumenté) — n'ont PAS reproduit les anomalies

- **A** (`audit_sessions/e3/A_sortie`, graine 4) : 0 `sortie_lieu_ratee`, 0 `pause_bloquee`.
  - 1 `LIEU_HORS_OUTIL` (mort en crypte), 5 `E_FENETRE interieur` (fenêtres refermées par Échap).
  - 5 SCRIPT ERROR dues à une 1re version de `_fenetres_ouvertes` (signal nommé `ouvert`), corrigée avant l'essai B.
- **B** (`e3/B_pause`, graine 7, actions crypte/grotte privilégiées) : 25 entrées de donjon, toutes par `_passer`.
  - 0 `pause_bloquee`, 0 `E_FENETRE porte`, 3 `LIEU_HORS_OUTIL` (morts en crypte).
- Les deux verdicts sont ÉCHEC sur des critères hors de ce lot : mémoire statique, images > 250 ms, et en plus pour A : orphelins et
  objets moteur.

## Limites

- La fenêtre exacte des 5 pauses de la session 8 h et le geste exact qui a rallumé la crypte à t=2743 restent non observés.
  Les mécanismes sont reproduits, et l'outil journalise désormais les deux (`fenetres=[…]`, `LIEU_HORS_OUTIL`).
- Une nouvelle session de 8 h est nécessaire pour confirmer l'absence de récidive.
