class_name PixelFxPickups
## PixelFX « pick ups » (branche fx/pickups) : catégorie `pickups` du pack patch-gg/pixelfx, version SOBRE (nordique sombre, pas d'arcade :
## ni pièces qui jaillissent, ni pilier, ni gros éclat). Trois usages, tous des sprites en mode monde (champ `monde` du catalogue, shader
## pixel_fx_monde, plafond MAX_ACTIFS de PixelFx) :
##   1. coffre(point, rareté, royal)   : à l'ouverture, petit éclat + quelques étincelles qui montent ; plus marqué si le contenu est rare / coffre royal.
##                                       Appelé par CoffreCouvercle.ouvrir (donc chez TOUS les joueurs : l'ouverture est déjà répliquée) et, sans couvercle, par Butin.
##   2. lueur(noeud, rareté)           : lueur au sol qui suit un butin (corps d'ennemi, objet lâché) tant qu'il reste des objets à prendre ; teinte selon la
##                                       rareté ; Butin l'éteint quand le corps est vidé. Locale à chaque machine (le butin existe chez tous).
##   3. ramassage(res)                 : un orbe file vers le joueur quand il prend un objet (ButinTables.prendre) ; SEULEMENT chez celui qui ramasse.
## Raretés du jeu (ButinTables.RARETES) : commun = rien, peu_commun = vert doux très faible, rare = bleu, unique = or ; « epique » (violet) et
## « legendaire » (or) sont prévus si le jeu les ajoute. Teintes = les couleurs de ButinTables.COULEURS_RARETE (fenêtre de butin), un peu plus saturées pour rester lisibles sur la neige.
## Coupures : `--sans-pixelfx-pickups`, `--sans-pixelfx`, Options > Affichage > « Effets PixelFX : butin et coffres » (clé `pixelfx_pickups`, vraie si absente).

const TEINTES := {
	"commun": Color(0.92, 0.86, 0.74),
	"peu_commun": Color(0.30, 0.92, 0.28),
	"rare": Color(0.16, 0.48, 1.0),
	"epique": Color(0.64, 0.20, 1.0),
	"unique": Color(1.0, 0.60, 0.06),
	"legendaire": Color(1.0, 0.60, 0.06),
}
const RANG := {"commun": 0, "peu_commun": 1, "rare": 2, "epique": 3, "unique": 4, "legendaire": 4}
## Lueurs au sol vivantes en même temps (le reste attend la place) : 10 cadavres au plus, mais PixelFx plafonne à 32 effets pour tout le jeu.
const MAX_LUEURS := 6
## Durée du vol de l'orbe de ramassage (s).
const DUREE_ORBE := 0.35

static var _lueurs: Array[PixelFx] = []
static var _dernier_coffre := {"t": -10.0, "p": Vector3.INF}
static var _dernier_ramassage := -10.0

## Mesure A/B alternée (outils/film_pixelfx_pickups.gd --mesure) : faux = comme --sans-pixelfx-pickups.
static var pour_mesure := true

static func actif() -> bool:
	if not pour_mesure:
		return false
	if not PixelFx.actif or not PixelFxLoin.actif():
		return false
	if OS.get_cmdline_user_args().has("--sans-pixelfx-pickups"):
		return false
	Jeu.option("affichage", "pixelfx")   # (charge les options)
	return bool((Jeu.options["affichage"] as Dictionary).get("pixelfx_pickups", true))

static func regler(v: bool) -> void:
	Jeu.option("affichage", "pixelfx")
	Jeu.regler("affichage", "pixelfx_pickups", v)

static func rang(rarete: String) -> int:
	return int(RANG.get(rarete, 0))

## Rareté la plus haute d'un contenu {id: n} (les pièces ne comptent pas) ; « commun » si vide.
static func rarete_max(objets: Dictionary) -> String:
	var best := "commun"
	for id: Variant in objets:
		if String(id) == "pieces" or int(objets[id]) <= 0:
			continue
		var r := ButinTables.rarete_de(String(id))
		if rang(r) > rang(best):
			best = r
	return best

static func _teinte(rarete: String, alpha := 1.0) -> Color:
	var c: Color = TEINTES.get(rarete, TEINTES["commun"])
	c.a = alpha
	return c

# ------------------------------------------------------------------ 1. coffre

## Éclat d'ouverture au point de la fente (repère monde). Commun : un petit éclat chaud et 20 étincelles ; peu commun / rare : teinté, plus large ;
## unique : large, doré, deuxième volée d'étincelles ; coffre royal : plus large + deuxième volée, teinte du contenu. Un second appel au même endroit dans la seconde est ignoré
## (CoffreCouvercle ET Butin l'appellent : le premier, qui connaît la rareté, gagne).
## SOBRIÉTÉ (fx/sobriete_1202) : étincelles d'ouverture de coffre COUPÉES. Le couvercle s'ouvre, la fenêtre de butin s'affiche aussitôt
## (jeu en pause) et dit déjà la rareté de chaque objet : l'éclat, joué derrière la fenêtre, n'apprenait rien au joueur. Code gardé.
const COFFRE_ACTIF := false
## Lueur au sol d'un corps qui porte un objet peu commun ou mieux (commun : rien) : GARDÉE, elle dit « fouille-moi, il y a du bon ».
const LUEUR_ACTIF := true

