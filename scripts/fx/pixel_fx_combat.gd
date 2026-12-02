class_name PixelFxCombat
## PixelFX pour le COMBAT (branche fx/pixelfx_combat) : impacts d'armes sur chair, os, draugr, métal, bois, pierre, parade et garde
## brisée, coups de masse au sol, flèches contre un mur. Le lecteur est PixelFx (scripts/fx/pixel_fx.gd) ; ce fichier ne tient que le
## CATALOGUE des planches du combat (assets/fx/pixelfx_combat/, exportées par outils/pixelfx/config_combat.json) et le choix de
## l'effet. Les sprites s'ajoutent à la gerbe de gros pixels du jeu (GerbePixels, qui garde les éclats qui retombent mais en
## donne une part plus petite : GERBE_ALLEGEE) ; rien n'est supprimé.
##
## Branchement : GerbePixels.emettre() appelle gerbe() (toutes les gerbes sang / chair / draugr / os / étincelles du combat, sans
## toucher aux ~90 sites d'appel), mains.gd appelle parade() pour la parade et la garde brisée, RetourCoups.mur() appelle mur(),
## projectile.gd appelle fleche_mur().
## Coupure : --sans-pixelfx-combat (ou --sans-pixelfx) ; --pixelfx-combat (ou --pixelfx) force l'activation ; sinon l'option
## Options > Affichage > « Effets de combat PixelFX » (Jeu.option affichage/pixelfx_combat), ACTIVÉE par défaut.

const DOSSIER := "res://assets/fx/pixelfx_combat/"

## mode « mix » (mélange alpha), mètres par pixel de sprite, éclat. Pivot, cadence et boucle viennent du JSON.
const CATALOGUE := {
	"combat_chair": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.1},
	"combat_os": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.1},
	"combat_draugr": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.1},
	"combat_metal": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.2},
	"combat_parade": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.2},
	"combat_brise": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.2},
	"combat_bois": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.0},
	"combat_pierre": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.0},
	"combat_sol": {"mode": "mix", "monde": true, "m_px": 0.015, "eclat": 1.0},
}

## matière de GerbePixels -> planche (les autres matières : magie, monde, créatures : aucun sprite ici).
const AUTO := {"sang": "combat_chair", "chair": "combat_chair", "draugr": "combat_draugr", "os": "combat_os", "etincelles": "combat_metal"}
## Planches d'un coup en éclat orienté (le long de la lame) ; les autres sont des bouffées centrées.
const ORIENTEES := ["combat_chair", "combat_metal"]
## Part de la gerbe de gros pixels conservée quand un sprite joue (le sprite donne le flash, la gerbe garde les éclats qui retombent).
const GERBE_ALLEGEE := 0.6

## MODE MINIMAL (retour utilisateur exe 10 / 2026-12-02 : « trop d'effets, ça gâche le combat ») : AUCUN sprite PixelFX d'impact de
## corps à corps (ronds, anneaux, flashs, bouffées, éclats d'os / de draugr, poussières, coup de masse au sol, parade) ; il ne
## reste que quelques étincelles courtes sur métal et un petit jet de sang sur chair (voir GerbePixels.MINIMAL_*). Le code des
## sprites est gardé : `--impact-complet` (ou MINIMAL = false) rend l'ancien impact (comparaisons avant / après).
static var MINIMAL := not OS.get_cmdline_user_args().has("--impact-complet")

static var _flag := -1

static func actif() -> bool:
	if _flag < 0:
		var args := OS.get_cmdline_user_args()
		if args.has("--sans-pixelfx-combat") or args.has("--sans-pixelfx"):
			_flag = 0
		elif args.has("--pixelfx-combat") or args.has("--pixelfx"):
			_flag = 1
		else:
			_flag = 2   # suit l'option du menu (Affichage > PixelFX du combat, ACTIVÉE par défaut)
	if _flag == 0 or not PixelFx.actif:
		return false
	if _flag == 1:
		return true
	# option principale « Effets PixelFX » : coupe aussi le combat ; sous-option « combat » active par défaut
	return PixelFxLoin.actif() and bool(Jeu.option("affichage", "pixelfx_combat"))

## Réglage du menu (Options) : les effets de combat PixelFX, activés par défaut.
static func regler(v: bool) -> void:
	_flag = 2
	Jeu.regler("affichage", "pixelfx_combat", v)

