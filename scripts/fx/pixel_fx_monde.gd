class_name PixelFxMonde
## PixelFX MONDE (fx/pixelfx_monde) : bouffées de sprites pixel pour les effets d'ENVIRONNEMENT ponctuels, EN PLUS des gerbes de gros pixels du jeu
## (qui restent : étincelles, éclats, gouttes). Neige soulevée (course, saut, atterrissage), poussière de casse, gravats de mur fragile.
## Mêmes options que le reste de PixelFX : actif seulement avec --pixelfx / Options > « Effets lointains PixelFX » (PixelFxLoin.actif()),
## --sans-pixelfx coupe, --sans-pixelfx-monde coupe seulement ces bouffées. Aucun effet sur la surface de l'eau (voir PixelFxEau : gerbes seulement).
## Appels : PixelFxMonde.neige(point, force), .poussiere(point, taille), .pierre(point, taille).

static var _coupe := -1

## SOBRIÉTÉ (fx/sobriete_1202, retour de l'exe 10 : « trop d'effets gâchent le gameplay ») : interrupteurs par effet, code gardé.
## On ne garde que ce qui informe le joueur ou une ambiance discrète. Faux = l'appel ne pose plus rien (les gerbes de pixels du jeu restent).
const NEIGE_ACTIF := false        # bouffée de neige des pas de course / saut / réception (joueur et avatars distants) : bruit à chaque pas
const CASSE_ACTIF := false        # nuage de poussière d'un objet cassé : les éclats du jeu (GerbePixels) et les morceaux physiques suffisent
const GRAVATS_ACTIF := false      # nuage de gravats du mur fragile : gravats 3D + gerbe du jeu + secousse suffisent
const CRYPTE_ACTIF := false       # poussière des pas / réceptions sur la pierre sous terre et du levier : bruit à chaque pas
const TOMBE_ACTIF := true         # poussière qui tombe quand la herse se lève (une fois, signale le mécanisme) : GARDÉ
## Luminosité ambiante des sprites (1 plein jour, ~0,55 la nuit, 0,5 sous terre) : ils sont sans éclairage, sans cela ils brilleraient dans le noir. Posée par monde.gd.
static var lum := 1.0

static func regler_ambiance(heure: float, sous_terre: bool) -> void:
	var jour := smoothstep(6.5, 10.0, heure) * (1.0 - smoothstep(16.0, 19.0, heure))
	lum = 0.5 if sous_terre else lerpf(0.55, 1.0, jour)

static func actif() -> bool:
	if _coupe < 0:
		_coupe = 1 if OS.get_cmdline_user_args().has("--sans-pixelfx-monde") else 0
	return _coupe == 0 and PixelFxLoin.actif()

## Bouffée de neige poudreuse au sol (force 1 = pas de course ; ~1,6 = atterrissage).
static func neige(point: Vector3, force := 1.0) -> void:
	if not NEIGE_ACTIF:
		return
	_puff("puff_neige", point, 0.8 + 0.5 * force)

## Nuage de poussière (casse de bois, poterie, tissu). `taille` ~ 0,5 à 1,1.
static func poussiere(point: Vector3, taille := 0.8) -> void:
	if not CASSE_ACTIF:
		return
	_puff("casse_poussiere", point, 0.75 + 0.9 * taille)

## Nuage de gravats gris (mur fragile, pierre).
static func pierre(point: Vector3, taille := 1.0) -> void:
	if not GRAVATS_ACTIF:
		return
	_puff("casse_gravats", point, 0.8 + 0.9 * taille)

## EAU (passe 2) : gouttes d'un pas dans l'eau peu profonde (force 1 = marche, ~1,4 = course), plouf d'une chute, gouttes d'une sortie de l'eau.
## `point` = pied ; la surface réelle est cherchée par PixelFxEau. Jamais d'effet permanent sur l'eau : tout est ponctuel.
static func eau_pas(point: Vector3, force := 1.0) -> void:
	if not actif():
		return
	var p := PixelFxEau.sur_surface(point)
	if PixelFxLoin.eau_pixel():
		PixelFxEclaboussure.jouer("course" if force > 1.2 else "pas", p, force)
	else:
		_puff("eau_pas", p, 0.85 + 0.3 * force)

## Plouf : `force` ~0,6 (caillou) / ~0,8-1,2 (saut) / ~1,5-2,4 (chute du joueur, d'un corps, d'un objet lourd). Un second appel au même endroit
## dans les 0,7 s (réception du joueur ET détection de la chute) ne rejoue pas.
static func eau_plouf(point: Vector3, force := 1.0) -> void:
	if not actif():
		return
	var p := PixelFxEau.sur_surface(point)
	var t := Time.get_ticks_msec()
	if PixelFxEclaboussure.derniere.has("t") and t - int(PixelFxEclaboussure.derniere["t"]) < 700 \
			and Vector2(p.x, p.z).distance_to(Vector2(PixelFxEclaboussure.derniere["p"].x, PixelFxEclaboussure.derniere["p"].z)) < 2.2:
		return
	PixelFxEclaboussure.derniere = {"t": t, "p": p}
	if PixelFxLoin.eau_pixel():
		PixelFxEclaboussure.jouer("plouf", p, force)
	else:
		_puff("eau_plouf", p, clampf(0.55 + 0.6 * force, 0.6, 1.7))

static func eau_sortie(point: Vector3) -> void:
	if not actif():
		return
	var p := PixelFxEau.sur_surface(point)
	if PixelFxLoin.eau_pixel():
		PixelFxEclaboussure.jouer("sortie", p, 1.0)
	else:
		_puff("eau_sortie", p, 1.0)

## Poussière de pierre d'un pas en crypte (taille ~0,5 marche, ~1 course / réception) et poussière qui tombe (herse, plafond).
static func crypte(point: Vector3, taille := 0.6) -> void:
	if not CRYPTE_ACTIF:
		return
	_puff("poussiere_crypte", point + Vector3(0, 0.03, 0), 0.7 + 0.8 * taille)

static func tombe(point: Vector3, echelle := 1.0) -> void:
	if not TOMBE_ACTIF:
		return
	_puff("poussiere_tombe", point, echelle)

static func _puff(nom: String, point: Vector3, echelle: float) -> void:
	if not actif():
		return
	PixelFx.jouer(nom, point, {"echelle": echelle, "vitesse": randf_range(0.9, 1.1), "teinte": Color(lum, lum, lum * 1.04, 1.0)})
