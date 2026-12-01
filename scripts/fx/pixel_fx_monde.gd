class_name PixelFxMonde
## PixelFX MONDE (fx/pixelfx_monde) : bouffées de sprites pixel pour les effets d'ENVIRONNEMENT ponctuels, EN PLUS des gerbes de gros pixels du jeu
## (qui restent : étincelles, éclats, gouttes). Neige soulevée (course, saut, atterrissage), poussière de casse, gravats de mur fragile.
## Mêmes options que le reste de PixelFX : actif seulement avec --pixelfx / Options > « Effets lointains PixelFX » (PixelFxLoin.actif()),
## --sans-pixelfx coupe, --sans-pixelfx-monde coupe seulement ces bouffées. Aucun effet sur la surface de l'eau (voir PixelFxEau : gerbes seulement).
## Appels : PixelFxMonde.neige(point, force), .poussiere(point, taille), .pierre(point, taille).

static var _coupe := -1

static func actif() -> bool:
	if _coupe < 0:
		_coupe = 1 if OS.get_cmdline_user_args().has("--sans-pixelfx-monde") else 0
	return _coupe == 0 and PixelFxLoin.actif()

## Bouffée de neige poudreuse au sol (force 1 = pas de course ; ~1,6 = atterrissage).
static func neige(point: Vector3, force := 1.0) -> void:
	_puff("puff_neige", point, 0.8 + 0.5 * force)

## Nuage de poussière (casse de bois, poterie, tissu). `taille` ~ 0,5 à 1,1.
static func poussiere(point: Vector3, taille := 0.8) -> void:
	_puff("puff_poussiere", point, 0.7 + 1.1 * taille)

## Nuage de gravats gris (mur fragile, pierre).
static func pierre(point: Vector3, taille := 1.0) -> void:
	_puff("puff_pierre", point, 0.8 + 1.1 * taille)

static func _puff(nom: String, point: Vector3, echelle: float) -> void:
	if not actif():
		return
	PixelFx.jouer(nom, point, {"echelle": echelle, "vitesse": randf_range(0.9, 1.1)})
