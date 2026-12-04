# Lot E5 — Saccades CPU (images longues de la session de 8 h)

Branche `audit/fix_e5_saccades` (worktree `nordique_lotD`), partie de 7c09a96f. Consigne : `technical_audit/CONSIGNE.md` §5
(CPU : mesurer avant/après, pas d'optimisation spéculative). Aucun changement visuel, de direction artistique ni de jeu.

**Conditions de mesure (à lire avant les chiffres).** Toutes les mesures sont faites en **headless** (`--headless --max-fps 60`,
rendu factice : ce sont des coûts CPU / script, pas GPU), via `godot_slot.sh`, **sur une machine qui faisait tourner en même
temps les tests d'autres agents** (5 créneaux Godot occupés, jusqu'à 14 processus Godot). Le monde y met 78 à 136 s à se
charger contre 26 s dans la session de 8 h : les durées absolues sont donc gonflées d'environ ×3 à ×5 et bruitées. Les
comparaisons avant/après sont faites dans les mêmes conditions, en alternant A et B, médiane de 3 répétitions minimum
(processus neufs). Les valeurs « au calme » ne sont pas mesurées : à refaire sur machine calme.

## 1. Classement des images longues de la session (s8h_521dc198)

Source : `audit_sessions/s8h_521dc198/session.log` (lignes `LT IMAGE_LONGUE`, seuil 250 ms, hors transitions du bot) et
`session.csv` (relevé par minute).

- 63 images > 250 ms hors transitions ; distribution : 54 entre 250 et 400 ms, 9 entre 400 et 800 ms (pire 555 ms ; le 732 ms
  « crypte » du bilan est compté parmi les 26 images en transition).
- **59 des 63 tombent dans les 27 dernières minutes** (t = 27 107 à 28 602 s). Sur cette tranche le relevé passe de
  ~59 FPS / 22-28 ms de process (moyennes par demi-heure de toute la session) à **24,4 FPS / 68 ms** (t = 27 000-28 800 s) avec
  les mêmes actions du bot : **contention de la machine** (autres tests lancés), pas une cause du jeu. La plupart des 26 images
  en transition et le pire 732 ms sont dans la même tranche.
- Les 4 restantes, avant t = 27 000 s : `menus` 308 ms et 305 ms (t = 44-45 s, 1re ouverture des menus), `combat` 532 ms
  (t = 3036 s), `pnj` 253 ms (t = 3205 s).
- Par action (63) : combat 26, interieur 12, marcher 8, pnj 7, telekinesie 4, crypte 3, menus 2, mouvements 1. Par lieu :
  dehors 48, intérieurs 12 (tour 4, sigrun 2, forge 2, chasseurs 2, h2 1, grenier 1), crypte 3. Pas de répétition sur un lieu
  ou une action en dehors de la tranche saturée.

## 2. Reproduction et causes (sonde `technical_audit/outils/sonde_saccades.gd`)

La sonde construit le monde comme la session (`LT.construire_monde`, mêmes arguments), enregistre l'attente après le
chargement (`--attente=N`), puis rejoue des segments (`--seg=`) et imprime chaque image > 50 ms (`LONGUE`), le pire par
segment (`SEG ... max= appel=`) et des chronos `Time.get_ticks_usec` (`DETAIL`, `ESPION`). `TIME_PROCESS` et
`TIME_PHYSICS_PROCESS` de `Performance` ne sont rafraîchis qu'environ une fois par seconde : inutilisables image par image.
On ne s'appuie donc que sur des chronos posés autour des appels.

### Famille F — gel du ragdoll du compagnon de la crypte (~10 s après le chargement, sans rien faire) : CORRIGÉE
- Constat : à l'arrêt complet, une image de **1,1 à 2,7 s** (sur la machine chargée) environ 10 à 17 s après « monde prêt ».
  Elle a lieu à chaque partie, loin de la crypte. Les nœuds ajoutés dans cette image sont OmbreContact, SangSeche_0/1,
  TorcheCompagnon, EpeeCompagnon et BouclierCompagnon. C'est le corps du compagnon d'Eirik
  (`CrypteDonjon._compagnon_mort`), dont le ragdoll se fige.
