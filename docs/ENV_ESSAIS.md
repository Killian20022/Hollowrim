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
