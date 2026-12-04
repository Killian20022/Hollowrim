class_name EnvNuee
extends Node3D
## Colonie de chauves-souris de la crypte (chantier env/maison_v2, 2026-12-01). Modèle Quaternius CC0 (third_party/env_effets/modeles).
## Accrochées la tête en bas à un plafond à 7-12 m devant le joueur ; elles S'ENVOLENT en nuée quand il approche (< 7 m) ou fait du
## bruit (un son non ambiant joué à moins de 18 m : combat, sort, cri), passent près de la caméra (jamais à moins de 2,5 m) puis se
## reposent à un autre plafond, 8 à 16 m plus loin. Sortes de trajectoires : spline de Catmull-Rom par chauve, segments testés contre
## les murs (un point qui traverse un mur est sauté). LOD : seules les chauves proches battent des ailes ; au repos, ailes repliées figées.
## Son : aucun son de chauve-souris n'existe dans le projet → aucun (règle du brief).

const SHADER_CHAUVE := preload("res://third_party/env_effets/shaders/chauve_reflet.gdshader")
const BAT := "res://third_party/env_effets/modeles/bat_quaternius_cc0.glb"
const ENVERGURE := 0.85          # m, ailes ouvertes (le modèle en faisait ~0,25 à l'échelle précédente)
const VITESSE := 6.5             # m/s en vol
const RAYON_ALERTE := 5.0
const AMPLEUR_BATTEMENT := 1.9   # amplification de l'angle des ailes (rotations de Shoulder/Wing de Bat_Flying)
const AILES_REPLIEES := Vector3(0.7, 1.0, 0.9)
static var _amplifie := false

var monde: Node
var n_chauves := 9
var chauves: Array[Dictionary] = []
var etat := "attente"      # attente (pas de plafond trouvé) | perchee | envol | repos
var centre := Vector3.INF
var _t_etat := 0.0
var _temps := 0.0
var _t_cherche := 0.0
var _dans_crypte_depuis := -1.0
var _bruit_t := -100.0
var _auto := -1.0
var _boucle := false
var _rng := RandomNumberGenerator.new()
var _ps: PackedScene
var _echelle := 0.3
var _cree := false
var lueur: OmniLight3D
var _lueur_k := 0.0

func _ready() -> void:
	_rng.seed = 4242
	_auto = float(EnvEssais.arg("env-nuee-declenche", "-1"))
	_boucle = EnvEssais.arg("env-nuee-boucle") != ""
	get_tree().node_added.connect(_sur_noeud)

func _creer() -> void:
	_cree = true
	_ps = load(BAT) as PackedScene
	_amplifier_battement()
	for i in n_chauves:
		var n := _chauve(i)
		add_child(n)
		n.visible = false
		var ap := n.find_children("*", "AnimationPlayer", true, false)
		chauves.append({"n": n, "ap": ap[0] if ap.size() > 0 else null, "i": i, "perch": Vector3.ZERO, "etat": "perchee", "t0": 0.0, "dur": 1.0,
			"pts": [], "cum": [], "lon": 1.0, "yaw": _rng.randf() * TAU, "roulis": _rng.randf_range(-0.25, 0.25), "ph": _rng.randf() * TAU,
			"q_vol": Quaternion.IDENTITY})
	# lueur froide qui suit la nuée en vol : les murs derrière elle s'éclaircissent et la silhouette sombre se détache
	lueur = OmniLight3D.new()
	lueur.light_color = Color(0.75, 0.85, 1.0)
	lueur.omni_range = 7.0
	lueur.light_energy = 0.0
	lueur.shadow_enabled = false
	lueur.visible = false
	add_child(lueur)
	# échelle : envergure visée (le modèle importé a sa propre échelle de nœud)
	var n0: Node3D = chauves[0]["n"]
	n0.visible = true
	var ab := AABB()
	var premier := true
	for mi: MeshInstance3D in n0.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		ab = b if premier else ab.merge(b)
		premier = false
	n0.visible = false
	var env := maxf(ab.size.x, ab.size.z)
	if env > 0.0001:
		_echelle = ENVERGURE / env * n0.scale.x
	print("ENVNUEE modèle: envergure mesurée %.3f (échelle de départ %.3f) → échelle %.3f" % [env, n0.scale.x, _echelle])

