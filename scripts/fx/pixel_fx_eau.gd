class_name PixelFxEau
extends Node3D
## Eau PixelFX (fx/pixelfx_v2) : clapotis visibles de loin sur l'eau LIBRE (lacs, rivières), et gerbe quand un objet ou un corps y tombe.
## - Clapotis : quelques sprites « water/ripples » POSÉS À PLAT sur la surface (PixelFxPlat : le sprite écrasé de PixelFX est remis à
##   l'échelle en profondeur), déplacés de temps en temps vers des points d'eau libre situés entre MIN_M et MAX_M de la caméra ; fondu de distance.
## - Gerbe : « water/splash » face caméra (couronne + gouttes) + onde à plat, quand un nœud des groupes surveillés passe sous la surface à
##   vitesse verticale suffisante. Surveillance : toutes les 0,1 s, sur les nœuds des groupes GROUPES seulement (aucun script par objet).
## L'eau gelée n'a ni clapotis ni gerbe (la fonction `surface(x, z)` renvoie NAN hors eau libre). Rien n'est posé sans --pixelfx.
## `PixelFxEau.installer(monde, eau_village)` est appelé par monde.gd après la création de l'eau du village.

const GROUPES := ["telekinesable", "cassables", "objets_vivants", "ennemis", "joueur_local", "corps_butin"]
const N_CLAPOTIS := 0   # monde : plus de ronds ambiants sur la surface (l'utilisateur ne veut AUCUN effet sur l'eau elle-même) ; restent les gerbes ponctuelles
const MIN_M := 7.0
const MAX_M := 55.0
const PORTEE_M := 90.0   # surveillance des plongeons / pas dans l'eau : nœuds à moins de 90 m de la caméra

var surface: Callable            # (x, z) -> hauteur de la surface d'eau LIBRE, NAN sinon
var candidats := PackedVector3Array()
var _clapotis: Array = []        # [PixelFxPlat]
var _t_ambiant := 0.0
var _t_scan := 0.0
var _dessus := {}                # id -> true : le nœud était au-dessus de l'eau au dernier relevé
var _prec := {}                  # id -> Vector3 : position au dernier relevé
var gerbes := 0                  # compteur (tests)
var sorties := 0                 # compteur (tests) : sorties de l'eau
var pas_eau := 0                 # compteur (tests) : pas d'un autre que le joueur local dans l'eau
var _en_eau := {}                # id -> temps passé dans l'eau (s) : sortie de l'eau (joueur, bêtes, ennemis)
var _pas_t := {}                 # id -> délai avant les prochaines gouttes de pas
var _pluie := 0.0                # météo (fx/meteo) : 0..1, anneaux de pluie épars sur la surface
var _pluie_reste := 0.0
var anneaux_pluie := 0           # compteur (tests)
static var instance: PixelFxEau

## Météo : pluie sur l'eau libre (0 = rien, 1 = averse). Micro-anneaux plats, ÉPARS (quelques-uns à la fois), autour de la caméra ; neige forte : 0,1-0,2 (rares).
static func pluie(intensite: float) -> void:
	if instance != null and is_instance_valid(instance):
		instance._pluie = clampf(intensite, 0.0, 1.0)

## Point `p` ramené sur la surface de l'eau libre (y de la surface) ; `p` tel quel hors eau libre.
static func sur_surface(p: Vector3) -> Vector3:
	if instance != null and is_instance_valid(instance) and instance.surface.is_valid():
		var y: float = instance.surface.call(p.x, p.z)
		if not is_nan(y):
			return Vector3(p.x, y + 0.02, p.z)
	return p

