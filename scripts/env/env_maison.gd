class_name EnvMaison
extends Node
## « Environnement plus vivant » v2 (chantier env/maison_v2, 2026-12-01). Deux options de ligne de commande (arguments utilisateur après `--`),
## RIEN d'actif par défaut : sans `--env-maison`, `installer` ne crée aucun nœud (coût nul).
##   --env-maison[=vent,chauves]   vent : le vent se VOIT (flocons inclinés et étirés, rideaux de poudrerie au ras du sol, neige soufflée
##                                 des branches des arbres proches) ; chauves : colonie de chauves-souris au plafond de la crypte qui
##                                 s'envole en nuée (env_nuee.gd). Sans valeur : les deux.
##   --env-qualite=bas|moyen|haut  densité des particules et nombre de chauves (moyen par défaut)
## Mesures / essais (communs avec env_essais.gd) : --env-vent=F|ramp (vent imposé), --env-fps ; propres à la nuée : --env-nuee-declenche=S
## (s'envole S secondes après l'entrée dans la crypte), --env-nuee-boucle (recommence en continu : mesure des FPS).
## Tout suit FeuFixe.vent (global shader `vent_monde`) : le même vent que le son et les flammes. Jamais d'effet sur l'eau.

const SHADER_PART := preload("res://third_party/env_effets/shaders/neige_maison_part.gdshader")
const SHADER_TRAIT := preload("res://third_party/env_effets/shaders/neige_maison_trait.gdshader")

## nb = particules par couche (flocons, rideaux, bouffées), arbres = arbres alimentant les bouffées, chauves = nuée
const QUALITES := {
	"bas": {"flocons": 2600, "rideaux": 400, "bouffees": 500, "arbres": 8, "chauves": 6},
	"moyen": {"flocons": 4200, "rideaux": 860, "bouffees": 1000, "arbres": 14, "chauves": 9},
	"haut": {"flocons": 5200, "rideaux": 1400, "bouffees": 1600, "arbres": 22, "chauves": 12},
}

var monde: Node
var qualite := {}
var flocons: GPUParticles3D
var rideaux: GPUParticles3D
var bouffees: GPUParticles3D
var _mats: Array[ShaderMaterial] = []     # matériaux de dessin (teintes jour / nuit)
var _mat_f: ShaderMaterial
var _mat_r: ShaderMaterial
var _mat_b: ShaderMaterial
var _img_arbres: Image
var _tex_arbres: ImageTexture
var _t_arbres := 0.0
var _force := 0.0
var _jour := 1.0
var nuee: EnvNuee
## Météo (scripts/meteo/meteo.gd) : 0 = aucune neige dans l'air (clair, pluie), 1 = pleine densité ; multiplie flocons, rideaux et bouffées.
var densite_meteo := 1.0

static func installer(monde_: Node) -> EnvMaison:
	if _choix() == "":
		return null
	var e := EnvMaison.new()
	e.name = "EnvMaison"
	e.monde = monde_
	monde_.add_child(e)
	return e

func _ready() -> void:
	qualite = QUALITES.get(EnvEssais.arg("env-qualite", "moyen"), QUALITES["moyen"])
	var v := _choix()
	var liste := PackedStringArray(["vent", "chauves"]) if v == "1" else v.split(",", false)
	print("ENVMAISON actif : ", ",".join(liste))   # preuve dans user://logs/godot.log
	if "vent" in liste:
		_creer_vent()
	if "chauves" in liste:
		nuee = EnvNuee.new()
		nuee.name = "NueeChauves"
		nuee.monde = monde
		nuee.n_chauves = int(qualite["chauves"])
		add_child(nuee)

## Actif PAR DÉFAUT (décision 2026-12-01) : option Affichage « Vent et faune » (Jeu.option affichage/env_vivant), coupé par
## --sans-env-maison et en mode outil (tests, captures) ; --env-maison[=vent,chauves] l'impose toujours.
static func _choix() -> String:
	var v := EnvEssais.arg("env-maison")
	if v != "":
		return v
	if "--sans-env-maison" in OS.get_cmdline_user_args() or Jeu.mode_outil():
		return ""
	return "1" if bool(Jeu.option("affichage", "env_vivant")) else ""

# ------------------------------------------------------------------------------------------------ vent visible