## Bat_Flying : l'angle des rotations des os d'aile est multiplié (battement plus ample), une seule fois (animation partagée).
func _amplifier_battement() -> void:
	if _amplifie:
		return
	_amplifie = true
	var inst := _ps.instantiate()
	for ap: AnimationPlayer in inst.find_children("*", "AnimationPlayer", true, false):
		for nom in ap.get_animation_list():
			if not String(nom).ends_with("Flying"):
				continue
			var a := ap.get_animation(nom)
			a.loop_mode = Animation.LOOP_LINEAR
			for t in a.get_track_count():
				if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
					continue
				var chemin := String(a.track_get_path(t))
				if not ("Wing" in chemin or "Shoulder" in chemin):
					continue
				var n := a.track_get_key_count(t)
				var moy := Vector4.ZERO
				var ref := a.track_get_key_value(t, 0) as Quaternion
				for k in n:
					var q := a.track_get_key_value(t, k) as Quaternion
					if q.dot(ref) < 0.0:
						q = -q
					moy += Vector4(q.x, q.y, q.z, q.w)
				var qm := Quaternion(moy.x, moy.y, moy.z, moy.w).normalized()
				for k in n:
					var q := a.track_get_key_value(t, k) as Quaternion
					a.track_set_key_value(t, k, qm * amplifier_rotation(qm.inverse() * q, AMPLEUR_BATTEMENT))
	inst.free()

## Rotation `d` (écart à la pose moyenne) dont l'angle est multiplié par `facteur`, même axe. L'axe est NORMALISÉ ici : get_axis() rend
## (x, y, z) brut quand |w| ~ 1 (petits angles) et un quaternion de clé pas tout à fait unitaire gonfle l'axe ; Quaternion(axe, angle)
## refuse alors l'axe (ERROR « must be normalized », lot E2) et la clé retombait sur la pose moyenne dans les versions de débogage.
static func amplifier_rotation(d: Quaternion, facteur: float) -> Quaternion:
	d = d.normalized()
	if d.w < 0.0:
		d = -d
	var ang := d.get_angle()
	var v := Vector3(d.x, d.y, d.z)
	var axe := v.normalized() if ang > 0.0001 and v.length_squared() > 1e-12 else Vector3.UP
	return Quaternion(axe, ang * facteur)

## Base « regarde vers `dir` » (haut = Vector3.UP), comme Basis.looking_at. Direction verticale (le haut est colinéaire) : même repli
## que le moteur (axe X = Vector3.UP.get_any_perpendicular() = (0, 0, -1), core/math/vector3.cpp ; non exposé à GDScript), mais sans
## l'avertissement « Target and up vectors are colinear » (lot E2 : 610 avertissements sur 8 h, chauves qui montent ou descendent à la
## verticale vers un plafond). Base identique à celle du moteur (outils/test_erreurs_moteur_e2.gd la compare à Basis.looking_at).
static func base_regard(dir: Vector3) -> Basis:
	var dn := dir.normalized()
	if Vector3.UP.cross(-dn).is_zero_approx():
		return Basis.looking_at(dn, (-dn).cross(Vector3.FORWARD))
	return Basis.looking_at(dn, Vector3.UP)

func _chauve(idx: int) -> Node3D:
	var n := _ps.instantiate() as Node3D
	n.scale = Vector3.ONE * _echelle
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			# silhouette presque noire, bord des ailes accroché par la lumière chaude des torches (chauve_reflet.gdshader)
			var mat := ShaderMaterial.new()
			mat.shader = SHADER_CHAUVE
			mi.set_surface_override_material(s, mat)
	var ap := n.find_children("*", "AnimationPlayer", true, false)
	if ap.size() > 0:
		var a := ap[0] as AnimationPlayer
		for nom in a.get_animation_list():
			if String(nom).ends_with("Flying"):
				a.play(nom)
				a.seek(float(idx) * 0.11, true)
				a.speed_scale = 0.0
	return n

# ------------------------------------------------------------------------------------------------ bruit

