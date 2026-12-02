# PixelFX : étude et lecteur (branche fx/pixelfx_etude, 2026-12-01)

Source : https://github.com/patch-gg/pixelfx (licence MIT, commit 5294518 du 2026-11-12, 232 effets en JavaScript). Cloné hors projet
(`/tmp/pixelfx_src`), outil d'export `tools/render.mjs` lu avant lancement (aucune dépendance : seul ffmpeg est appelé, pour les GIF) et lancé avec bun.

## Ce qui est livré (ADDITIF : aucun effet existant modifié)
| Fichier | Rôle |
|---|---|
| `scripts/fx/pixel_fx.gd` (`PixelFx`) | lecteur : planche PNG + JSON Aseprite -> billboard animé, cache, pool, plafonds, passerelle `PixelFx.evenement` |
| `shaders/pixel_fx.gdshaderinc`, `pixel_fx_mix`, `pixel_fx_add` | carré de pixels entiers face caméra, filtre au plus proche, occlusion `magie_occ`, calque de la couche fine |
| `assets/fx/pixelfx/*.png|json` (13 planches) | recolorées avec les rampes de la bible, exportées par `outils/pixelfx/export_game.mjs` + `config.json` |
| `scenes/demo_pixel_fx.tscn`, `scripts/fx/demo_pixel_fx.gd` | galerie AVANT (jeu) / APRES (PixelFX), `--perf`, vidéo |
| `outils/test_pixel_fx.gd` | test headless (planches, convention shader, pool, plafonds, passerelle) |

Régénérer : `bun outils/pixelfx/export_game.mjs <pixelfx_src> outils/pixelfx/config.json assets/fx/pixelfx` puis `--import`.
Le script recadre, ajoute une marge de lueur et retire les pixels sous le seuil d'opacité (`alpha_min`, 0,3 par défaut : pas de halo lissé, la bible interdit les dégradés).

## Conventions respectées
- Additif = `blend_premul_alpha` avec `ALPHA = 0` (jamais blend_add + ALPHA : masse noire) ; mélange = `blend_mix` ; nœud sur `CoucheMagie.CALQUE` (1 pixel de sprite = 1 à 3 pixels écran en couche fine, même carré dans le monde en rétro) puis `ps1_post`.
- Filtre `filter_nearest`, taille d'un pixel de sprite arrondie à l'entier (quarts de pixel en dessous de 1), plafond 70 % de la hauteur d'écran, fondu à moins de 1,6 m de l'œil (`fondu_oeil: false` pour un effet tenu en main).
- Pool : `MAX_ACTIFS` 32, `POOL_GARDE` 16, planches et matériaux en cache ; aucune lumière dynamique. Un objet libéré n'est pas toujours `== null` : `is_instance_valid` partout.

## Brancher sur le réseau (NON fait, à décider)
`reseau_projectiles.gd` (l.390-399, 452, 462) et `lanceur_sorts.gd` (l.314-348) appellent `EffetsMagie.impact(ecole, point, normale, force)`. Pour essayer un effet :
`PixelFx.evenement("impact", s.ecole, point, normale, k)` juste après, côté tous les pairs (aucun état à répliquer : l'effet est local et déterministe par planche).
`export_presets.cfg` : ajouter `assets/fx/pixelfx/*.json` à `include_filter` avant tout export.

## Verdicts
Voir le rapport de session et `Jeux/rendus/pixelfx_2026-12-01/` (planches avant/après, film, mesures).

---

# PixelFX v2 : distance, statuts, neige, eau (branche fx/pixelfx_v2, 2026-12-01)

Base : 79855b16 (sorts déjà en style Pixel) + cherry-pick de 4aaf3d73 (lecteur, planches, shaders, licence MIT). Le premier essai posait les sprites en gros plan
devant la caméra : décevant (anneaux debout, aucune profondeur). v2 ne les met que là où un sprite 2D passe bien : **de loin et de face**, en **statut** sur un ennemi,
et pour le **petit décor**. Tout est derrière `--pixelfx` (ou Options > Affichage > « Effets PixelFX », défaut : ACTIVÉ) ; `--sans-pixelfx` coupe,
`--sans-pixelfx-neige` garde la neige du jeu avec le reste. Rien n'est supprimé : les effets du jeu restent ceux de près et ceux en main.

| Fichier | Rôle |
|---|---|
| `scripts/fx/pixel_fx_loin.gd` (`PixelFxLoin`) | choix par distance (6 m : jeu seul, 8 m : PixelFX seul, fondu entre), impact / projectile / statut |
| `scripts/magie/effets_magie.gd` | 3 crochets : `impact`, `projectile_visuel`, `statut_cible` (donc sorts du joueur, des ennemis, du réseau) |
| `scripts/fx/pixel_fx.gd` | + `loin` (fondu de distance par sprite), `joue`, `prolonger` ; catalogue + 9 planches |
| `scripts/fx/pixel_fx_plat.gd` + `shaders/pixel_fx_plat.gdshader` | sprite d'eau POSÉ À PLAT sur la surface (le sprite écrasé de PixelFX remis à l'échelle en profondeur) |
| `scripts/fx/pixel_fx_eau.gd` | clapotis lointains sur l'eau libre + gerbe quand un nœud des groupes surveillés tombe à l'eau ; posé par `monde.gd` |
| `scripts/fx/pixel_fx_neige.gd` + `assets/fx/pixelfx/flocons.png` | flocons de `weather/snow` (atlas 9x9 extrait par `outils/pixelfx/glyphes_neige.mjs`) à la place de `Neige` |
| `outils/pixelfx/config_v2.json` + `export_game.mjs` | export des planches v2 ; options `t_min`, `drop` (retire le mannequin des statuts), `dense` (retire les images où le corps est plein) |
| `scenes/demo_pixel_fx_v2.tscn`, `scripts/fx/demo_pixel_fx_v2.gd` | démo AVANT/APRÈS : mêmes plans avec ou sans `--pixelfx` ; `--lieu=dehors|crypte --nuit --cible=15 --fps --sans-hud` |