static func installer(monde: Node, eau: Node) -> PixelFxEau:
	if eau == null or not PixelFxLoin.actif() or OS.get_cmdline_user_args().has("--sans-pixelfx-eau"):   # (--sans-pixelfx-eau : banc A/B)
		return null
	var n := PixelFxEau.new()
	n.name = "PixelFxEau"
	n.surface = func(x: float, z: float) -> float:
		if eau.eau_libre(x, z):
			return eau.LAC_NIVEAU
		for e in [eau.riviere, eau.ruisseau]:
			if e != null and e.contient(x, z):
				return eau.niveau_riviere(x, z)
		return NAN
	# candidats : disque d'eau libre devant la cascade du moulin + axe de la rivière
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 90:
		var a: float = rng.randf() * TAU
		var r: float = sqrt(rng.randf()) * float(eau.LAC_LIBRE) * 0.9
		var p: Vector2 = Vector2(eau.LAC_ARRIVEE) + Vector2(cos(a), sin(a)) * r
		var y: float = n.surface.call(p.x, p.y)
		if not is_nan(y):
			n.candidats.append(Vector3(p.x, y, p.y))
	var x: float = float(eau.LEVRE_MOULIN.x) + 1.0
	while x < float(eau.X_GRILLE_E) - 1.0:
		var z: float = eau.z_axe(x) + rng.randf_range(-1.5, 1.5)
		var y2: float = n.surface.call(x, z)
		if not is_nan(y2):
			n.candidats.append(Vector3(x, y2, z))
		x += 1.2
	monde.add_child(n)
	instance = n
	return n

func _exit_tree() -> void:
	if instance == self:
		instance = null

## Version générique (démos, tests) : `surface` (x, z) -> hauteur d'eau libre ou NAN ; `candidats` : points de la surface où poser les clapotis.
static func creer(parent: Node, surface_: Callable, candidats_: PackedVector3Array) -> PixelFxEau:
	var n := PixelFxEau.new()
	n.name = "PixelFxEau"
	n.surface = surface_
	n.candidats = candidats_
	parent.add_child(n)
	instance = n
	return n

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not PixelFxLoin.actif():
		return
	_t_ambiant -= dt
	if _t_ambiant <= 0.0:
		_t_ambiant = 2.5
		_replacer(cam.global_position)
	_t_scan -= dt
	if _t_scan <= 0.0:
		_t_scan = 0.1
		_surveiller()
	if _pluie > 0.01:
		_pluie_reste += dt * 3.5 * _pluie   # (fx/meteo_v2 : les vrais impacts sont dans PixelFxRuisseau ; ici seulement quelques grandes ondes lentes) ~3,5 essais/s à l'averse (tous ne tombent pas sur l'eau libre) ; chacun dure ~0,9 s : jamais le plafond de PixelFxPlat (14)
		while _pluie_reste >= 1.0:
			_pluie_reste -= 1.0
			_anneau_pluie(cam)

func _replacer(c: Vector3) -> void:
	_clapotis = _clapotis.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	# ceux qui sont sortis de la bande de distance sont retirés ; on complète avec des points tirés au hasard dans la bande
	for n: PixelFxPlat in _clapotis.duplicate():
		var d := n.global_position.distance_to(c)
		if d < MIN_M or d > MAX_M:
			n.arreter()
			_clapotis.erase(n)
	var essais := 0
	while _clapotis.size() < N_CLAPOTIS and essais < 40 and not candidats.is_empty():
		essais += 1
		var p := candidats[randi() % candidats.size()]
		var d := p.distance_to(c)
		if d < MIN_M or d > MAX_M:
			continue
		var n := PixelFxPlat.jouer("eau_ondes", p + Vector3(0, 0.03, 0), {"parent": self, "boucle": true, "ecrasement": 0.26,
			"echelle": randf_range(0.8, 1.4), "retard": randf() * 2.0, "loin": Vector2(MIN_M - 1.0, MIN_M + 3.0)})
		if n != null:
			_clapotis.append(n)

