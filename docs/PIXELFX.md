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