static func coffre(point: Vector3, rarete := "commun", royal := false) -> void:
	if not COFFRE_ACTIF or not actif():
		return
	var t := Time.get_ticks_msec() / 1000.0
	if t - float(_dernier_coffre["t"]) < 1.0 and (_dernier_coffre["p"] as Vector3).distance_to(point) < 1.5:
		return
	_dernier_coffre = {"t": t, "p": point}
	var r := rang(rarete)            # rareté du contenu RÉEL, calculée à l'ouverture par l'appelant (CoffreCouvercle.rarete)
	var e := 1.0 + 0.2 * r + (0.25 if royal else 0.0)       # 1,0 (commun) … 1,8 (unique royal) : le coffre royal est plus large, mais sa teinte reste celle du contenu
	var col := _teinte("commun" if r == 0 else rarete)
	PixelFx.jouer("pk_eclat", point - Vector3(0, 0.38 * 0.55 * e, 0), {"echelle": 0.55 * e, "teinte": col, "fondu_oeil": true, "toujours": true})
	PixelFx.jouer("pk_coffre", point, {"echelle": e, "teinte": col, "fondu_oeil": true, "toujours": true})
	if r >= 2 or royal:
		PixelFx.jouer("pk_coffre", point + Vector3(0, 0.1, 0), {"echelle": e * 1.15, "teinte": col, "fondu_oeil": true, "retard": 0.25, "vitesse": 0.9, "toujours": true})

# ------------------------------------------------------------------ 2. butin au sol

## Lueur au sol qui suit `noeud` (pose à ses pieds). Renvoie le nœud PixelFx (à passer à eteindre) ; null si commun, coupé ou plafond atteint.
static func lueur(noeud: Node3D, rarete: String) -> PixelFx:
	var r := rang(rarete)
	if r <= 0 or not LUEUR_ACTIF or not actif() or noeud == null or not noeud.is_inside_tree():
		return null
	_lueurs = _lueurs.filter(func(f: PixelFx) -> bool: return is_instance_valid(f) and f.joue("pk_lueur", f._suit))
	if _lueurs.size() >= MAX_LUEURS:
		return null
	var e := 0.85 + 0.1 * r                                  # peu commun 0,95 … unique 1,25 (paillettes jusqu'à ~0,6-0,9 m)
	var f := PixelFx.jouer("pk_lueur", noeud.global_position, {"boucle": true, "suit": noeud, "decalage": Vector3(0, 0.04, 0), "echelle": e,
		"teinte": _teinte(rarete, 0.85 if r == 1 else 1.0), "fondu_oeil": true})
	if f != null:
		_lueurs.append(f)
	return f

static func eteindre(f: PixelFx, noeud: Node3D) -> void:
	if f != null and is_instance_valid(f) and f.joue("pk_lueur", noeud):
		f.arreter()
	_lueurs = _lueurs.filter(func(x: PixelFx) -> bool: return is_instance_valid(x) and x != f)

# ------------------------------------------------------------------ 3. ramassage

## Un objet vient d'entrer dans le sac (res : retour de ButinTables.prendre) : un orbe teinté de la rareté la plus haute file vers le joueur.
## Local : appelé par la machine qui ramasse. 1re personne : de devant-bas vers le bas de l'écran ; 3e personne : vers le torse.
## Orbe de ramassage RETIRÉ le 2026-12-02 (jugé « immonde » par l'utilisateur) : la fonction ne fait plus rien sauf si RAMASSAGE = true.
const RAMASSAGE := false

static func ramassage(res: Array) -> void:
	if not RAMASSAGE or res.is_empty() or not actif():
		return
	var arbre := Engine.get_main_loop() as SceneTree
	var t := Time.get_ticks_msec() / 1000.0
	if arbre == null or t - _dernier_ramassage < 0.25:   # « tout prendre » / don de test : un seul scintillement, pas une rafale
		return
	var cam := arbre.root.get_viewport().get_camera_3d()
	var j := arbre.get_first_node_in_group("joueur_local") as Node3D
	if cam == null or j == null:
		return
	_dernier_ramassage = t
	var best := "commun"
	var n_obj := 0
	for o: Dictionary in res:
		var rr := String(o.get("rarete", "commun"))
		if rang(rr) > rang(best):
			best = rr
		if String(o.get("id", "")) != "pieces":
			n_obj += 1
	var base := cam.global_transform.basis
	var avant := -base.z
	var a: Vector3
	var b: Vector3
	var premiere: bool = j.get("camera") != null and (j.get("camera") as Camera3D).current
	# le trajet reste dans le plan de l'écran (jamais droit vers l'œil : la queue de comète serait vue par le bout)
	if premiere:
		a = cam.global_position + avant * 1.45 + base.x * 0.30 + base.y * 0.05
		b = cam.global_position + avant * 1.05 + base.x * 0.02 - base.y * 1.05
	else:
		b = j.global_position + Vector3(0, 1.15, 0)
		a = b + base.x * 1.2 + base.y * 0.15
	var col := _teinte(best, 1.0)
	var k := mini(2, maxi(1, n_obj)) # 1 orbe, 2 si plusieurs objets
	for i in k:
		var d := DUREE_ORBE + 0.06 * i
		var fx := PixelFx.jouer("pk_orbe", a + base.y * 0.07 * i, {"boucle": true, "duree": d, "orienter_vitesse": true,
			"echelle": 1.0, "teinte": col, "fondu_oeil": false, "retard": 0.07 * i})
		if fx != null:
			var tw := fx.create_tween()
			tw.tween_interval(0.07 * i)
			tw.tween_property(fx, "global_position", b, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
