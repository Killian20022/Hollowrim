class_name EtendueMonde
## CONTRAT DE COORDONNÉES (étape 1 de l'agrandissement, technical_audit/WORLD_EXPANSION_READINESS.md §3) : source UNIQUE de
## l'étendue du terrain généré, de la grille des morceaux et des positions des lieux. Aucune autre valeur de taille du monde ne
## doit être écrite ailleurs (GDScript ou shader) : on lit ces constantes, ou on les passe aux shaders en uniform.
## Les valeurs sont EXACTEMENT celles du monde actuel (240 m, 120 cases de 2 m, morceaux de 30 cases) : le monde n'a pas changé,
## les littéraux ont seulement été rassemblés ici (liste : technical_audit/lots/LOT_FOND_0_2.md ; contrôle :
## outils/test_contrat_coordonnees.gd). Monde continu et extensible : l'ÉTENDUE est celle du terrain généré AUJOURD'HUI, pas une
## borne du jeu ; la grille des morceaux (cle_morceau) est alignée sur l'origine et vaut pour toute coordonnée, sans limite.
## Pas d'état : constantes et fonctions pures seulement (aucune `static var`).

# --- terrain actuellement généré ------------------------------------------------------------------------------------------

## Côté du terrain généré (m) : carré centré sur l'origine (feu de camp de départ).
const TAILLE := 240.0
## Cases du maillage du terrain par côté.
const CASES := 120
## Cases par morceau du maillage (4 × 4 morceaux aujourd'hui).
const MORCEAU := 30
## Demi-côté (m) : le terrain couvre [-DEMI, DEMI] en x et en z.
const DEMI := TAILLE * 0.5
## Coin (x et z minimum) du terrain généré (m).
const ORIGINE := -DEMI
## Pas du maillage (m entre deux nœuds).
const PAS := TAILLE / CASES
## Nœuds du maillage par côté (monde.hauteurs_maillage en a NOEUDS²).
const NOEUDS := CASES + 1
## Côté d'un morceau (m). Les morceaux du terrain actuel sont alignés sur cette grille (ORIGINE est un multiple de COTE_MORCEAU).
const COTE_MORCEAU := PAS * MORCEAU

# --- bords du terrain actuel (relief en cuvette fermée : à remplacer à l'étape 3, décision DA P-4) -------------------------

## Le joueur est ramené à ±LIMITE_JOUEUR (joueur.gd) : bord jouable du terrain actuel.
const LIMITE_JOUEUR := DEMI - 12.0
## Tirage des sapins dans ±BORD_SAPINS (vegetation.gd).
const BORD_SAPINS := DEMI - 4.0
## Tirage des buissons (vegetation.gd) et des rochers (rochers.gd) dans ±BORD_DECOR.
const BORD_DECOR := DEMI - 8.0
## Grilles des rochers et des touffes du sol v2 (sol_v2.gd) : de -BORD_GROS_ROCHERS à +BORD_GROS_ROCHERS.
const BORD_GROS_ROCHERS := DEMI - 2.0
## Au-delà de ce rayon (m, depuis l'origine) commence la pente du pourtour : pas de rochers posés (sol_v2.gd).
const RAYON_POURTOUR := 100.0
## Collines du pourtour (monde._hauteur_brute) : smoothstep(CUVETTE.x, CUVETTE.y, rayon) × CUVETTE_HAUTEUR.
const CUVETTE := Vector2(70.0, DEMI - 2.0)
const CUVETTE_HAUTEUR := 24.0

# --- lieux (positions monde, m) -------------------------------------------------------------------------------------------
# Lieux.LIEUX (rpg/lieux.gd) recopie ces positions pour la carte ; outils/test_contrat_coordonnees.gd vérifie l'accord.

## Cercle de pierres runiques.
const CERCLE := Vector3(-38.0, 0.0, -34.0)
const CERCLE_XZ := Vector2(CERCLE.x, CERCLE.z)
## Skarnholt (village).
const VILLAGE := Vector3(44.0, 0.0, 40.0)
const VILLAGE_XZ := Vector2(VILLAGE.x, VILLAGE.z)
## Façade du tertre de Svanhild (au nord du cercle).
const TUMULUS := Vector3(-38.0, 0.0, -48.0)
const TUMULUS_XZ := Vector2(TUMULUS.x, TUMULUS.z)
## Centre du disque aplani derrière la façade du tertre (butte).
const TUMULUS_DISQUE := Vector2(-38.0, -54.5)

# --- fonctions pures (sans borne) ----------------------------------------------------------------------------------------

## Rectangle (x, z) du terrain généré aujourd'hui.
static func rect() -> Rect2:
	return Rect2(ORIGINE, ORIGINE, TAILLE, TAILLE)

## Vrai si (x, z) est sur le terrain généré aujourd'hui (bord compris). Ce n'est PAS une borne du jeu.
static func dans_terrain(x: float, z: float) -> bool:
	return absf(x) <= DEMI and absf(z) <= DEMI

## Clé du morceau qui contient (x, z), pour TOUTE coordonnée (grille alignée sur l'origine, pas de limite).
static func cle_morceau(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / COTE_MORCEAU), floori(z / COTE_MORCEAU))

## Coin (x, z minimum) du morceau `cle`.
static func coin_morceau(cle: Vector2i) -> Vector2:
	return Vector2(cle) * COTE_MORCEAU

## Position de (x, z) dans son morceau : [0, COTE_MORCEAU[ sur chaque axe.
static func local_morceau(x: float, z: float) -> Vector2:
	return Vector2(x, z) - coin_morceau(cle_morceau(x, z))

## Clés des morceaux qui couvrent le terrain généré aujourd'hui (rangée par rangée, z puis x).
static func morceaux_du_terrain() -> Array[Vector2i]:
	var r: Array[Vector2i] = []
	var a := cle_morceau(ORIGINE, ORIGINE)
	var b := cle_morceau(-ORIGINE - 0.001, -ORIGINE - 0.001)
	for j in range(a.y, b.y + 1):
		for i in range(a.x, b.x + 1):
			r.append(Vector2i(i, j))
	return r