func _sur_noeud(n: Node) -> void:
	if etat == "attente" and not _cree:
		return
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
		_sur_son.call_deferred(n)

func _sur_son(n: Node) -> void:
	if not is_instance_valid(n) or not (monde._sous_terre_actif):
		return
	var flux: AudioStream = n.stream
	var nom := flux.resource_path.get_file().to_lower() if flux != null else ""
	for mot in ["footstep", "pas_", "cloth", "creak", "ambiance", "vent", "feu", "musique", "interface", "ui_"]:
		if mot in nom:
			return
	if float(n.volume_db) < -16.0:
		return
	var j: Node3D = monde.joueur
	var pos: Vector3 = n.global_position if n is AudioStreamPlayer3D else j.global_position
	if pos.distance_to(j.global_position) > 18.0:
		return
	_bruit_t = _temps

# ------------------------------------------------------------------------------------------------ plafonds

func _rayon(a: Vector3, b: Vector3, joueur: Node3D) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collide_with_areas = false
	q.exclude = [joueur.get_rid()] if joueur is CollisionObject3D else []
	return get_world_3d().direct_space_state.intersect_ray(q)

## Un point de plafond (Vector3.INF si aucun) à dmin..dmax du joueur, dans un cône `ang_max` autour de `axe`, visible de la caméra,
## 2,3 à 7 m au-dessus de ses pieds, et à plus de `loin` de `eviter`.
func _lumieres(p: Vector3) -> Array[Vector3]:
	var res: Array[Vector3] = []
	var racine: Node = monde.tertre.crypte if monde.get("tertre") != null and monde.tertre.get("crypte") != null else monde
	for l: Light3D in racine.find_children("*", "Light3D", true, false):
		if l == lueur or not l.is_visible_in_tree() or l.light_energy < 0.3 or l.light_cull_mask == 0:
			continue
		if l.global_position.distance_to(p) < 30.0:
			res.append(l.global_position)
	return res

## Un point de plafond (Vector3.INF si aucun) à dmin..dmax du joueur, dans un cône `ang_max` autour de `axe`, visible de la caméra,
## 2,3 à 7 m au-dessus de ses pieds, à plus de `loin` de `eviter` ; parmi les points valides, celui qui est le plus près d'une source de
## lumière (torche, lustre) à 1,5 m ou plus d'elle : la colonie se voit contre un mur éclairé.
func _chercher_plafond(p: Vector3, cam_pos: Vector3, axe: Vector3, dmin: float, dmax: float, ang_max: float, eviter := Vector3.INF, loin := 0.0, joueur: Node3D = null) -> Vector3:
	var lum := _lumieres(p)
	var meilleur := Vector3.INF
	var score := 1e9
	var valides := 0
	for essai in 60:
		var a := atan2(axe.x, axe.z) + _rng.randf_range(-ang_max, ang_max)
		var d := _rng.randf_range(dmin, dmax)
		var pt := Vector3(p.x + sin(a) * d, p.y + 1.3, p.z + cos(a) * d)
		if eviter != Vector3.INF and pt.distance_to(eviter) < loin:
			continue
		if not _rayon(Vector3(p.x, p.y + 1.3, p.z), pt, joueur).is_empty():
			continue    # un mur entre nous
		var h := _rayon(pt, pt + Vector3(0, 7.5, 0), joueur)
		if h.is_empty():
			continue
		var y: float = h["position"].y
		if y - p.y < 2.3 or y - p.y > 7.0 or (h["normal"] as Vector3).y > -0.6:
			continue
		var cible: Vector3 = h["position"] - Vector3(0, 0.25, 0)
		if not _rayon(cam_pos, cible, joueur).is_empty():
			continue
		var sc := 0.0
		if lum.size() > 0:
			var dm := 1e9
			for lp in lum:
				dm = minf(dm, lp.distance_to(h["position"]))
			sc = dm + (6.0 if dm < 1.5 else 0.0)
		if sc < score:
			score = sc
			meilleur = h["position"]
		valides += 1
		if valides >= 8:
			break
	return meilleur

