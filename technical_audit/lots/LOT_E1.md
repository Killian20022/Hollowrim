# Lot E1 — SCRIPT ERROR de la session 8 h (s8h_521dc198)

Branche `audit/fix_e1_scripts` (worktree `nordique_lotF`), partie de **7c09a96f** (`audit/avant_carte_1203`). Code de la session : 521dc198
(statuts.gd, liquides.gd et session_longue_solo.gd identiques entre 521dc198 et 7c09a96f : `git diff --stat` vide). Données :
`audit_sessions/s8h_521dc198/` (moteur.log, session.log, resume.txt). Aucune fonctionnalité ajoutée, aucune entrée en liste blanche.

Les 31 SCRIPT ERROR de la session sont 3 défauts distincts :

| # | Message (nombre) | Lieu | Gravité |
|---|---|---|---|
| 1 | Invalid call. Nonexistent 'float' constructor (×18) | `scripts/combat/statuts.gd:159 Statuts.infliger` | P1 (jeu) |
| 2 | Invalid call. Nonexistent 'String' constructor (×11) | `scripts/liquides.gd:196 surface` | P2 (jeu) |
| 3 | Invalid access to property or key 'lt_v127_2' / 'faune_042_0' on a base object of type 'Dictionary' (×2) | `outils/session_longue_solo.gd:421 _a_combat` | outil de test |

## 1. statuts.gd:159 — brûlure sur un villageois

**Ce qui arrive :** `var vie := float(cible.vie)` avec `cible` = un **villageois**. Sa propriété `vie` n'est pas des points de vie : c'est le
nœud `Vie` (horloge du village, posé par `Vie.peupler` : `n.vie = self`, `scripts/vie/vie.gd:101`). `float(<Node>)` → erreur à chaque tic
de 0,5 s de la brûlure. Le garde du village n'a pas de `vie` du tout (`get("vie") == null` → `infliger` rendait 0, sans erreur).

**D'où :** un sort de feu (statut `brulure`) touche un villageois. `villageois.recevoir_coup` → `Crime.coup_sur_pnj` :
- 1er coup = **avertissement** : dégâts 0, renvoie `"touche"` (« le civil encaisse sans mal ») ; `Elements.apres_coup` voit `"touche"` et
  pose quand même la brûlure **sur le villageois** → erreurs pendant toute la brûlure ;
- 2e coup = **agression** : un `PnjCombat` prend son corps (villageois caché, process coupé) et reçoit les dégâts, mais `apres_coup`
  pose la brûlure sur le **villageois** (la cible du coup), pas sur le combattant : la brûlure est perdue pour le combattant, et elle reprend
  sur le villageois quand il récupère son corps (apaisement) → erreurs à nouveau.

**Scénario de la session :** actions `pnj` à t=22384 et 22398 s (joueur au village), puis `sorts` à t=22535 et 22539 s, `mort` à 22541 s ;
les 18 erreurs (rafale unique, backtrace `_process` → `infliger`) suivent, avant l'action de t=22544 s. 18 tics ≈ 9 s de brûlure.

**Correctif (producteur : `Statuts.de`, seul point de création du nœud Statuts) :**
- un PNJ dont le corps est pris par un combattant (`remplace` valide, villageois et garde_village) → ses statuts vont au combattant ;
- aucun nœud Statuts n'est créé pour une cible qui n'a pas de points de vie que `infliger` sait retirer (`vie` numérique ou `total` du
  mannequin) : le villageois averti « encaisse sans mal », conformément au commentaire de `Crime.coup_sur_pnj`.
`infliger` n'a reçu aucune garde : une valeur non numérique y lèverait toujours l'erreur.

**Effet de jeu à signaler :** la brûlure posée par le coup d'agression brûle maintenant le PnjCombat (comme sur tout ennemi), alors
qu'avant elle était posée sur le corps caché (sans effet, puis erreurs). C'est la règle écrite des statuts (« tout coup qui porte un
`info.statut` le pose ici », docs/MAGIE.md), pas une nouvelle règle ; à valider par l'utilisateur.

## 2. liquides.gd:196 — goutte sur un Cassable

**Ce qui arrive :** `String((c as Object).get("matiere"))` sur un `Cassable` (urne, tonneau, caisse…). `ObjetVivant` porte une
**propriété** `matiere` (String), mais `Cassable` a une **méthode** `matiere()` ; `Object.get("matiere")` rend alors un `Callable`
(non nul) → `String(Callable)` → erreur ; `surface()` est interrompue et rend `""`, l'impact continue avec une surface vide.

**D'où :** `gouttes_sang.gd:194 _process` → `Liquides.impact` → `surface` (backtrace de la session) : sang projeté sur un objet cassable
du décor. Session : premières erreurs juste après `combat` / `mouvements` à t=22618-22638 s.

