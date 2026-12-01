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
## Options > Affichage > « Effets lointains PixelFX » (PixelFxLoin.actif), défaut coupé.

const DOSSIER := "res://assets/fx/pixelfx_combat/"

## mode « mix » (mélange alpha), mètres par pixel de sprite, éclat. Pivot, cadence et boucle viennent du JSON.
const CATALOGUE := {
	"combat_chair": {"mode": "mix", "m_px": 0.016, "eclat": 1.1},
	"combat_os": {"mode": "mix", "m_px": 0.016, "eclat": 1.1},
	"combat_draugr": {"mode": "mix", "m_px": 0.016, "eclat": 1.1},
	"combat_metal": {"mode": "mix", "m_px": 0.016, "eclat": 1.2},
	"combat_parade": {"mode": "mix", "m_px": 0.016, "eclat": 1.2},
	"combat_brise": {"mode": "mix", "m_px": 0.016, "eclat": 1.2},
	"combat_bois": {"mode": "mix", "m_px": 0.016, "eclat": 1.0},
	"combat_pierre": {"mode": "mix", "m_px": 0.016, "eclat": 1.0},
	"combat_sol": {"mode": "mix", "m_px": 0.012, "eclat": 1.0},
}

## matière de GerbePixels -> planche (les autres matières : magie, monde, créatures : aucun sprite ici).
const AUTO := {"sang": "combat_chair", "chair": "combat_chair", "draugr": "combat_draugr", "os": "combat_os", "etincelles": "combat_metal"}
## Planches d'un coup en éclat orienté (le long de la lame) ; les autres sont des bouffées centrées.
const ORIENTEES := ["combat_chair", "combat_os", "combat_draugr", "combat_metal"]
## Part de la gerbe de gros pixels conservée quand un sprite joue (le sprite donne le flash, la gerbe garde les éclats qui retombent).
const GERBE_ALLEGEE := 0.6

static var _flag := -1

static func actif() -> bool:
	if _flag < 0:
		var args := OS.get_cmdline_user_args()
		if args.has("--sans-pixelfx-combat") or args.has("--sans-pixelfx"):
			_flag = 0
		elif args.has("--pixelfx-combat") or args.has("--pixelfx"):
			_flag = 1
		else:
			_flag = 2   # suit l'option du menu
	if _flag == 0 or not PixelFx.actif:
		return false
	return _flag == 1 or PixelFxLoin.actif()

static func prechauffer() -> void:
	for n in CATALOGUE.keys():
		PixelFx.charger(String(n))

## Appelé par GerbePixels.emettre : joue le sprite de la matière et renvoie la part de gerbe à conserver (1 = aucun sprite).
static func gerbe(point: Vector3, direction: Vector3, matiere: String, force: float) -> float:
	var nom: String = AUTO.get(matiere, "")
	if nom == "" or not actif():
		return 1.0
	var o := {"echelle": clampf(0.35 + 0.18 * force, 0.4, 0.9), "vitesse": 0.6}   # pixel de sprite = 2 pixels du monde (comme les gros pixels de la gerbe), flash tenu 2x plus longtemps
	if nom in ORIENTEES and direction.length() > 0.01:
		o["axe"] = -direction.normalized()   # l'éclat file le long du coup, les étincelles repartent vers l'attaquant
	if PixelFx.jouer(nom, point, o) == null:
		return 1.0
	return GERBE_ALLEGEE

## Parade parfaite (brise = false) ou garde brisée (brise = true), à l'épée ou au bouclier.
static func parade(point: Vector3, brise: bool, force := 1.0) -> void:
	if actif():
		PixelFx.jouer("combat_brise" if brise else "combat_parade", point, {"echelle": clampf(0.8 * force, 0.6, 1.1), "vitesse": 0.7})

## La lame heurte le décor (RetourCoups.mur) : sol + arme lourde = coup de masse au sol, sinon bouffée de bois ou de pierre.
## Renvoie la part de gerbe à conserver.
static func mur(point: Vector3, normale: Vector3, materiau: String, lourd: bool) -> float:
	if not actif():
		return 1.0
	var sol := normale.y > 0.7
	var nom := "combat_sol" if (sol and lourd) else ("combat_bois" if materiau == "bois" else "combat_pierre")
	var e := 0.7 if nom == "combat_sol" else (0.6 if lourd else 0.45)
	if PixelFx.jouer(nom, point + normale * 0.05, {"echelle": e}) == null:
		return 1.0
	return GERBE_ALLEGEE

## Flèche qui se plante dans le décor : bouffée de bois ou de pierre au point d'impact.
static func fleche_mur(point: Vector3, normale: Vector3, collider: Object) -> void:
	if not actif():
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
	PixelFx.jouer("combat_bois" if bois else "combat_pierre", point + normale * 0.04, {"echelle": 0.45})