func _couche(nb: int, vie: float, params: Dictionary, taille: float, obturateur: float, long_max: float, box := Vector3.ZERO) -> Array:
	var p := GPUParticles3D.new()
	p.amount = nb
	p.lifetime = vie
	p.preprocess = vie
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-70, -40, -70), Vector3(140, 80, 140))
	var sm := ShaderMaterial.new()
	sm.shader = SHADER_PART
	sm.set_shader_parameter("vie", vie)
	for k: String in params:
		sm.set_shader_parameter(k, params[k])
	p.process_material = sm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var dm := ShaderMaterial.new()
	dm.shader = SHADER_TRAIT
	dm.set_shader_parameter("taille", taille)
	dm.set_shader_parameter("obturateur", obturateur)
	dm.set_shader_parameter("long_max", long_max)
	q.material = dm
	p.draw_pass_1 = q
	_mats.append(dm)
	add_child(p)
	return [p, dm, sm]

func _creer_vent() -> void:
	# flocons : l'inclinaison suit la force du vent (≈ 35° d'un petit vent, ≈ 70° d'une forte rafale) et chaque flocon s'étire en trait
	var r: Array = _couche(int(qualite["flocons"]), 9.0, {"mode": 0, "boite": Vector3(56, 2, 56), "chute": 1.5, "vent_gain": 4.5, "vent_puissance": 1.5},
		0.05, 0.06, 1.2)
	flocons = r[0]
	_mat_f = r[1]
	# rideaux de poudrerie : filets courts et fins au ras du sol, regroupés en rubans qui ondulent et avancent avec le vent
	r = _couche(int(qualite["rideaux"]), 1.8, {"mode": 1, "boite": Vector3(30, 0.8, 30), "chute": 0.0, "vent_gain": 9.0, "vent_puissance": 1.2,
		"flottement": 0.2, "soulevement": 0.6, "echelle_min": 0.8, "echelle_max": 1.5}, 0.04, 0.07, 1.4)
	(r[1] as ShaderMaterial).set_shader_parameter("larg_rel_min", 0.004)
	(r[1] as ShaderMaterial).set_shader_parameter("larg_rel_max", 0.008)
	(r[1] as ShaderMaterial).set_shader_parameter("lon_rel_max", 0.17)
	rideaux = r[0]
	_mat_r = r[1]
	rideaux.emitting = false
	# bouffées de neige glissées des branches des arbres proches : petits nuages qui tombent et se dispersent
	_img_arbres = Image.create(64, 1, false, Image.FORMAT_RGBAF)
	_tex_arbres = ImageTexture.create_from_image(_img_arbres)
	r = _couche(int(qualite["bouffees"]), 2.2, {"mode": 2, "arbres": _tex_arbres, "nb_arbres": 0, "gravite": 1.3, "vent_gain": 3.0, "vent_puissance": 1.2,
		"flottement": 0.25, "echelle_min": 0.6, "echelle_max": 1.5}, 0.12, 0.02, 0.3)
	(r[1] as ShaderMaterial).set_shader_parameter("larg_rel_max", 0.02)    # jamais plus de ~4 px à l'écran
	(r[1] as ShaderMaterial).set_shader_parameter("larg_rel_min", 0.006)
	(r[1] as ShaderMaterial).set_shader_parameter("lon_rel_max", 0.03)
	bouffees = r[0]
	_mat_b = r[1]
	bouffees.emitting = false

## Teintes selon l'heure : sur la neige blanche du jour, flocons et traînées dans une ombre bleutée ; la nuit, plus clairs que la neige sombre.
func _teintes(jour: float) -> void:
	var clair := Color(0.80, 0.90, 1.0).lerp(Color(0.97, 0.985, 1.0), jour)
	var ombre := Color(0.30, 0.40, 0.68).lerp(Color(0.38, 0.50, 0.80), jour)
	for m in _mats:
		m.set_shader_parameter("teinte_clair", clair)
		m.set_shader_parameter("teinte_ombre", ombre)
	if _mat_f != null:
		_mat_f.set_shader_parameter("part_ombre", lerpf(0.2, 0.85, jour))
		_mat_r.set_shader_parameter("part_ombre", lerpf(0.25, 1.0, jour))
		_mat_b.set_shader_parameter("part_ombre", lerpf(0.15, 0.2, jour))

## Film (--env-rafale-film) : une rafale qui monte, déterministe, comptée depuis la fin du chargement : 0,3 pendant 2 s, montée de 2 à 9 s
## jusqu'à 0,92 (la rafale la plus forte du jeu : 0,9), plateau, retombée à 0,45 à partir de 14 s. Écrit ENVFILM t0 = image de départ.
var _t_film := -1.0

func _vent_film(dt: float) -> void:
	if _t_film < 0.0:
		if monde.village == null or not monde.village.prets:
			return
		_t_film = 0.0
		print("ENVFILM t0 image=%d (%.2f s de film)" % [Engine.get_frames_drawn(), Engine.get_frames_drawn() / 30.0])
	_t_film += dt
	var f := 0.3 + 0.62 * smoothstep(2.0, 9.0, _t_film) - 0.47 * smoothstep(14.0, 16.0, _t_film)
	FeuFixe.regler_vent(Vector3(0.9, 0.0, 0.42).normalized() * f)