## Lisibilité à distance : la taille d'un sprite est en mètres, donc un impact à 8 m ne ferait que quelques pixels ; il grandit avec la distance (x1 jusqu'à 3,5 m, x2,2 à 8 m et au-delà).
static func _dk(p: Vector3) -> float:
	var arbre := Engine.get_main_loop() as SceneTree
	var cam: Camera3D = arbre.root.get_viewport().get_camera_3d() if arbre != null else null
	return clampf(p.distance_to(cam.global_position) / 3.5, 1.0, 2.2) if cam != null else 1.0

static func prechauffer() -> void:
	for n in CATALOGUE.keys():
		PixelFx.charger(String(n))

## Appelé par GerbePixels.emettre : joue le sprite de la matière et renvoie la part de gerbe à conserver (1 = aucun sprite).
static func gerbe(point: Vector3, direction: Vector3, matiere: String, force: float) -> float:
	var nom: String = AUTO.get(matiere, "")
	if MINIMAL or nom == "" or not actif():
		return 1.0
	var o := {"echelle": clampf(0.9 + 0.35 * force, 1.1, 1.9) * _dk(point), "vitesse": 0.5}   # pixel de sprite = 2 pixels du monde (comme les gros pixels de la gerbe), flash tenu 2x plus longtemps
	if nom in ORIENTEES:
		# l'éclat file en travers de l'écran (le coup arrive vers la caméra : son axe réel se projette en un point, le sprite
		# partirait vers le sol) ; côté et inclinaison tirés par le coup, les étincelles repartent à l'opposé
		var arbre := Engine.get_main_loop() as SceneTree
		var cam: Camera3D = arbre.root.get_viewport().get_camera_3d() if arbre != null else null
		if cam != null:
			o["axe"] = cam.global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0) + cam.global_transform.basis.y * randf_range(-0.2, 0.45)
	if nom == "combat_os" or nom == "combat_draugr":   # éclat dessiné à la main (outils/pixelfx/gen_combat_pixel.mjs), non orienté, tenu ~0,25 s
		o.erase("axe")
		o["echelle"] = (clampf(0.4 + 0.12 * force, 0.5, 0.7) if nom == "combat_os" else clampf(0.65 + 0.12 * force, 0.7, 0.9)) * _dk(point)   # draugr : tache plus petite et nuancée
		o["vitesse"] = 0.75   # étoile tenue ~6 images / 24 / 0,75 = 0,33 s (os : 0,25-0,3 s lisibles)
		var arbre2 := Engine.get_main_loop() as SceneTree
		var cam2: Camera3D = arbre2.root.get_viewport().get_camera_3d() if arbre2 != null else null
		if cam2 != null:   # un peu vers l'œil : le corps de la cible ne mange pas l'éclat
			point += (cam2.global_position - point).normalized() * 0.12
	if PixelFx.jouer(nom, point, o) == null:
		return 1.0
	return GERBE_ALLEGEE

## Parade parfaite (brise = false) ou garde brisée (brise = true), à l'épée ou au bouclier.
static func parade(point: Vector3, brise: bool, force := 1.0) -> void:
	if actif() and not MINIMAL:
		PixelFx.jouer("combat_brise" if brise else "combat_parade", point, {"echelle": clampf(1.3 * force, 1.1, 1.7) * _dk(point), "vitesse": 0.6})

## La lame heurte le décor (RetourCoups.mur) : sol + arme lourde = coup de masse au sol, sinon bouffée de bois ou de pierre.
## Renvoie la part de gerbe à conserver.
static func mur(point: Vector3, normale: Vector3, materiau: String, lourd: bool) -> float:
	if MINIMAL or not actif():
		return 1.0
	var sol := normale.y > 0.7
	var nom := "combat_sol" if (sol and lourd) else ("combat_bois" if materiau == "bois" else "combat_pierre")
	var e := 1.9 if nom == "combat_sol" else (1.0 if lourd else 0.8)
	if PixelFx.jouer(nom, point + normale * 0.05, {"echelle": e * _dk(point), "vitesse": 0.7}) == null:
		return 1.0
	return GERBE_ALLEGEE

## Flèche qui se plante dans le décor : bouffée de bois ou de pierre au point d'impact.
static func fleche_mur(point: Vector3, normale: Vector3, collider: Object) -> void:
	if MINIMAL or not actif():
		return
	var bois := false
	var n := collider as Node
	for k in 3:
		if n == null:
			break
		var nm := String(n.name).to_lower()
		if nm.contains("bois") or nm.contains("planche") or nm.contains("porte") or nm.contains("tonneau") or nm.contains("caisse") or nm.contains("poutre") or nm.contains("arbre") or nm.contains("tronc"):
			bois = true
			break
		n = n.get_parent()
	PixelFx.jouer("combat_bois" if bois else "combat_pierre", point + normale * 0.04, {"echelle": 0.8, "vitesse": 0.7})