## `n` points de plafond autour de `c` (rayon 0,7 m) : un rayon vers le haut par chauve.
func _perchoirs(c: Vector3, n: int, joueur: Node3D) -> Array[Vector3]:
	var res: Array[Vector3] = []
	for i in n:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * 0.8
		var dep := c + Vector3(cos(a) * r, -0.8, sin(a) * r)
		var h := _rayon(dep, dep + Vector3(0, 2.0, 0), joueur)
		res.append(h["position"] if not h.is_empty() else c + Vector3(cos(a) * r * 0.2, 0, sin(a) * r * 0.2))
	return res

# ------------------------------------------------------------------------------------------------ boucle

func _process(dt: float) -> void:
	var j: Node3D = monde.joueur if "joueur" in monde else null
	if j == null or not is_instance_valid(j):
		return
	var dedans: bool = monde._sous_terre_actif
	if not dedans:
		if _cree:
			for c in chauves:
				(c["n"] as Node3D).visible = false
			etat = "attente"
			centre = Vector3.INF
		_dans_crypte_depuis = -1.0
		return
	_temps += dt
	if _dans_crypte_depuis < 0.0:
		_dans_crypte_depuis = _temps
	if not _cree:
		_creer()
	var cam: Camera3D = j.camera if "camera" in j else null
	if cam == null:
		return
	var p := j.global_position
	var cp := cam.global_position
	var f := -cam.global_transform.basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	_t_etat += dt
	match etat:
		"attente":
			_t_cherche -= dt
			if _t_cherche <= 0.0 and _temps - _dans_crypte_depuis > 0.5:
				_t_cherche = 0.7
				var c := _chercher_plafond(p, cp, f, 6.5, 10.0, 0.5, Vector3.INF, 0.0, j)
				if c != Vector3.INF:
					_poser_colonie(c, j)
		"perchee":
			var continue_ := false
			var d := Vector2(p.x - centre.x, p.z - centre.z).length()
			var vers_c := Vector3(centre.x - cp.x, 0, centre.z - cp.z)
			var derriere := d > 5.0 and vers_c.normalized().dot(f) < 0.2    # téléportation, demi-tour : la colonie se place devant le regard
			if d > 22.0 or absf(p.y - centre.y) > 12.0 or derriere:
				# le joueur est parti ailleurs (téléportation, autre pièce) : la colonie se cherche un plafond près de lui
				etat = "attente"
				_t_cherche = 0.0
				for c in chauves:
					(c["n"] as Node3D).visible = false
				continue_ = true
			if continue_:
				return
			var bruit := _temps - _bruit_t < 0.4 and _temps - _dans_crypte_depuis > 1.5
			var auto := _auto >= 0.0 and _temps - _dans_crypte_depuis >= _auto
			if (d < RAYON_ALERTE and absf(p.y - centre.y) < 7.0 and _temps - _dans_crypte_depuis > 1.5) or bruit or auto:
				_auto = -1.0
				_decoller(p, cp, f, j)
		"envol":
			var fini := true
			for c in chauves:
				if c["etat"] != "perchee":
					fini = false
			if fini:
				etat = "repos"
				_t_etat = 0.0
		"repos":
			if _t_etat > 4.0:
				etat = "perchee"
				_t_etat = 0.0
				if _boucle:
					_auto = 0.0
					_dans_crypte_depuis = minf(_dans_crypte_depuis, _temps - 10.0)
	_animer(dt, p, cp)

func _poser_colonie(c: Vector3, j: Node3D) -> void:
	centre = c
	var perch := _perchoirs(c, chauves.size(), j)
	for i in chauves.size():
		var b: Dictionary = chauves[i]
		b["perch"] = perch[i] - Vector3(0, 0.12, 0)
		b["etat"] = "perchee"
		(b["n"] as Node3D).visible = true
	etat = "perchee"
	_t_etat = 0.0
	print("ENVNUEE colonie posée en ", c, " image=", Engine.get_frames_drawn())