func _process(dt: float) -> void:
	var j: Node3D = monde.joueur if "joueur" in monde else null
	if j == null or not is_instance_valid(j) or flocons == null:
		return
	var dedans: bool = monde._sous_terre_actif
	if EnvEssais.arg("env-rafale-film") != "" and not dedans:
		_vent_film(dt)
	var p := j.global_position
	var vent := FeuFixe.vent
	var dir := Vector3(vent.x, 0, vent.z)
	var force := dir.length()
	_force = lerpf(_force, force, minf(dt * 3.0, 1.0))
	var heure: float = monde.cycle.heure if monde.cycle != null else 12.0
	_jour = smoothstep(7.5, 10.0, heure) * (1.0 - smoothstep(16.5, 18.5, heure))
	_teintes(_jour)
	# l'ancienne neige s'éteint (ses flocons finissent leur chute) ; monde.gd continue de piloter sa visibilité
	if monde.neige != null:
		monde.neige.emitting = false
	flocons.visible = not dedans and densite_meteo > 0.01
	rideaux.visible = not dedans
	bouffees.visible = not dedans
	if dedans:
		return
	var nd := dir.normalized() if force > 0.001 else Vector3.ZERO
	flocons.emitting = densite_meteo > 0.01
	flocons.global_position = p + Vector3(0, 10, 0) - nd * clampf(force * force * 20.0, 0.0, 16.0)
	# rideaux : seulement sur la neige, d'autant plus que la rafale est forte ; la boîte est poussée vers le regard et contre le vent
	var cam: Camera3D = j.camera if "camera" in j else null
	var avant := Vector3.ZERO
	if cam != null:
		avant = -cam.global_transform.basis.z
		avant.y = 0.0
		avant = avant.normalized() if avant.length() > 0.01 else Vector3.ZERO
	var sur_neige := Sol.est_neige(p.x, p.z)
	var ratio := (smoothstep(0.25, 0.8, _force) if sur_neige else 0.0) * lerpf(0.55, 1.0, _jour) * smoothstep(0.0, 0.6, densite_meteo)
	rideaux.emitting = ratio > 0.01
	rideaux.amount_ratio = maxf(ratio, 0.01)
	var cx := p.x + avant.x * 9.0
	var cz := p.z + avant.z * 9.0
	rideaux.global_position = Vector3(cx, float(monde.hauteur(cx, cz)) + 0.05, cz) - nd * minf(force * 8.0, 9.0)
	# bouffées des branches
	_t_arbres -= dt
	if _t_arbres <= 0.0:
		_t_arbres = 0.4
		_maj_arbres(p, avant)
	bouffees.global_position = p
	bouffees.emitting = _nb_arbres_actifs > 0 and _force > 0.45 and densite_meteo > 0.3
	bouffees.amount_ratio = lerpf(0.5, 1.0, _jour)
	flocons.amount_ratio = clampf(lerpf(0.65, 1.0, _jour) * densite_meteo, 0.02, 1.0)

var _nb_arbres_actifs := 0
var _dit := false

## Les arbres les plus proches (devant d'abord) deviennent les émetteurs des bouffées : centre de la couronne + rayon dans une texture.
func _maj_arbres(p: Vector3, avant: Vector3) -> void:
	var cand: Array = []
	var arbres: Array = monde.arbres if "arbres" in monde else []
	for t in arbres:
		var tr: Transform3D = t
		var dx := tr.origin.x - p.x
		var dz := tr.origin.z - p.z
		var d2 := dx * dx + dz * dz
		if d2 < 16.0 or d2 > 2500.0:
			continue
		var devant := (dx * avant.x + dz * avant.z) > 0.0 if avant != Vector3.ZERO else true
		cand.append([d2 * (1.0 if devant else 6.0), tr])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var n := mini(mini(cand.size(), int(qualite["arbres"])), 64)
	for i in n:
		var tr: Transform3D = cand[i][1]
		var s := tr.basis.get_scale()
		var h := 8.5 * s.y
		var rayon := 1.4 * maxf(s.x, s.z) + 0.5
		_img_arbres.set_pixel(i, 0, Color(tr.origin.x, tr.origin.y + h * 0.5, tr.origin.z, rayon))
	_tex_arbres.update(_img_arbres)
	_nb_arbres_actifs = n
	if not _dit:
		_dit = true
		print("ENVMAISON arbres émetteurs de bouffées: %d (sur %d arbres du monde)" % [n, arbres.size()])
	(bouffees.process_material as ShaderMaterial).set_shader_parameter("nb_arbres", n)
