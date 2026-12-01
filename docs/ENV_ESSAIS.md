# Essais d'environnement (env/essais_environnement, 2026-12-01)

Tout est derrière des options de ligne de commande (arguments utilisateur après `--`), rien d'actif par défaut ; code : `scripts/env/env_essais.gd`
(+ `env_corbeau.gd`), crochet d'une ligne dans `monde.gd` (`EnvEssais.installer`), tiers dans `third_party/env_effets/` (licences : `THIRD_PARTY.md`).

| Option | Essai | Verdict |
|---|---|---|
| `--env-neige=vent` (+ `--env-vent=F|ramp`) | neige portée par le vent du monde, poudrerie, cendre des feux | option gardée, NON recommandée par défaut (gain visible seulement en mouvement) |
| `--env-brouillard=bandes` (`--env-bandes=N`) | brouillard en bandes de profondeur | rejeté (recouvre l'arrière-plan, bandes invisibles) |
| `--env-flamme=torch|pixel|les-deux` | Torch Flame (MIT) / 3D Pixelated Fire (CC0) posées à côté du feu | rejeté (feu du jeu nettement meilleur) |
| `--env-faune[=chauves,corbeaux,lucioles]` | chauves-souris (Quaternius CC0), corbeaux maison, lucioles | chauves-souris gardées en option ; corbeaux et lucioles rejetés |

Outils : `outils/env_essais.sh <dossier> <poses> [options]` (lot de vues du jeu, `FILM=<f.avi>` pour un film), `--env-fps`, `--env-bench`
(variantes permutées dans un seul lancement, écart apparié au « base » voisin). Rendus : `Jeux/rendus/env_2026-12-01/`.

## Environnement v2 (env/maison_v2, 2026-12-01) : `--env-maison[=vent,chauves]`

Code : `scripts/env/env_maison.gd` (vent visible) et `scripts/env/env_nuee.gd` (chauves-souris), crochet d'une ligne dans `monde.gd` (`EnvMaison.installer`),
shaders `third_party/env_effets/shaders/neige_maison_part.gdshader` (particules) et `neige_maison_trait.gdshader` (dessin : carré étiré le long du déplacement).
Rien d'actif par défaut. `--env-qualite=bas|moyen|haut` règle la densité (flocons / rideaux / bouffées / arbres émetteurs / chauves : 2600/450/300/8/6, 4200/950/600/14/9, 5200/1500/950/22/12).

- **vent** : suit `FeuFixe.vent` (global shader `vent_monde`). Flocons inclinés (≈ 35° d'un petit vent, ≈ 70° d'une forte rafale) et étirés en traits ; rideaux de poudrerie au ras du sol
  (bandes obliques qui avancent avec le vent, seulement sur la neige) ; bouffées blanches soufflées des couronnes des arbres proches quand la rafale dépasse ~0,5.
  Contraste : ombre bleutée le jour sur la neige blanche, teinte claire la nuit. Remplace la chute de `monde.neige` (éteinte) ; coupé sous terre.
- **chauves** : colonie accrochée la tête en bas à un plafond de la crypte, 6,5 à 10 m devant le regard ; s'envole si le joueur passe à < 5 m ou si un son non ambiant
  (combat, sort) est joué à < 18 m, passe à 1,7 m ou plus de la caméra et se repose 8 à 16 m plus loin. Ailes ouvertes ~0,85 m, battement amplifié (x1,9 sur Bat_Flying),
  lueur froide qui suit la nuée. Aucun son (aucun son de chauve-souris dans le projet).
- Essais : `--env-vent=F|ramp`, `--env-rafale-film=1` (rafale déterministe), `--env-nuee-declenche=S`, `--env-nuee-boucle`, `--env-nuee-debug=1`. Outil : `outils/env_maison.sh`.

### Environnement v2, retouches (2e passage)
- Traits au sol : courts, fins, longueur/opacité variées, fondu aux deux bouts (tramé), regroupés en filets ondulants par rafales ; densité intermédiaire (400/860/1400 rideaux, longueur x1,4), reflet des chauves-souris à 0,63.
- Nuit : taille à l'écran plafonnée, densités réduites (flocons x0,65, rideaux x0,55, bouffées x0,5).
- Bouffées de sapins : petit nuage qui tombe et se disperse (mode 2 du shader).
- Chauves-souris : matériau `chauve_reflet.gdshader` (reflet chaud sur le bord des ailes), colonie placée près d'une lumière visible, proximité minimale en vol 2,5 m.
- Le rendu natif est 640x360 mis à l'échelle x2 par le projet ; `--resolution` est ignoré, le film est agrandi x2 au plus proche voisin (identique à l'écran).
