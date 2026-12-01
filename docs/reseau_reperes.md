# Repères des alliés (multijoueur)

Voir où sont nos alliés dans la vue 3D. Code : `scripts/reseau/reperes_allies.gd` (classe `ReperesAllies`, Control posé par `hud.gd`).

- **Source** : les avatars d'`AvatarsCoop` (nœud frère du joueur). Aucun avatar (solo) = rien n'est dessiné, aucun coût au-delà d'un test par image.
- **Affichage** : losange runique 2D (taille constante à l'écran, police pixel du HUD), distance en m ; nom écrit au-delà de 14 m (en deçà : le Label3D de l'avatar).
- **Masqué** (relief, bâtiment : rayon caméra -> buste sur les `StaticBody3D`, toutes les ~0,12 s par allié) : losange creux, alpha 0,62. Les joueurs, ennemis et objets mobiles ne masquent pas.
- **Hors champ / derrière soi** : losange collé au bord de la zone utile (sous la boussole, au-dessus des raccourcis) + flèche vers l'allié. Pile derrière = bas de l'écran.
- **États** : debout = or ; à terre = rouge qui clignote (2,6 Hz), jamais atténué par un mur ; mort = gris.
- **Option** : Options > « Repères des alliés » (`Jeu.option("jeu", "reperes_allies")`, activée par défaut).
- **Tests** : `PORT=<port libre> bash outils/test_reperes_allies.sh` (2 Godot headless, `SIM="--sim-latence=120"` possible). Planche : `outils/captures_reperes.sh <dossier>` (rendu réel, vrai monde) ; coût : `outils/captures_reperes.sh --bench`.