**Correctif :** `surface()` lit `matiere()` quand le corps a la méthode, sinon la propriété (comportement inchangé pour ObjetVivant et pour
les corps sans matière : « bois »). Aucun autre appelant de `get("matiere")` dans `scripts/`.

## 3. session_longue_solo.gd:421 — registre `draugrs` modifié pendant une attente (outil)

**Ce qui arrive :** l'achèvement des survivants d'une vague itère `m.draugrs.keys()` (copie) avec `await LT.images(self, 2)` après chaque
coup, puis lit `m.draugrs[id]`. Depuis le lot D, un ennemi **libéré** (plafond de ragdolls de Butin, cadavre retiré) sort du registre
(`Monde._sur_sortie_ennemi`) ; la faune retire aussi ses entrées. Une clé de la copie peut donc avoir disparu → accès invalide
(`lt_v127_2`, `faune_042_0`). Défaut de l'outil, pas du jeu. Même course dans `outils/audit_memoire_cycles.gd` (achèvement des cycles).

**Correctif :** la boucle passe dans `LT.achever_ennemis()` (`outils/lot_t_commun.gd`), qui lit `m.draugrs.get(id)` (null = sorti du
registre, plus rien à achever) ; utilisée par les deux outils (mêmes attentes qu'avant : 2 images après chaque mort / 1 image toutes les
5 morts). Ici la garde est légitime : la disparition de l'entrée est le comportement voulu du registre.

## Test de reproduction : `outils/test_erreurs_scripts_e1.gd`

Vrai monde (`--nouvelle --paisible`), ajouté à `outils/tous_les_tests.sh`. Les SCRIPT ERROR sont comptées dans le processus
(`LT.CompteurErreurs`) et chaque cas exige 0 nouvelle erreur, en plus du verdict de la suite (toute « SCRIPT ERROR » = échec).
1. villageois civil (`vie` = nœud Vie) : sort de feu → avertissement, aucun statut sur lui, 0 erreur ; 2e sort → agression, brûlure sur le
   PnjCombat (sa vie baisse), aucun Statuts sous le villageois, 0 erreur ; apaisement, corps rendu, 3 s, 0 erreur ;
2. `Liquides.surface` sur Cassable urne / tonneau / objet en fer, ObjetVivant en verre / sans matière ;
3. `LT.achever_ennemis` avec deux ennemis `e1t_a`, `e1t_b` : B libéré (`queue_free`) pendant l'attente qui suit la mort de A.

### Résultats bruts

Commande : `TEMPS_MAX=600 STRICT=1 JOURNAUX=… bash outils/tous_les_tests.sh erreurs_scripts_e1` (journaux sous `captures/tests_e1/`).

**Avec correctif :**
```
OK     test_erreurs_scripts_e1 (214 s) [SE 0 ERR 11 WARN 107 FUITE 3 RID 7 ORPH 0]
releve_suite.csv : test_erreurs_scripts_e1,OK,214,0,11,107,3,7,0,0      (error_hors_liste = 0)
OK    1er sort de feu sur le civil = avertissement (« touche », avertissement)
OK    avertissement : aucun statut posé sur le villageois (il encaisse sans mal)
OK    avertissement + 2 s de brûlure possible : 0 erreur de script (0)
OK    2e sort = agression : un PnjCombat a pris le corps (« touche »)
OK    la brûlure est sur le PnjCombat
OK    aucun nœud Statuts sous le villageois remplacé
OK    le PnjCombat brûle (vie 46.7 → 39.2)
OK    agression + brûlure : 0 erreur de script (0)
OK    apaisé : le villageois a repris son corps
OK    corps rendu + 3 s : 0 erreur de script (0)
OK    surface … Cassable urne (poterie) = « pierre » / tonneau = « bois » / objet en fer = « metal » / ObjetVivant verre = « pierre » / sans matière = « bois »
OK    B libéré pendant l'attente : sorti du registre (lot D)
OK    achever_ennemis : A achevé, B ignoré (1 tué)
OK    achèvement avec registre modifié : 0 erreur de script (0)
ECHECS : 0
```
(Les 11 ERROR = « Parameter "material" is null » du rendu factice headless, en liste blanche, et fuites de sortie ; aucune hors liste.)