func _decoller(p: Vector3, cp: Vector3, f: Vector3, j: Node3D) -> void:
	# nouveau plafond : 8 m au moins de l'ancien, devant ou sur le côté (la nuée passe près de la caméra puis se repose plus loin)
	var nouveau := _chercher_plafond(p, cp, f, 8.0, 16.0, 1.5, centre, 8.0, j)
	if nouveau == Vector3.INF:
		nouveau = _chercher_plafond(p, cp, -f, 8.0, 16.0, 1.5, centre, 8.0, j)
	var arrivees: Array[Vector3] = []
	if nouveau != Vector3.INF:
		arrivees = _perchoirs(nouveau, chauves.size(), j)
	var droite := f.cross(Vector3.UP).normalized()
	var cote := 1.0 if _rng.randf() < 0.5 else -1.0
	var vers := (cp - centre)
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.01 else f
	for i in chauves.size():
		var b: Dictionary = chauves[i]
		var a: Vector3 = b["perch"]
		var pts: Array[Vector3] = [a]
		var lat := cote * _rng.randf_range(2.6, 3.6) * (1.0 if _rng.randf() < 0.75 else -0.8)
		var pass_ := cp + droite * lat + Vector3(0, _rng.randf_range(-0.5, 0.8), 0) + f * _rng.randf_range(-0.6, 1.2)
		var candidats: Array[Vector3] = [
			a + Vector3(0, -1.0, 0) + vers * 1.5 + droite * _rng.randf_range(-1.0, 1.0),
			a.lerp(pass_, 0.5) + Vector3(0, _rng.randf_range(-0.2, 0.7), 0) + droite * _rng.randf_range(-0.8, 0.8),
			pass_,
			cp - f * _rng.randf_range(3.0, 4.5) + droite * lat * 1.6 + Vector3(0, _rng.randf_range(0.2, 1.4), 0),
		]
		if nouveau != Vector3.INF:
			var arr: Vector3 = arrivees[i]
			candidats.append(cp + f * _rng.randf_range(4.0, 6.0) - droite * lat * 1.3 + Vector3(0, _rng.randf_range(0.4, 1.4), 0))
			candidats.append(arr + Vector3(0, -1.6, 0))
			candidats.append(arr - Vector3(0, 0.12, 0))
		else:
			candidats.append(a + Vector3(0, -1.2, 0))
			candidats.append(a)
		for cd in candidats:
			var dernier := pts[pts.size() - 1]
			if cd == candidats[candidats.size() - 1]:
				pts.append(cd)    # l'arrivée est toujours gardée
			elif _rayon(dernier, cd, j).is_empty():
				pts.append(cd)
		var cum: Array[float] = [0.0]
		for k in range(1, pts.size()):
			cum.append(cum[k - 1] + pts[k].distance_to(pts[k - 1]))
		b["pts"] = pts
		b["cum"] = cum
		b["lon"] = maxf(cum[cum.size() - 1], 0.5)
		b["t0"] = _temps + _rng.randf_range(0.0, 0.8)
		b["dur"] = b["lon"] * 1.12 / (VITESSE * _rng.randf_range(0.85, 1.15))
		b["etat"] = "attend"
		if nouveau != Vector3.INF:
			b["perch_suivant"] = pts[pts.size() - 1]
		else:
			b["perch_suivant"] = a
	if nouveau != Vector3.INF:
		centre = nouveau
	etat = "envol"
	_t_etat = 0.0
	print("ENVNUEE envol vers ", centre, " image=", Engine.get_frames_drawn())

static func _spline(pts: Array, cum: Array, s: float) -> Vector3:
	var n := pts.size()
	if n < 2:
		return pts[0]
	var k := 0
	while k < n - 2 and cum[k + 1] < s:
		k += 1
	var seg: float = maxf(cum[k + 1] - cum[k], 0.0001)
	var u := clampf((s - cum[k]) / seg, 0.0, 1.0)
	var p0: Vector3 = pts[maxi(k - 1, 0)]
	var p1: Vector3 = pts[k]
	var p2: Vector3 = pts[k + 1]
	var p3: Vector3 = pts[mini(k + 2, n - 1)]
	return p1.cubic_interpolate(p2, p0, p3, u)