- Preuve : avec `--compagnon-sans-ragdoll`, le pire de l'attente tombe de 1 640-2 680 ms à 125-130 ms (2 essais).
- Chronos sur le VRAI gel (espion de la sonde) : écouteurs synchrones de `Ragdoll.fige` (dont `ombre_contact`) 4-19 ms ;
  écouteurs différés **880-2 010 ms**. Dans le 1er `_apres_chute`, chronos par étape (temporaires, retirés) : segments 0,1 ms,
  sang 16-31 ms, torche 0,4 ms, épée 0,4-0,8 ms, recherche de place du bouclier 5-8 ms, **pose du bouclier 1 674-1 904 ms**.
  Les rayons (20 rayons : 0,2-0,4 ms), les passages des os en STATIC par Jolt (16 os : 0,1 ms) et la lecture du glb du
  bouclier (7-9 ms) sont négligeables.
- Cause : `BouclierNordique.habiller` → `BouclierNordique.materiaux()`, qui DESSINE trois textures 128 px au bruit (face, dos,
  fer) au premier appel (cache statique). Le premier utilisateur était ce corps, en plein jeu.
- Correctif : `monde.gd` appelle `BouclierNordique.materiaux()` et `CrypteDonjon.texture_sang_seche(0/1)` sous l'écran de
  chargement, juste après la couche de neige. Ce sont les mêmes matériaux et le même cache : rien ne change à l'écran.
  `--sans-opti-bouclier` pour l'A/B.
- Second correctif (même image, partie synchrone, dans le pas de physique) : `CrypteDonjon.ombre_contact` évaluait les
  13 segments du corps sur chaque pixel de l'ombre (83 × 79). Chaque segment n'est plus évalué que dans sa boîte, élargie de
  r + 0,1 m ; au-delà, l'alpha est nul. La formule, le minimum et les seuils sont les mêmes. **Image identique au pixel près**,
  vérifiée par la sonde, qui garde une copie de l'ancien algorithme : `identique=true` sur 8 essais sur 8.

### Famille B — 1re ouverture du menu du personnage (Tab / I / K / J) et de la carte (M) : CORRIGÉE
- Correspond aux `menus` 308 + 305 ms de t = 44-45 s.
- 1re ouverture du menu : `MenuPersonnage.ouvrir` → `_preparer_livre` → `Parchemin.texture_livre(640 × 360)`, une boucle de
  bruit pixel par pixel dans l'appel. 1re ouverture de la carte : `OngletCarte._process` → `_construire` → `CarteMonde.construire`.
  Détail sur la machine chargée : 997 ms, dont `_couleurs` 722, `_relief` 218, `_sapins` 52, le reste ≤ 3.
- Correctif : `MenuPersonnage.preparer_ouverture()`, appelé par `monde.gd` sous l'écran de chargement (`--sans-opti-menu`
  pour l'A/B). Il applique `EchelleUi`, bâtit le livre à la taille réelle et appelle `OngletCarte.preparer()`. Celui-ci bâtit
  la même maquette et le même SubViewport (`_construire` à l'identique). La vue rend une image sous l'écran de chargement
  (`UPDATE_ONCE`), puis plus rien jusqu'à `ouvrir()` (`UPDATE_ALWAYS`, comme avant). L'onglet a toujours la même taille
  (`rect_carte()` fixe 600 × 293).
- Fausse piste écartée : une image de 2,3-2,6 s « après l'ouverture du Sac » vue dans les premiers essais était la famille F
  qui tombait dans la fenêtre du Sac. Sac ouvert seul : 176 ms ; icônes du sac (131 objets) 19 ms en 16 px, 30 ms en 32 px.

### Familles non corrigées (documentées)
- **C — 1re création d'un mage ou d'un troll d'un ident neuf** : sonde 425-1 057 ms (`MageNordique.creer` refait sa chirurgie
  de maillage à chaque création ; le troll met son maillage en cache dans `_maillage`). En jeu fenêtré, les idents connus sont
  pré-bâtis en fil (`EnnemisNordiques._prets_ia`, `lancer_prechauffe`). Ce chemin est coupé en headless (renvoie -1) : la
  session et la sonde le paient, le joueur moins. Proposition : un cache statique du maillage du mage, comme le troll. Un
  `duplicate()` du gabarit est à éviter : les variables de script ne sont pas copiées et les matériaux seraient partagés.
  Non fait : pas de gain mesurable pour le joueur fenêtré sans test fenêtré.
- **D — téléportations du bot** (intérieurs bâtis en synchrone quand la caméra est téléportée dedans,
  `interieur.gd _gerer_chargement` ; pnj, télékinésie) : 380-570 ms par entrée d'intérieur sur la machine chargée. C'est un
  artefact du bot : en marchant, l'intérieur est bâti en fil à moins de 24 m. Proposition : que le bot marche jusqu'à la porte,
  ou que la session compte ces images comme transitions.