**Sans correctif** (statuts.gd et liquides.gd de 7c09a96f ; dans `LT.achever_ennemis`, la ligne remise à `m.draugrs[id]` comme dans
l'ancienne boucle de session_longue_solo.gd) :
```
ÉCHEC  test_erreurs_scripts_e1 (163 s) [SE 14 ERR 12 WARN 107 FUITE 3 RID 7 ORPH 0]
ECHEC avertissement : aucun statut posé sur le villageois (il encaisse sans mal)
ECHEC avertissement + 2 s de brûlure possible : 0 erreur de script (3)
ECHEC la brûlure est sur le PnjCombat
ECHEC aucun nœud Statuts sous le villageois remplacé
ECHEC le PnjCombat brûle (vie 46.7 → 46.7)
ECHEC corps rendu + 3 s : 0 erreur de script (6)
ECHEC surface d'une goutte sur Cassable urne (poterie) = «  » (attendu « pierre », 1 erreur(s) de script)   (idem tonneau, fer)
ECHEC achever_ennemis : A achevé, B ignoré (0 tué)
ECHEC achèvement avec registre modifié : 0 erreur de script (2)
  erreur vue ×10 : Invalid call. Nonexistent 'float' constructor. (statuts.gd:159 Statuts.infliger)
  erreur vue ×3 : Invalid call. Nonexistent 'String' constructor. (liquides.gd:196 surface)
  erreur vue ×1 : Invalid access to property or key 'e1t_b' on a base object of type 'Dictionary'. (lot_t_commun.gd:97 achever_ennemis)
ECHECS : 12
```
Les trois messages et lignes sont ceux de la session.

Note : un premier passage sans correctif a dépassé le délai par défaut de 240 s (machine chargée, monde complet ~3-4 min) ; relancé avec
`TEMPS_MAX=600`.

### Non-régression

Avec correctif, `TEMPS_MAX=600 STRICT=1` (journaux `captures/tests_e1/nonreg*`) :
```
OK     test_magie (197 s) [SE 0 ERR 11 WARN 8 FUITE 4 RID 7 ORPH 0]
OK     test_gestes_magie (98 s)   OK test_articulations_magie (114 s)   OK test_effets_magie (64 s)   OK test_sons_magie (48 s)
OK     test_liquides (69 s) [SE 0 ERR 0 WARN 2 FUITE 0 RID 0 ORPH 0]
OK     test_armures_hd (68 s) [SE 0 ERR 0 WARN 2 FUITE 0 RID 0 ORPH 0]      (brûlure posée sur une cible à `vie` numérique)
OK     test_effets_elements (63 s) [SE 0 ERR 0 WARN 2 FUITE 0 RID 0 ORPH 0]  (SUITE=hors)
OK     test_crime (266 s) [SE 0 ERR 11 WARN 107 FUITE 3 RID 7 ORPH 0]
OK     test_crime_sommeil (204 s) [SE 0 ERR 11 WARN 107 FUITE 3 RID 7 ORPH 0]
OK     test_bouclier_deux_mains (72 s)   OK test_deux_mains (73 s)   OK test_etats_joueur (66 s)
OK     test_rayon_noir (85 s)   OK test_sorts_charges (107 s)
ÉCHEC  test_arme_deux_mains (97 s) [SE 0 ...]
```
`test_arme_deux_mains` échoue **à l'identique sur la base 7c09a96f** (statuts.gd et liquides.gd remis, journal `captures/tests_e1/base`,
mêmes 7 lignes ECHEC : claymore / claymore_longue / coeur_de_braise ne touchent pas le mannequin, poing gauche du coeur_de_braise) ;
il échouait déjà le 2026-11-23 (`nordique/captures/tests`, `nordique_integ_1123`). Sans lien avec ce lot (aucun statut dans ce test).
`session_longue_solo.gd` et `audit_memoire_cycles.gd` : `--check-only` sans erreur (rc 0).

## Limites

- Le scénario de la session (villageois brûlé) est déduit des données : la session ne journalise pas la cible ; seules les cibles dont
  `vie` est un nœud (villageois, monde) peuvent produire ce message, et les actions `pnj` puis `sorts` précèdent la rafale. Le test
  reproduit le message exact par ce chemin.
- `session_longue_solo.gd` et `audit_memoire_cycles.gd` n'ont pas été relancés (8 h / cycles longs) : la nouvelle boucle est exercée
  par le cas 3 du test ; les deux outils n'ont été vérifiés que par `--check-only` (analyse du script).
- Autres outils de capture (`audit_mesure_lieu.gd`, `empreinte_monde.gd`, `captures_*`) lisent aussi `m.draugrs[id]`, mais sans attente
  dans la boucle : pas de course, non modifiés.
- Hors périmètre (autres lots) : les ERROR moteur de la session (désactivation de collision pendant un rappel physique, échelle des
  PhysicalBone sous Jolt, `looking_at` colinéaire), les invariants `pause_bloquee` / `sortie_lieu_ratee`, la pente des nœuds.