Palettes : rampes du projet (braise, glace, foudre = bible visuelle / DIRECTION_ARTISTIQUE.md), jamais de blanc ni de noir purs. Additif = `blend_premul_alpha`, `ALPHA = 0` ;
les planches de statut passent en mélange (`mix`) quand l'additif se lave sur la neige de jour. Tout passe par `ps1_post` (grain PS1).

Verdicts effet par effet : voir `Jeux/rendus/pixelfx_v2_2026-12-01/RAPPORT.md`.

---

# PixelFX v3 : magie complète + correctifs (branche fx/pixelfx_v2, 2026-12-01)

**Bug du lecteur corrigé** (`shaders/pixel_fx.gdshaderinc`) : sous Vulkan l'espace de projection est retourné (`PROJECTION_MATRIX[1][1] < 0`), les sprites étaient
dessinés À L'ENVERS autour de leur pivot ; un effet posé au sol pendait sous le sol, était jeté par l'occlusion et seuls ~10 px du bas restaient visibles
(d'où les éclaboussures et les effets « minuscules » du film v2). Le signe est maintenant pris en compte. Tout effet PixelFX posé au sol en profite.

**Lumière des lieux sombres** : `PixelFxLoin.gain_lieu()` lit l'ambiance de la caméra active et multiplie l'éclat des planches (1 en plein jour, jusqu'à 2,6 en crypte / de nuit),
car les sprites ne sont pas éclairés et leurs tons moyens se noyaient dans le noir. Statuts un peu plus grands (m_px 0,065).

**Magie** (`scripts/fx/pixel_fx_magie.gd`, `PixelFxMagie`, 8 nouvelles planches `outils/pixelfx/config_v3.json`) : zones (feu : anneau de flammes ; glace : nova + pics ; électricité : éclairs du ciel ;
soin : cercle), réactions (vapeur, décharge, décharge incendiaire), décharge « orage », chaîne d'éclairs, impact électrique en anneau régulier (thunderclap, remplace zap-hit).
Même règle de distance que v2 (jeu seul < 6 m, PixelFX seul > 8 m, fondu entre) ; à plus de 8 m l'effet du jeu de la zone / réaction n'est plus dessiné.
**Exclusions (jamais d'appel)** : ténèbres (rayon noir, explosion obscure, corruption, réactions d'ombre), force (télékinésie, répulsion, attraction = « esprit »), protection (boucliers).
Eau : l'éclaboussure d'un objet qui tombe est un geyser (`eau_geyser`) ~2,5 fois plus haut, avec deux ondes à plat plus larges.
**Option** : Options > Affichage > « Effets PixelFX » (défaut : activé ; coupe toutes les familles) ; `--sans-pixelfx` coupe ; `--sans-pixelfx-neige` garde la neige du jeu.
Test : `godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx_magie.gd -- --pixelfx`.

**Passe 3 : PixelFX à toutes les distances** (feu, glace, électricité, soin ; ombre / force / protection toujours exclus) : plus de « jeu seul sous 6 m ».
`PixelFxLoin.poids()` ne pilote plus que la réduction de l'effet du jeu (JEU_PROCHE 6 / JEU_LOIN 8). Projectiles, impacts, zones, réactions, décharge, chaîne, statuts et enchantement jouent partout.
Lisibilité en 1re personne : option `reduit_proche` (échelle réduite à l'approche de l'œil, `PixelFxLoin.REDUIT`), `fondu_oeil` (fondu 0,6-1,6 m), `PixelFxLoin.boost()` (jusqu'à x1,7 à 14 m et plus).
Aura de main (`PixelFxLoin.aura`, appelée par `effets_magie.aura_main`) : feu / glace / électricité uniquement (un seul sprite, éteint à intensité nulle).
Soin : plus d'aplat (le shader magie_sol quantifie l'alpha à 0,33 minimum, donc remplissage 0 ; lumière de zone / 2) ; cercle runique doré + trèfles. Nouvelles planches : `vapeur_nuage`, `feu_tornade`.
Démo : plans `v3_soin`, `v3_gel`, `v3_enchant` dans `demo_pixel_fx_v2.gd`.

# PixelFX v3 : combat (branche fx/pixelfx_combat, 2026-12-01)

`scripts/fx/pixel_fx_combat.gd` (`PixelFxCombat`) : catalogue de 9 planches `assets/fx/pixelfx_combat/` (export `outils/pixelfx/config_combat.json`),
choix de l'effet. Branché : `GerbePixels.emettre` (sang, chair, draugr, os, étincelles ; paramètre `sprite := false` pour les sorts/décor, utilisé par `effets_sol`),
`mains.gd` (parade, garde brisée, épée et bouclier), `combat_ennemi.effets_blocage`, `RetourCoups.mur` (bois, pierre, coup de masse au sol), `projectile.gd` (flèche dans un mur).
Le sprite s'ajoute à la gerbe, qui est allégée à 60 %. Coupure : `--sans-pixelfx-combat` / `--sans-pixelfx` ; `--pixelfx-combat` force ; sinon option Affichage « Effets PixelFX : combat » (sous-option, active si l'option principale l'est) (défaut activé).
Films : `outils/film_combat_pixelfx.gd` ; FPS : `outils/perf_pixelfx_combat.gd`. Modif de `pixel_fx.gd` : `existe` et `charger` seulement (catalogue/dossier combat).
Passe 4 (2026-12-01) : os = gerbe de 9 pointes ocre/or (liseré sombre 2 px, tenue ~0,3 s), draugr = tache nuancée brun-sang/rouille/orange plus petite, masse au sol = disque de choc + anneau blanc épais + mottes anguleuses (échelle x1,9, lisible à 5-8 m) ; planches générées par `outils/pixelfx/gen_combat_pixel.mjs`. Film : `outils/film_combat_pixelfx.gd -- --plans=os,draugr,sol` (cas à 2,3 / 5 / 8 m).

# PixelFX monde, passe 2 : eau, flocons, casse, crypte (branche fx/pixelfx_monde, 2026-12-01)

Principe inchangé (sprites pixel dans la caméra du monde, `PixelFxMonde`, champ `monde` du catalogue), mais les nouvelles planches sont PROCÉDURALES
(`outils/pixelfx/gen_monde_v2.gd`, originales, sans ressource externe) : pixels francs, rampes bleues / brunes / grises, contraste lisible sur la neige de
jour comme sur l'eau sombre (les planches « water/splash » de PixelFX étaient blanc-cyan pâle : invisibles sur la neige).

| Effet | Où | Détail |
|---|---|---|
| `eau_pas` | `MateriauSol.pas` (joueur), `PixelFxEau` (bêtes / ennemis qui marchent dans l'eau) | gouttes en arc + jet, anneau 6 images seulement |
| `eau_plouf` | `MateriauSol.atterrissage` (réception), `PixelFxEau.gerber` (tout nœud des groupes surveillés qui tombe à l'eau) | colonne, couronne de gouttes à traînée |
| `eau_sortie` | `PixelFxEau` (joueur, bêtes, ennemis qui quittent l'eau après > 0,6 s) | gouttes qui retombent des jambes |
| `casse_poussiere`, `casse_gravats` | `PixelFxMonde.poussiere` / `.pierre` (casse d'objets, mur fragile) | nuage à 4 tons, bords francs, éclats balistiques |
| `poussiere_crypte` | `MateriauSol` (pas / réception de pierre sous terre), levier | poussière de pierre grise |
| `poussiere_tombe` | `Tertre._tirer_levier` (herse qui monte) | grains qui tombent + nuage au sol |
| flocons | `PixelFxNeige` + `shaders/pixel_fx_flocon.gdshader` | carrés NETS de 1-2 px (croix de 3 px près de l'œil), 2 tons, accrochés à la grille ; blizzard par `cycle.tempete` |

Règle : JAMAIS d'effet permanent sur la surface de l'eau (`N_CLAPOTIS = 0`), tout est ponctuel (pas, chute, sortie). Pas de chute de neige des branches / toits :
aucun effet de ce genre n'existe dans le jeu (rien n'a été inventé). Feux, torches, brasiers : inchangés (validés).
`--sans-pixelfx-monde` coupe les bouffées ; `--sans-pixelfx-neige` garde la neige du jeu. Captures : `outils/capture_pixelfx_monde_v2.gd`.

# PixelFX v3 : créatures (branche fx/pixelfx_creatures, 2026-12-01)

Famille CRÉATURES : morts, réveils, souffle et course des bêtes, respawn du joueur, butin. Tout est dans `scripts/fx/pixel_fx_creatures.gd` (`PixelFxCreatures`) ;
même interrupteur que PixelFxLoin (`--pixelfx` / `--sans-pixelfx` / Options > Affichage). Les effets du jeu restent (ragdoll, sang, os, gerbes) : PixelFX AJOUTE
poussière, cendres, givre et âme, et remplace seulement le nuage de particules du dragon.

| Événement | Crochet (1 ligne) | Effet |
|---|---|---|
| mort d'un ennemi / PNJ / bête (hôte ET invité : marionnettes) | `CombatEnnemi.effets_mort` | `poussiere_os` (neige/os/froid selon la matière) à la chute, `cendres` si sort de feu, `eclat_glace` si sort de glace, `flamme_esprit` qui monte (âme du draugr) |
| réveil d'un draugr | `draugr._reveiller` | neige soulevée + buée froide |
| bêtes (loup, cerf, cheval...) | `BeteQuat._process` | `souffle` toutes les 4-6 s à l'arrêt, poussière de neige à la course ; plafond 22 effets actifs, rien à plus de 26 m |
| respawn du joueur | `joueur.ressusciter` | `respawn_pilier` (lueur d'esprit, fondu de sortie) |
| butin qui jaillit | `butin._jaillir` | `butin_eclat` doré |
| dragon (impact au sol) | `dragon._poudrerie` | `poussiere_os` géante à la place des particules |

Planches : `outils/pixelfx/config_creatures.json` (dirt-explosion avec rampes os et cendres, frost-breath, respawn-beam, collect-burst). Lecteur : `fondu_fin` (fondu de sortie).
Test / film / mesure : `outils/film_pixelfx_creatures.gd` (en-tête).

### Créatures, passe 2

- Perf : les planches `"monde": true` (shader `pixel_fx_monde`) sont dessinées dans la caméra du monde (calque 1) et ne réveillent jamais la couche fine magie. Écart FPS mesuré en A/B alterné : 7,5 %, -3,4 %, 4,4 % (machine bruitée).
- Actif par défaut ; coupure : option `pixelfx_creatures` (menu Options) ou `--sans-pixelfx-creatures`.
- `colonne_esprit` (âme du draugr, pilier de respawn, échelle 6) ; respawn aussi pour les avatars distants (mort → vivant).
- Limites : souffle/poussière des bêtes peu lisibles de nuit sur la neige ; cadrage crypte non obtenu.

## Passe 3 (creatures)
- Nouvelles planches (generees par outils/pixelfx/gen_creatures_v3.py) : neige_gerbe, buee_froide, butin_or, respawn_lueur (mode monde).
- Correctif shader pixel_fx_monde.gdshaderinc : sprites inverses verticalement en camera monde (PROJECTION_MATRIX[1][1] < 0 sous Vulkan).

---

# Intégration des 5 branches (integ/playtest_1201)

Interrupteur unique : Options > Affichage > « Effets PixelFX » (`affichage/pixelfx`, ACTIF par défaut) coupe magie, flocons, eau, monde, combat et créatures.
Sous-options (actives par défaut) : « Effets PixelFX : combat » (`pixelfx_combat`) et « Effets PixelFX : créatures » (`pixelfx_creatures`).
`--sans-pixelfx` coupe tout, `--pixelfx` force tout (combat : `--pixelfx-combat` / `--sans-pixelfx-combat` ; créatures : `--sans-pixelfx-creatures`).
Un seul chargeur (`PixelFx.charger`) : catalogue du lecteur + `PixelFxMagie.CATALOGUE` + `PixelFxCombat.CATALOGUE` (dossier `assets/fx/pixelfx_combat/`), clé `fichier` pour réutiliser une planche.

---

# PixelFX magie v4 : foudre de zone, foudre sur les corps, ténèbres (branche fx/magie_v4, 2026-12-01)

Code : `scripts/fx/pixel_fx_v4.gd` (`PixelFxV4`), appelé depuis `PixelFxMagie` (zone, réaction, décharge, chaîne), `PixelFxLoin.impact` / `statut`, `EffetsMagie.rayon_noir`.
Coupure : `--sans-v4` (ne coupe QUE la v4 : sert à l'AVANT des films) ; sinon mêmes interrupteurs que PixelFX. Force et protection : inchangées (exclues). L'exclusion « ombre » est LEVÉE.

| Cas | Effet |
|---|---|
| Zone d'électricité | 4 à 6 éclairs `foudre_coup` (lightning-strike du pack, sans la phase de repérage) à des points au hasard du rayon, décalés de 0,16-0,34 s ; chacun : gerbe d'étincelles au sol (`foudre_etincelles`, procédural), lumière brève, claquement + grondement (`SonsMagie.coup_foudre`). Les éclairs du ciel de la zone du jeu sont coupés (`gestion_magie.gd`, tempête statique) |
| Impact de foudre sur un corps (éclair direct, chaîne, décharge, zone) | zap du pack au point touché ; un arc `foudre_arc` (procédural, `outils/pixelfx/gen_foudre_v4.gd`) par os du squelette (os -> premier enfant, du haut vers le bas, 12 au plus, décalés de 30 ms) orienté le long de l'os (`axe`) ; flash de silhouette en 3 paliers (0,16 s, `shaders/pixel_fx_flash.gdshader`, additif ALPHA = 0, `material_overlay` rendu ensuite) ; étincelles aux pieds. Anti-rafale 0,3 s par corps |
| Ténèbres : impact | deux flammes d'ombre (`shadow/shadow-flames`) |
| Ténèbres : zone | tentacules (`shadow-tendrils`) et mains (`grasping-hands`) en anneau, décalés |
| Ténèbres : corruption | `status/cursed` (crâne + fumée) sur la cible |
| Ténèbres : réactions | cristaux_corrompus = tentacules ; flammes_obscures = flammes d'ombre ; arcs_violets = `shadow/soul-drain` |
| Rayon noir v5 | INCHANGÉ ; seulement de petites flammes d'ombre à son arrivée (1 / 0,4 s) |
| Comètes d'ombre | essayées (`fire/meteor` recolorée) : le sprite garde un disque jaune de lueur et une fumée grise, incohérent avec la palette -> écartées (`COMETES := false`, planche `comete_ombre` conservée) |

Planches : `outils/pixelfx/config_v4.json` (+ `gen_foudre_v4.gd`). Toutes en mode monde avec « plafond » d'éclat (`plafond` dans le catalogue, lu par `PixelFxLoin.gain_sur`) :
les planches monde ne sont pas plafonnées par le shader et le gain de nuit/crypte (x2,6) les surexposait en aplats clairs (cause de la « masse » du premier essai).
Test : `outils/test_pixel_fx_magie.gd` (exclusion ombre levée, squelette factice, flash rendu).

## v4 passe 2 : ténèbres (2026-12-02)

L'après ressemblait trop à l'avant (grands pics violets du jeu dominants, éléments du pack petits et sombres). Maintenant les éléments du pack sont le cœur visible ; les pics / carrés sombres du jeu sont réduits SEULEMENT quand `PixelFxV4.actif()` (`--sans-v4` rend le jeu d'avant, intact).

| Cas | Effet |
|---|---|
| Palette | planches `ombre_*` ré-exportées avec la rampe « ombre claire » (`#1c0e38` -> `#f7f0ff`) + liseré clair 1 px (`outline`), `alpha_min` 0,5-0,65 (retire le dôme de lueur) ; flammes : rampe sombre d'origine + liseré |
| Zone | `ombre_fissures` (procédural, posée à plat par `PixelFxPlat`, 44 images) + 4-5 tentacules / mains en anneau (0,62-0,85 du rayon, relevés de 0,16 x échelle pour que l'ellipse de base ne soit pas coupée par le sol) + 3 volutes `ombre_voile` qui montent ; pics du jeu 28 -> 1-3 (hauteur x0,4), éruption de carrés sombres coupée |
| Impact | 3 flammes d'ombre (échelle 1,05 / 0,8 / 0,7), pied sous le point touché ; touffe de tentacules seulement au sol ; débris sombres du jeu (`ten_fin_impact_debris`) coupés |
| Corruption | `ombre_voile` (procédural : voile tramé + 12 volutes qui montent, anneau aux pieds, boucle), échelle 1,2 ; fumée et éclats sombres du jeu coupés (reste `corruption_lueur`) |
| Réactions | cristaux = fissures + tentacule + main (cristaux du jeu 6-20 -> 2-5, x0,5) ; flammes_obscures = 3 flammes en boucle ; arcs_violets = volutes (la comète `soul-drain` était horizontale, écartée) |
| Explosion obscure | essayée au centre de la zone : son cœur noir fait « masse noire », retirée |

Générateur : `outils/pixelfx/gen_ombre_v4b.gd` (ombre_voile, ombre_fissures) ; export : `bun outils/pixelfx/export_game.mjs <pixelfx_src> outils/pixelfx/config_v4.json assets/fx/pixelfx` (ombre_*).

---

# PixelFX FEUX : toutes les flammes du monde (branche fx/feux_pixel, 2026-12-01)

Feux de camp, braseros, foyers, torches murales, torches TENUES (joueur, gardes), bougies et lustres : la flamme en gros pixels de `shaders/flamme_*.gdshader` est remplacée par un
sprite du pack (planches « flamme seule »). Les foyers 3D du jeu (bûches, vasques, appliques), les lumières (OmniLight), les halos et la fumée du jeu ne changent pas.

| Fichier | Rôle |
|---|---|
| `scripts/fx/pixel_fx_feux.gd` (`PixelFxFeux`) | registre de SOURCES + gestionnaire (nœud à la racine) : classement 4 fois par seconde, au plus 16 sprites (les plus proches, à portée ET dans le champ de la caméra +22°, dont 6 bougies au plus), masquage des anciennes flammes |
| `outils/pixelfx/fx_feux/*.js` + `config_feux.json` | recettes « flamme seule » (bûches, manche, vasque, halo retirés ; `glow: 0` ; fumée grise retirée ; braises gardées), palette de la bible (`#3a0f10` .. `#fff0a8`) ; copiées dans la source PixelFX par `export_game.mjs` |
| `assets/fx/pixelfx_feux/feu_{torche,bougie,brasero,camp}.png|json` | les 4 planches (24 i/s, boucles 2 à 4 s) |
| `outils/test_pixel_fx_feux.gd`, `outils/film_feux_pixel.gd` | test sans fenêtre, film / planche / mesure FPS |

Régénérer : `bun outils/pixelfx/export_game.mjs <pixelfx_src> outils/pixelfx/config_feux.json assets/fx/pixelfx_feux` puis `--import`. Nouvelle option d'export : `grey_drop` (retire les pixels gris).

## Branchements (une ligne chacun)
- `Torche.flamme_fixe` (appliques du village, braseros du mécanisme, brasiers des étals) : `PixelFxFeux.poser(parent, pos, échelle, [flamme])`.
- `Torche.construire` (torche TENUE : 1re et 3e personne, gardes) : sprite sur le pilote `flamme_torche.gd` (échelle 0,44 = la hauteur de l'ancienne flamme), le pilote garde son ressort et sa lumière.
- `FeuFixe.camp` : un sprite de grand feu (planche camp) à la place des cinq langues ; lit de braises, halos, braises, fumée et distorsion de chaleur du jeu restent.
- `CrypteDecor.finir` (crypte, grotte) et `Interieurs.finir` (maisons, forge, halle, bougies) : un sprite par flamme du MultiMesh ; le MultiMesh est masqué, le lot sert de témoin.
- Types d'après l'échelle de l'ancienne flamme : < 0,6 bougie (`feu_bougie`) ; < 1,65 torche (`feu_torche`, échelle = échelle / 1) ; au-delà brasero / foyer (`feu_brasero`, échelle / 1,7) ; camp (`feu_camp`).

## Règles
- Masquer l'ancienne flamme = `layers = 0` (pas `visible`) : la visibilité reste celle de la logique du jeu (brasero du mécanisme éteint / allumé, torche rangée, salle masquée, coupure par distance du camp) et sert de TÉMOIN : un sprite n'existe que si son témoin est visible dans l'arbre.
- Portées (m) : bougie 16, torche 38, brasero 48, camp 80 ; hystérésis 15 % ; plafond `MAX_SPRITES` = 16, compté à part (les sorts gardent leurs 32 places). Départs décalés (`t0`) et vitesse 0,9-1,1 : les torches ne battent pas toutes ensemble.
- Sprites dans la caméra du monde (`monde`, shader `pixel_fx_monde`), JAMAIS dans la couche fine magie. Pas de gain de lieu (`sans_gain`) : une flamme ne s'éclaire pas. `priorite` 1 : dessinés après la distorsion de chaleur du camp (qui relit l'image sans les transparents et coupait la flamme à 1 m).
- Coupure : `--sans-pixelfx-feux` (les anciennes flammes reviennent, rien d'autre ne change), `--sans-pixelfx`, ou Options > Affichage > « Effets PixelFX » (prise en compte en moins d'une demi-seconde). La lumière existante n'est pas modifiée.
- `export_presets.cfg` : `assets/fx/pixelfx_feux/*.json` ajouté à `include_filter` (seule modification de ce fichier).

## Petites bêtes d'ambiance (branche fx/critters)

Gestionnaire `scripts/fx/pixel_critters.gd` (`PixelCritters`), installé par `monde.gd` après `EnvMaison`. Purement visuel, local à chaque joueur (aucune réplication, aucune collision), sprites PixelFX en mode monde.
- Espèces actives : corbeau (jour, dehors : arrive du ciel, se pose, s'envole à moins de 7 m), rat (sous terre : trotte, file à l'approche), phalène (nuit, autour du feu du camp / des feux fixes ; part si vent fort).
- Espèces retirées (note < 7, opt-in via `--critters=lievre,poisson`) : lièvre blanc (blanc sur blanc, dessin trop « dessin animé »), poisson sauteur (lac gelé, pas d'eau libre).
- Plafonds : 10 bêtes au total, par espèce (corbeau 3, rat 3, phalène 3), `MAX_FX_JEU=22` effets PixelFX ; aucune naissance pendant un combat (ennemi en alerte / coup récent).
- Option « Petites bêtes » (Options > Affichage, activée par défaut, liée à PixelFX) ; drapeaux `--sans-critters` (coupe), `--critters[=liste]`, `--critters-graine=N`, `--critters-densite=F` (tests / films).
- Planches générées par `outils/pixelfx/gen_critters.py` (+ `config_critters.json` pour le corbeau en vol issu du pack) dans `assets/fx/pixelfx/` (déjà couvert par l'include_filter : export_presets.cfg inchangé).
- Tests : `outils/test_critters.gd` (headless `--fixed-fps 60`) ; film `outils/film_critters.sh` ; FPS `outils/perf_critters.sh`.

# PixelFX v3 : pickups, butin et coffres (branche fx/pickups, 2026-12-02)

Catégorie « pick ups » du pack (`src/fx/pickups` du clone du pack : chest-open, loot-beam, collect-burst, xp-orb, key-glint…), version SOBRE (nordique sombre) : ni pièces qui jaillissent,
ni pilier de lumière, ni gros éclat. Tout est dans `scripts/fx/pixel_fx_pickups.gd` (`PixelFxPickups`), sprites en mode monde (champ `monde`, shader `pixel_fx_monde`, caméra du monde),
plafond `MAX_ACTIFS` de PixelFx, planches NEUTRES (`pk_*`, rampe grège) teintées à l'exécution par rareté (couleurs de `ButinTables.COULEURS_RARETE`).

| Événement | Crochet | Qui le voit | Effet |
|---|---|---|---|
| ouverture d'un coffre | `CoffreCouvercle.ouvrir` (+ `Butin._jaillir` si le coffre n'a pas de couvercle, dédoublonné 1 s / 1,5 m) | TOUS (l'ouverture est déjà répliquée : `_pris_ailleurs` rouvre le couvercle) | `pk_eclat` + `pk_coffre` (étincelles qui montent) ; rare : 2e volée ; royal ou unique : doré, plus large |
| butin d'un corps / objet lâché | `Butin._ready` / `_apres_fouille` (`_maj_lueur`) | chaque machine (le butin existe chez tous) | `pk_lueur` en boucle au sol tant qu'il reste des objets ; peu commun = vert très faible, rare = bleu, épique = violet, unique / légendaire = or ; commun = rien ; éteinte quand le corps est vidé ; 6 lueurs au plus |
| ramassage | `ButinTables.prendre` (fenêtre de butin, fouille, objets uniques, objets vivants) | seulement celui qui ramasse | `pk_orbe` (queue de comète, rareté la plus haute) file de devant-bas vers le bas de l'écran (3e personne : vers le torse), 0,34 s ; 1 par 0,25 s |

**Passe 2 (2026-12-02)** : lueur = petit halo bas tramé (passe 3 : petit, en damier, plus de barre ; base nette, trait sombre dessous pour lire sur la neige) + 6 paillettes en croix de 3 px cerclées de sombre (1 px) qui montent lentement jusqu'à ~0,7 m, teinte de rareté saturée (`outils/pixelfx/fx_pickups/loot-glow.js`, échelle 0,95 à 1,25) ;
ramassage = orbe plus gros (`collect-orb.js`, tête cerclée + queue, `DUREE_ORBE` 0,35 s, `m_px` 0,013) qui file vers le bas de l'écran ; coffre commun : 20 étincelles au lieu de 14 ;
**rareté du coffre calculée à l'ouverture** : `tertre._coffre_ouvert` / `grotte_jeu._coffre_ouvert` posent `CoffreCouvercle.rarete = rarete_max(objets réels)` juste avant `ouvrir()` (la valeur posée à la création n'est qu'un repli, ex. ouverture par un autre joueur) ;
le coffre royal est plus large + 2e volée, mais sa teinte suit le contenu réel. Film : `outils/film_pixelfx_pickups.gd -- --v2` (ralenti x0,5 sur ouverture et ramassage, encart « Commandes » et compteur d'IPS masqués).

Raretés du jeu : `commun, peu_commun, rare, unique` (`ButinTables.RARETES`) ; `epique` et `legendaire` sont déjà prévus dans `PixelFxPickups.TEINTES` si le jeu les ajoute.
`CoffreCouvercle.rarete` est posée à la création du couvercle (`tertre.gd`, `grotte_jeu.gd`) d'après le contenu du coffre.
Option : Options > Affichage > « Effets PixelFX : butin et coffres » (clé `pixelfx_pickups`, active par défaut, dépend de l'option PixelFX principale) ; `--sans-pixelfx-pickups` coupe, `--sans-pixelfx` coupe tout.
L'éclat doré de `PixelFxCreatures.butin` reste pour les corps d'ennemis ; pour les coffres il est remplacé par l'éclat sobre.
Les effets de coffre passent en `process_mode ALWAYS` (option `toujours` de `PixelFx.jouer`) : la fenêtre de butin met le jeu en pause à l'ouverture.

Planches : `outils/pixelfx/config_pickups.json` ; effets dérivés du pack (MIT) `outils/pixelfx/fx_pickups/loot-glow.js` (dérivé de loot-beam sans l'épée ni le pilier) et `chest-sparks.js`,
copiés dans le clone du pack par `export_game.mjs` (clé `module`). Aucun nouveau dossier de json (même `assets/fx/pixelfx/*.json` : `export_presets.cfg` inchangé).
Test : `godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx_pickups.gd` (et `-- --sans-pixelfx-pickups`). Film / FPS : `outils/film_pixelfx_pickups.gd` (en-tête).

## Feux v2 (branche fx/feux_v2, 2026-12-02)
- **Taille MONDE constante** : le shader `pixel_fx_monde` arrondissait la taille du pixel de sprite à un entier d'écran (et la plafonnait à 70 % de la hauteur de l'écran) : une flamme sautait de 1 à 2 px par pixel de sprite
  (+100 %) en approchant, puis était écrasée de près. Les planches de feux ont `taille_fixe` (uniform de matériau, `PixelFxFeux.CATALOGUE`) : plus d'arrondi, plafond 2,5 hauteurs d'écran.
  Mesure : `outils/mesure_feux_taille.gd` (différence d'images sprite visible / caché, hauteur en m = pixels x distance / focale).
- **Camp** : `m_px` 0,07 -> 0,036. La flamme ÉPOUSE le tas (bûches `q_feu_bois` ajustées 0,95 x 0,5 x 0,95 m, croisement à 0,35-0,44 m) : grande flamme (ratio 0,72, ~1 m de large = le tas)
  née DANS le croisement (pied 0,28 m) + trois langues (0,38 / 0,36 / 0,32) posées sur le dessus des bûches de côté. Mesure : hauteur ~1,6 m braises comprises, identique à 2 et 5 m.
- **Profondeur** : le shader monde avançait TOUT sprite de 0,3 m vers la caméra (combat : pas mangé par le corps touché) ; la flamme était donc dessinée DEVANT les bûches
  (sprite qui flotte). Uniform `avance` (défaut 0,3) ; les feux ont `avance` 0,05 (CATALOGUE) : bûches, vasque, tête de torche devant le pied de la flamme le cachent.
- **Torches** : `m_px` 0,026 -> 0,019 et grandes appliques ramenées comme les braseros (r > 1 : 1 + (r - 1) x 0,6) : l'applique de la halle (échelle 1,5) faisait ~1 m de flamme
  (2x l'ancienne) ; elle revient à la taille de l'ancienne flamme. La torche tenue garde sa taille validée (ratio 0,38 -> 0,52).
- **Perf** : classement par distance puis par CHAMP de la caméra (un sprite hors champ est rendu au pool) avant le test du témoin ; sprites sans suivi (`mobile` faux : tout sauf la torche tenue) = position posée 4 fois par seconde, pas à chaque image ; 16 sprites (6 bougies) au lieu de 24 ; portées réduites.
- Mesure FPS : `film_feux_pixel.gd -- --mesure=8 --lieu=village|crypte|halle [--seg=8000] [--contre=rien]` (A/B entrelacé, 1re passe ignorée, temps GPU / CPU de rendu ;
  `--contre=rien` : « avant » = aucune flamme du tout, `PixelFxFeux.sans_sprites`).
- Contrôle vue joueur : `film_feux_pixel.gd -- --plans=vues --images=<dossier>` (camp à 2, 5, 12 m, de face et de biais, avec la flamme puis le bois seul).
- **Passe 2 (camp)** : à 2 m le bois se lisait BLANC : la « neige qui tient » (`neige_tient.gdshaderinc`) couvrait le dessus des bûches et des pierres de la couronne,
  et l'atlas clair était surexposé sous l'OmniLight. `MobilierVillage.CALCINES` (par pose, ici `feu_camp`) : maillage à part, matériau ps1 copié, `neige_tient` 0,
  bûches brunes (teinte 0,38 / 0,25 / 0,17) à lueur rouge (émission 0,09 / 0,018 / 0), pierres enfumées (0,66 / 0,58 / 0,52). Les mêmes modèles ailleurs gardent le matériau partagé.
  OmniLight 0,9 -> 1,3 m (`FeuFixe.haut_lum`, même énergie / portée / couleur ; sol à 5 m : luminance ±3 %). Halo de face 0,6 -> 1,05 m, 2,6 -> 2,2 m, 0,28 -> 0,18.
- **Langues qui lèchent** : grande flamme plus basse (ratio 0,54, pied 0,26 m) + 4 langues sur les bûches latérales (0,50 / 0,46 / 0,40 / 0,36) PENCHÉES (0,62 / 0,52) vers
  l'extérieur : `poser(..., {"penche": k})` -> instance uniform `penche` (xyz = centre du foyer, w = cisaillement) : le haut du sprite glisse à l'écran à l'opposé du centre
  du foyer, proportionnellement à la hauteur (pied fixe sur la bûche).
- **Braises plafonnées** : particules 26 -> 16, vie 2,8 -> 1,2 s, vitesse 0,4-0,85, sans gravité montante (<= ~1,5 m au-dessus du foyer) ; braises de la planche
  coupées au-dessus de `haut_max` 1,3 m (fondu sur 0,2 m, CATALOGUE `feu_camp`).
- **Passe 3 (langues dédiées)** : `outils/gen_langues_feu.gd` dessine 3 planches `feu_langue_a|b|c` (20 x 38 px, 8 images en boucle à 24 i/s,
  palette = les 7 couleurs les plus fréquentes de `feu_camp.png`, même `m_px` 0,036 ; a courbée à droite, b fourchue, c courbée à gauche).
  Camp = lit bas `feu_camp` (ratio 0,46, ses braises) + langue centrale b (~1 m) + langues a / c sur les bûches de droite / gauche (0,55-0,8 m)
  + une petite derrière (biais) ; creux entre elles : les bûches se voient. Pierres de la couronne : bord chaud côté feu par le matériau
  (ps1 : `lueur_foyer` xyz centre / w rayon, `lueur_couleur`, émission selon la normale tournée vers le foyer ; `CALCINES` [2]), pas de lumière en plus.
  `test_pixel_fx_feux` : les langues ont 8 cases (>= 6) au lieu de 24.

# Sobriété (branche fx/sobriete_1202, 2026-12-02)

Retour sur l'exe 10 : trop d'effets PixelFX gâchaient le jeu. Règle : on ne garde que ce qui DONNE UNE INFORMATION au joueur (danger, sort qui
achève, butin de valeur, mécanisme qui s'ouvre) ou une ambiance discrète. Coupure par constantes `*_ACTIF` (code gardé, l'appel ne pose plus rien) ;
tout était local (aucun état répliqué), le réseau n'est pas touché. Captures vue joueur : `outils/capture_sobriete.gd` (en-tête). Test : `outils/test_sobriete.gd` (headless).

| Effet | Où | Décision |
|---|---|---|
| bouffée de neige des pas de course / saut / réception | `PixelFxMonde.NEIGE_ACTIF` | coupé |
| gerbe de neige (GerbePixels) à chaque pas du joueur / d'un avatar | `EffetsSol.GERBE_PAS` | coupé (empreintes, relief, réseau restent ; saut / réception gardent leur gerbe) |
| gerbe de neige à chaque foulée d'une bête / d'un ennemi qui court | `EffetsSol.GERBE_MARCHEURS` | coupé (empreintes restent) |
| poussière de casse d'objet | `PixelFxMonde.CASSE_ACTIF` | coupé |
| éclats de casse (GerbePixels) | `CasseObjets.ECLATS_CASSE` = 3, `POUSSIERE_CASSE_ACTIF` | 3 éclats au lieu de ~20, gerbe de poussière coupée (morceaux physiques, son, liquide restent) |
| gravats du mur fragile | `PixelFxMonde.GRAVATS_ACTIF` | coupé (gravats 3D, gerbe, secousse restent) |
| poussière des pas / réceptions en crypte, levier | `PixelFxMonde.CRYPTE_ACTIF` | coupé |
| poussière de la herse qui se lève | `PixelFxMonde.TOMBE_ACTIF` | gardé (une fois, signale le mécanisme) |
| poussière / neige à la chute d'un corps (toute mort, sort compris) | `PixelFxCreatures.MORT_POUSSIERE_ACTIF` | GARDÉ (retour utilisateur : « laisse juste la poussière ») |
| mort par feu (embrasement, cendres) / glace (éclat de givre) | `MORT_SORT_ACTIF` | coupé (effet pixel de mort) |
| sprite `combat_draugr` joué par effets_mort sur le coup qui tue un draugr | `MORT_ECLAT_ACTIF` | coupé (esquilles de la gerbe gardées ; l'impact ordinaire du coup reste, fx/frappe) |
| âme du draugr | `AME_ACTIF` | coupé |
| éclats de neige + buée au réveil du draugr | `REVEIL_ACTIF` | coupé |
| poussière de course des bêtes | `COURSE_ACTIF` | coupé (plus aucun calcul par image dans `BeteQuat`) |
| colonne de réapparition | `RESPAWN_ACTIF` | gardé |
| éclat doré du butin qui jaillit d'un corps | `BUTIN_ACTIF` | coupé |
| nuage de l'impact du dragon (remplace ses particules) | `DRAGON_ACTIF` | gardé |
| étincelles d'ouverture de coffre | `PixelFxPickups.COFFRE_ACTIF` | coupé (la fenêtre de butin dit la rareté) |
| lueur au sol d'un corps à butin peu commun ou mieux | `PixelFxPickups.LUEUR_ACTIF` | gardé |
| orbe de ramassage | `PixelFxPickups.RAMASSAGE` | déjà coupé |
| corbeaux, phalènes (petites bêtes) | `PixelCritters` | gardés (minuscules, jamais en combat) |

Non touchés (validés, ou suivis par d'autres branches) : sorts / magie / auras de mains, rayon noir, Arrêt du temps, météo, eau, feux, impacts de combat.