- **E — `combat` 532 ms (t = 3036 s) et `pnj` 253 ms (t = 3205 s)** : non reproduits de façon fiable. Le 1er `tuer` coûte
  111 ms (ragdoll et cadavre). Il faudrait que la session journalise ce qui est créé dans l'image longue (comme `AJOUTS` de
  la sonde).
- **A — contention** : à refaire sur machine calme. Proposition : que `session_longue_solo` note la charge machine (autres
  Godot, temps de chargement) et invalide les images longues quand le FPS moyen de la minute s'effondre.

## 3. Mesures avant / après (headless, machine chargée, médiane de 3 processus neufs, A et B alternés)

| Mesure | Avant (A) | Après (B) | Sorties |
|---|---|---|---|
| 1re ouverture du menu : durée de l'appel `ouvrir()` | 1 042 / 938 / 686 → **938 ms** | 32 / 14 / 23 → **23 ms** | finA1-3 / finB1-3 |
| 1re ouverture du menu : pire image des 15 suivantes | 1 066 / 963 / 709 → **963 ms** | 57 / 32 / 42 → **42 ms** | idem |
| 1re ouverture de la carte (M) : pire image | 789 / 526 / 610 → **610 ms** | 30,0 / 30,9 / 29,9 → **30 ms** | idem |
| Ombre de contact du compagnon (rejouée) | 69 / 63 / 49 / 36 / 30 / 42 → **45 ms** | 7,7 / 5,4 / 12,4 / 5,1 / 3,1 / 5,8 → **5,6 ms** | même processus, 6 essais |
| Gel du compagnon : pire image des 25 s d'attente après « monde prêt » | 692 / 698 / 720 → **698 ms** | 59 / 59 / 56 → **59 ms** (plus d'image longue) | bA1-3 / bB1-3 |
| Gel du compagnon : écouteurs différés de `Ragdoll.fige` (`_apres_chute`) | 673 / 677 / 700 → **677 ms** | 8,0 / 7,6 / 10,9 → **8,0 ms** | idem |

Coût déplacé sous l'écran de chargement, mesuré à froid dans un processus neuf : `preparer_ouverture` 1 318 / 1 032 / 621 →
**1 032 ms** (prep1-3) ; `BouclierNordique.materiaux()` 742 / 1 408 / 691 → **742 ms**, et le sang séché ×2 11-25 ms (mat1-3).
Le chargement s'allonge donc d'environ 1,8 s sur cette machine chargée. C'est du temps sous l'écran de chargement, que le
joueur payait de toute façon une fois, en pleine partie (menu, carte, ~10 s après l'arrivée). Le dernier lot (b*, mat*, prep3)
a tourné alors que la machine était moins chargée (chargement 43-73 s au lieu de 78-136 s).

Essais supplémentaires, plus anciens (attente de 15 s, parfois mêlés à la famille F) : appel `ouvrir()` A 1 642 / 1 270 ms,
B 51 / 45 / 66 ms ; carte A 1 250 / 1 417 ms, B 28 / 31 / 26 ms.

Toutes les sorties brutes sont dans `/tmp/e5/*.out` (non versionné). Pour reproduire : `bash /tmp/godot_slot.sh <godot> --headless --max-fps 60 --path <worktree> --script res://technical_audit/outils/sonde_saccades.gd -- --nouvelle --test-butin --config-joueur --env-maison --critters --meteo=auto --seg=menus_detail,compagnon --passes=1 --attente=30 [--sans-opti-menu] [--sans-opti-bouclier]`.

## 4. Fichiers modifiés
- `scripts/monde.gd` : 2 blocs dans `_ready`, après `EffetsSol.preparer_couche` (menu ; matériaux du bouclier et du sang).
- `scripts/menu/menu_personnage.gd` : `preparer_ouverture()`.
- `scripts/menu/onglet_carte.gd` : `preparer()`.
- `scripts/crypte_donjon.gd` : `ombre_contact`, l'ombre calculée par boîte de segment (même image).
- `technical_audit/outils/sonde_saccades.gd` (nouveau) : la sonde.

## 5. Ce qui reste
- Refaire l'A/B sur machine calme pour avoir des durées absolues.
- Familles C, D, E et A ci-dessus.
- Il reste dans la même image du gel du compagnon : le sang séché, ~15-30 ms (désormais fait au chargement), et
  `_apres_chute` sans le bouclier, ~9-17 ms.