## Un nœud qui passe de « au-dessus » à « sous » la surface en descendant : gerbe, à l'échelle de sa taille et de sa vitesse.
## Joueur local, bêtes et ennemis : gouttes de leurs pas dans l'eau (le pas du joueur local vient de MateriauSol) et gouttes de la sortie de l'eau.
func _surveiller() -> void:
	var vus := {}
	var cam := get_viewport().get_camera_3d()
	var c: Vector3 = cam.global_position if cam != null else Vector3.ZERO
	for g in GROUPES:
		for o in get_tree().get_nodes_in_group(g):
			if not (o is Node3D) or vus.has(o.get_instance_id()):
				continue
			# l'eau libre est petite : un nœud à plus de PORTEE_M de l'œil n'est pas surveillé (aucune gerbe visible, et pas un appel GDScript par nœud tous les 0,1 s)
			if cam != null and (o as Node3D).global_position.distance_squared_to(c) > PORTEE_M * PORTEE_M:
				continue
			var id: int = o.get_instance_id()
			vus[id] = true
			var p: Vector3 = (o as Node3D).global_position
			var y: float = surface.call(p.x, p.z)
			var vivant: bool = o.is_in_group("joueur_local") or o.is_in_group("ennemis")
			var dans: bool = (not is_nan(y)) and p.y < y + 0.1 and p.y > y - 1.6
			if vivant:
				if dans:
					_en_eau[id] = float(_en_eau.get(id, 0.0)) + 0.1
				elif _en_eau.has(id):
					if float(_en_eau[id]) > 0.6:
						sorties += 1
						PixelFxMonde.eau_sortie(_prec.get(id, p))
					_en_eau.erase(id)
			if is_nan(y):
				_dessus.erase(id)
				_prec[id] = p
				continue
			var avant: Vector3 = _prec.get(id, p)
			var etait_dessus: bool = _dessus.get(id, p.y > y)
			_dessus[id] = p.y > y
			_prec[id] = p
			var vit := (avant.y - p.y) / 0.1
			if etait_dessus and p.y <= y and vit > 1.2:
				# force : vitesse de chute + masse (un caillou < un tonneau < un corps ou un objet lourd)
				var lourd := 0.0
				if o is RigidBody3D:
					lourd = clampf(log((o as RigidBody3D).mass + 1.0) * 0.16, 0.0, 0.7)
				elif o is CharacterBody3D:
					lourd = 0.55
				gerber(Vector3(p.x, y, p.z), clampf(0.5 + vit * 0.08, 0.6, 1.5) + lourd)
			elif dans and vivant and not o.is_in_group("joueur_local"):
				var vh := Vector2(p.x - avant.x, p.z - avant.z).length() / 0.1
				_pas_t[id] = float(_pas_t.get(id, 0.0)) - 0.1
				if vh > 0.7 and float(_pas_t[id]) <= 0.0:
					_pas_t[id] = 0.45
					pas_eau += 1
					PixelFxMonde.eau_pas(Vector3(p.x, y, p.z), clampf(vh / 2.5, 0.8, 1.4))
	for id: int in _prec.keys():
		if not vus.has(id):
			_prec.erase(id)
			_dessus.erase(id)
			_en_eau.erase(id)
			_pas_t.erase(id)

## Plouf en `point` (surface). `force` ~1.
func gerber(point: Vector3, force: float) -> void:
	gerbes += 1
	# v3 : colonne d'eau « geyser » nettement plus grande (se lit à 5-10 m) + deux ondes à plat qui s'élargissent
	PixelFx.jouer("eau_geyser", point + Vector3(0, 0.02, 0), {"echelle": force * 1.1, "parent": self, "vitesse": 1.3})
	PixelFxPlat.jouer("eau_ondes", point + Vector3(0, 0.03, 0), {"parent": self, "boucle": false, "duree": 2.4, "ecrasement": 0.26, "echelle": 1.7 * force})
	PixelFxPlat.jouer("eau_ondes", point + Vector3(0, 0.03, 0), {"parent": self, "boucle": false, "duree": 2.0, "ecrasement": 0.26, "echelle": 1.0 * force, "retard": -0.12})
	PixelFxMonde.eau_plouf(point, force)

## Un micro-anneau de pluie : point tiré (2,5 à 26 m de la caméra, 70 % devant elle) ; rien si ce n'est pas de l'eau libre.
func _anneau_pluie(cam: Camera3D) -> void:
	var avant := -cam.global_transform.basis.z
	var a := atan2(avant.x, -avant.z) + (randf_range(-0.9, 0.9) if randf() < 0.7 else randf_range(-PI, PI))
	var r := lerpf(2.5, 26.0, randf())
	var p := cam.global_position + Vector3(sin(a) * r, 0.0, -cos(a) * r)
	var y: float = surface.call(p.x, p.z)
	if is_nan(y):
		return
	var n := PixelFxPlat.jouer("eau_ondes", Vector3(p.x, y + 0.03, p.z), {"parent": self, "boucle": false, "duree": 0.9, "ecrasement": 0.26,
		"echelle": randf_range(0.24, 0.42) * clampf(0.7 + r * 0.03, 0.7, 1.4), "retard": 0.0})
	if n != null:
		anneaux_pluie += 1