func _animer(dt: float, p: Vector3, cp: Vector3) -> void:
	var vol := 0
	var moy := Vector3.ZERO
	var colonie_posee := centre != Vector3.INF and etat != "attente"
	for b in chauves:
		if b["etat"] == "vol":
			vol += 1
			moy += (b["n"] as Node3D).global_position
	# lueur froide : faible sur la colonie au repos (plafond et murs voisins éclaircis), plus forte sur la nuée en vol
	var cible := 1.0 if vol > 0 else (0.5 if colonie_posee else 0.0)
	_lueur_k = lerpf(_lueur_k, cible, minf(dt * 4.0, 1.0))
	lueur.visible = _lueur_k > 0.02
	lueur.light_energy = 1.6 * _lueur_k
	if vol > 0:
		lueur.global_position = moy / vol
	elif colonie_posee:
		lueur.global_position = centre + (cp - centre).normalized() * 1.2 + Vector3(0, -1.0, 0)
	if EnvEssais.arg("env-nuee-debug") != "" and Engine.get_frames_drawn() % 30 == 0:
		var b0: Dictionary = chauves[0]
		var n0: Node3D = b0["n"]
		print("ENVNUEE dbg etat=%s b0=%s vis=%s pos=%s sc=%s cam=%s centre=%s" % [etat, b0["etat"], n0.visible, n0.global_position, n0.global_transform.basis.get_scale(), cp, centre])
	for b in chauves:
		var n: Node3D = b["n"]
		var ap: AnimationPlayer = b["ap"]
		var e: String = b["etat"]
		var dist := n.global_position.distance_to(cp)
		n.visible = dist < 60.0 and etat != "attente"
		if e == "perchee":
			var yaw: float = b["yaw"]
			var balance := sin(_temps * 0.7 + float(b["ph"])) * 0.05
			n.quaternion = Quaternion(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI + balance))
			n.scale = AILES_REPLIEES * _echelle
			n.global_position = b["perch"]
			if ap != null:
				ap.speed_scale = 0.0
			continue
		if e == "attend":
			if _temps >= float(b["t0"]):
				b["etat"] = "vol"
				e = "vol"
			else:
				if ap != null:
					ap.speed_scale = 2.4    # les ailes s'ouvrent avant le départ
				n.scale = n.scale.lerp(Vector3.ONE * _echelle, minf(dt * 8.0, 1.0))
				continue
		# en vol
		var t: float = _temps - float(b["t0"])
		var dur: float = b["dur"]
		var k := clampf(t / dur, 0.0, 1.0)
		var dep := smoothstep(0.0, 0.12, k)
		var s := lerpf(k, smoothstep(0.0, 1.0, k), 0.5) * float(b["lon"])
		var pos := _spline(b["pts"], b["cum"], s)
		var ahead := _spline(b["pts"], b["cum"], minf(s + 0.35, float(b["lon"])))
		var dir := ahead - pos
		# ondulation de vol (la nuée ne suit pas un rail)
		var ph: float = b["ph"]
		pos += Vector3(0, sin(_temps * 5.0 + ph) * 0.07, 0) * (1.0 - smoothstep(0.85, 1.0, k))
		var ecart := pos - cp
		if ecart.length() < 2.5:
			pos = cp + ecart.normalized() * 2.5    # jamais une masse collée à l'objectif
		n.global_position = pos
		var cible_acc := 1.0 - smoothstep(0.88, 1.0, k)
		if dir.length() > 0.001:
			var base := base_regard(dir) * Basis(Vector3.UP, PI) * Basis(Vector3(0, 0, 1), float(b["roulis"]) + sin(_temps * 2.0 + ph) * 0.35)
			var q_vol := Quaternion(base)
			var q_perch := Quaternion(Basis(Vector3.UP, float(b["yaw"])) * Basis(Vector3.RIGHT, PI))
			n.quaternion = q_perch.slerp(q_vol, minf(cible_acc, smoothstep(0.0, 0.1, k) * 1.0 + 0.0))
		n.scale = AILES_REPLIEES.lerp(Vector3.ONE, minf(cible_acc, smoothstep(0.0, 0.1, k))) * _echelle
		if ap != null:
			ap.speed_scale = (2.3 if dist < 35.0 else 0.0) * (0.7 + 0.3 * dep) * (1.0 - 0.8 * smoothstep(0.9, 1.0, k))
		if k >= 1.0:
			b["etat"] = "perchee"
			b["perch"] = b["perch_suivant"]
