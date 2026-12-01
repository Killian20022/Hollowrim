# Coop : PvP (sorts, télékinésie, flèches entre joueurs)

Réglage `pvp` : actif par défaut ; case « Combat entre joueurs (PvP) » dans Multijoueur > Héberger (choix de l'hôte, sauvegardé dans
`user://multijoueur.cfg`, section `multi`, clé `pvp`, diffusé aux invités par `pvp_reglage`, rediffusé toutes les 3 s). Argument `--sans-pvp`
(après `--`) : PvP coupé pour cette instance (rien ne passe, comme avant : aucun tir allié).

## Code
- `scripts/reseau/pvp_coop.gd` (`PvpCoop`) : cibles (`cibles`, `avatars_cibles`, `pvp_cible`), coups (`coup`, `frapper_sort`, `coup_fleche`, `coup_objet`),
  états (`op` : tenir / projeter / lacher), validation hôte, évènements `pvp_coup`, `pvp_op`, `pvp_reglage`.
- `scripts/reseau/pvp_victime.gd` (`PvpVictime`, enfant du joueur local) : perte de contrôle pendant la saisie, vol balistique après le lancer,
  dégâts d'impact limités (jamais mortels), ralenti à l'atterrissage.
- Branchements minimaux : `lanceur_sorts.gd` (`PvpCoop.cibles` à la place de `Elements.cibles_dans`, `frapper` route vers `PvpCoop.frapper_sort`),
  `zone_magie.gd`, `projectile_sort.gd` (candidats), `projectile.gd` (flèche du joueur), `sorts_esprit.gd` (un avatar = marionnette : `_envoyer_ennemi` -> `PvpCoop.op`),
  `telekinesie.gd` (objets lancés qui percutent un joueur), `ecran_multi.gd` (case), `reseau_projectiles.gd` (installation).

## Autorité
L'attaquant (hôte ou invité) demande ; l'hôte valide (PvP actif, pairs connus, victime debout, portée 160 m, cadence 30 ms, dégâts bruts <= 120)
puis applique : dégâts × 0,6, plafonnés à 40 % de la vie max de la victime (pas de one-shot). Le coup est résolu CHEZ LA VICTIME
(`CombatCoop.EV_SUBI` : armure, garde, esquive, mise « à terre » par `ATerre`, relevable). Les dégâts continus (rayons, souffles) sont regroupés
par 0,12 s côté attaquant. Saisie (lévitation / vortex d'attraction) : l'attaquant envoie `tenir {p}` à 10 Hz, l'hôte route vers le propriétaire
de l'avatar qui perd le contrôle (`en_dialogue`) et suit le point ; sans nouvelle depuis 0,6 s il retombe ; `projeter` / `lacher` = impulsion.

## Limites connues
- Statuts de sort (brûlure, gel prolongé, etc.) non appliqués aux joueurs : seuls dégâts, recul, ralenti (gel) et secousse (choc).
- Mêlée entre joueurs et armes lancées « à la main » (`arme_lancee.gd`) non traitées (hors chantier) ; armes/objets télékinésés : oui.
- Ragdoll du joueur projeté : voir « Ragdoll des joueurs » ci-dessous (le vol balistique ne sert plus que de repli : `--sans-ragdoll-joueur`, squelette incomplet, lâcher sans impulsion ni saisie).
- Jamais testé sur 2 PC / Internet (localhost, headless).

## Tests
`bash outils/test_pvp.sh [pvp|sans]` : 2 instances ; passe PvP (boule de feu, éclair en chaîne, rayon noir, glace, flèche dans les deux sens, répulsion,
saisie + lancer par lévitation, coups falsifiés refusés/plafonnés) puis passe `--sans-pvp` (rien ne touche, pas de saisie). `test_projectiles.sh` passe désormais `--sans-pvp`
(ses scénarios supposent l'absence de tir allié).

## Ajouts (fusion avec integ/telekinesie_1123 @ 7ef957db)
- Mêlée : `mains._resoudre_impact` route un coup d'arme sur un avatar vers `PvpCoop.coup_melee` (`TraceLame.cible_de` reconnaît les avatars en PvP) ; même autorité hôte et mêmes plafonds. Arc équipé = pas de mêlée dans le jeu (les flèches à bout portant passent par `projectile.gd`).
- Objets / armes TK et lancés : `ImpactsLances._appliquer` envoie les dégâts d'un avatar vers `PvpCoop.coup` (courbe `DegatsObjets` × règle PvP), la lame se plante (jamais « traverse ») ; `DegatsObjets.apres_impact` projette l'avatar via `pvp_op`. Sans PvP : l'objet traverse l'avatar.
- Brûlure (dégâts sur la durée, 50 %, jamais mortelle, `pvp_statut`) et gel prolongé (ralenti >= 2,5 s) appliqués aux joueurs.
- `test_projectiles` (flèche fichée chez l'invité) et `test_monde_vivant` échouent aussi sur 7ef957db seul (vérifié) : pas de régression.

## Ragdoll des joueurs (net/ragdoll_joueurs)
Un joueur projeté (`projeter`, ou `lacher` après une saisie : télékinésie, Lévitation, Répulsion, Attraction, explosion…) passe en RAGDOLL comme les ennemis
(`scripts/reseau/ragdoll_joueur.gd`, `RagdollJoueur`, enfant du joueur ; mêmes briques que `scripts/magie/ragdoll_esprit.gd` : vol, repos « posé et immobile »,
relevé Releve_Dos / Releve_Ventre capturé avec fondu depuis la pose du ragdoll).
- **Autorité = la victime** : son client simule son corps. Sa capsule suit le bassin (la caméra aussi : vue 3e personne le temps de la chute, vue d'avant rendue
  ensuite), les contrôles restent coupés (`en_dialogue`) jusqu'à la fin du relevé, puis `PvpVictime._ragdoll_fini` rend le contrôle (comme `_arreter`).
- **Réplication** : évènement fiable `ragdoll_joueur` (`vol {v, w}`, puis `releve {pos, lacet, clip}`), relayé par l'hôte (`avatars_coop.gd`) ; drapeau
  `F_RAGDOLL` dans l'état compact (repli : démarrage sans annonce, ou relevé local si le drapeau retombe sans `releve`). Les observateurs rejouent un
  ragdoll cosmétique (sans dégâts) rappelé par un ressort vers le bassin répliqué, puis le même relevé au même endroit.
- **Dégâts** : inchangés (`PvpVictime._choc`) : impact mur/objet (perte de vitesse brutale > 7 m/s) et arrivée au sol (vitesse de chute) ; jamais mortels
  (1 PV minimum, 35 % de la vie max au plus). Les dégâts de coup du sort restent résolus par `PvpCoop` (× 0,6, plafond 40 %).
- Mort / à terre pendant la chute : la gestion s'arrête (mort : le corps reste en ragdoll = cadavre ; à terre : retour à l'animation). `Joueur.ressusciter`
  appelle `PvpVictime.reinitialiser()` : `tenu`, `en_vol`, brûlure et ragdoll remis à zéro (avant : un joueur mort pendant une saisie gardait `tenu`).
- Pendant le ragdoll (vol ou relevé), une nouvelle saisie (`tenir`) est ignorée ; une nouvelle projection s'ajoute à la vitesse du corps.
- Limites : trajectoires des observateurs proches, pas identiques (ressort) ; place finale = celle de la victime ; jamais testé sur 2 PC / Internet.
- Test : `bash outils/test_ragdoll_joueurs.sh` (2 instances headless ; `EXTRA=--sans-ragdoll-joueur` = comportement d'avant, doit échouer).
