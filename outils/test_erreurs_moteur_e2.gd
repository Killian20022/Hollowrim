extends SceneTree
## LOT E2 (audit 2026-12-04, technical_audit/lots/LOT_E2.md) : erreurs et avertissements MOTEUR relevés par la session de 8 h
## (audit_sessions/s8h_521dc198). Chaque cas reproduit la situation de la session et compte les messages du moteur DANS le processus
## (Logger, outils/lot_t_commun.gd) : sans les correctifs, le test échoue (ECHEC + « ERROR: » / « WARNING: » dans le journal) ;
## avec, il passe. Sans monde (scène minimale) : ~10 s.
##   1. EnvNuee._amplifier_battement : Quaternion(axe, angle) avec un axe non normalisé (11 ERROR à la 1re nuée).
##   2. EnvNuee.base_regard : direction de vol verticale -> « Target and up vectors are colinear » (610 WARNING) ; même base que le moteur.
##   3. ObjetVivant brisé PENDANT un rappel de physique : par son propre contact (chute, cas de la session : objet_vivant._contact) et
##      par le contact d'un AUTRE corps (objet lancé par la télékinésie) -> « Can't disable contact monitoring during in/out callback »
##      et « Disabling a CollisionObject node during a physics callback » (6 + 6 ERROR). Le moteur ne refuse que dans le rappel de
##      l'objet LUI-MÊME (vérifié : le cas b, rappel d'un autre corps, ne produit aucune ERROR même sans correctif) : le cas b vérifie
##      seulement que le différé y reste correct ; c) un réveil dans la même image qu'un endormissement garde les contacts surveillés.
##   godot --headless --path . --script res://outils/test_erreurs_moteur_e2.gd -- --nouvelle

const LT := preload("res://outils/lot_t_commun.gd")

var _ok := true
var err: LT.CompteurErreurs

func _init() -> void:
	err = LT.CompteurErreurs.new()
	OS.add_logger(err)
	_tester.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

## Messages du moteur reçus depuis `depuis` (index dans err.derniers n'est pas stable : on compare les compteurs).
func _compte() -> Array:
	err.verrou.lock()
	var c := [err.moteur_err, err.avert, err.script_err]
	err.verrou.unlock()
	return c

func _derniers(n: int) -> String:
	err.verrou.lock()
	var l: Array = err.derniers.slice(maxi(0, err.derniers.size() - n))
	err.verrou.unlock()
	return str(l.map(func(x: Array) -> String: return "%s %s" % [x[1], x[2]]))

func _images(n: int) -> void:
	for i in n:
		await physics_frame

func _tester() -> void:
	await process_frame
	_cas_battement()
	_cas_regard()
	await _cas_casse()
	var c := _compte()
	print("INFO   messages du moteur pendant le test : ", err.resume())
	_verif(c[2] == 0, "aucune erreur de script (GDScript)")
	print("TEST ERREURS MOTEUR E2 : " + ("OK" if _ok else "ECHEC"))
	OS.remove_logger(err)
	quit(0 if _ok else 1)

# --- 1. battement des chauves-souris
func _cas_battement() -> void:
	var ps := load(EnvNuee.BAT) as PackedScene
	_verif(ps != null, "modèle de chauve-souris chargé")
	if ps == null:
		return
	# clés d'origine (copie) des pistes de rotation des ailes, avant amplification
	var inst := ps.instantiate()
	var origine := {}
	for ap: AnimationPlayer in inst.find_children("*", "AnimationPlayer", true, false):
		for nom in ap.get_animation_list():
			if not String(nom).ends_with("Flying"):
				continue
			var a := ap.get_animation(nom)
			for t in a.get_track_count():
				var ch := String(a.track_get_path(t))
				if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and ("Wing" in ch or "Shoulder" in ch):
					var cles: Array[Quaternion] = []
					for k in a.track_get_key_count(t):
						cles.append(a.track_get_key_value(t, k) as Quaternion)
					origine[[a, t]] = cles
	inst.free()
	_verif(not origine.is_empty(), "pistes d'ailes trouvées (%d)" % origine.size())
	var avant := _compte()
	EnvNuee._amplifie = false
	var nuee := EnvNuee.new()
	nuee._ps = ps
	nuee._amplifier_battement()
	nuee.free()
	var apres := _compte()
	_verif(apres[0] == avant[0], "battement amplifié sans ERROR du moteur (%d ; %s)" % [apres[0] - avant[0], _derniers(3) if apres[0] > avant[0] else ""])
	# chaque clé : unitaire, même axe, angle × AMPLEUR_BATTEMENT autour de la pose moyenne (recalculée ici comme dans le jeu)
	var pires := [0.0, 0.0, 0.0]   # écart d'unité, écart d'angle (rad), 1 - cos de l'écart d'axe
	var n_cles := 0
	for cle: Array in origine:
		var a: Animation = cle[0]
		var t: int = cle[1]
		var cles: Array[Quaternion] = origine[cle]
		var moy := Vector4.ZERO
		for q0 in cles:
			var q := q0 if q0.dot(cles[0]) >= 0.0 else -q0
			moy += Vector4(q.x, q.y, q.z, q.w)
		var qm := Quaternion(moy.x, moy.y, moy.z, moy.w).normalized()
		for k in cles.size():
			var r := a.track_get_key_value(t, k) as Quaternion
			var d0 := (qm.inverse() * cles[k]).normalized()
			d0 = -d0 if d0.w < 0.0 else d0
			var d1 := (qm.inverse() * r).normalized()
			d1 = -d1 if d1.w < 0.0 else d1
			n_cles += 1
			pires[0] = maxf(pires[0], absf(r.length() - 1.0))
			var a0 := d0.get_angle()
			pires[1] = maxf(pires[1], absf(d1.get_angle() - a0 * EnvNuee.AMPLEUR_BATTEMENT))
			if a0 > 0.01:
				var v0 := Vector3(d0.x, d0.y, d0.z).normalized()
				var v1 := Vector3(d1.x, d1.y, d1.z).normalized()
				pires[2] = maxf(pires[2], 1.0 - v0.dot(v1))
	print("INFO   %d clés ; pires écarts : unité %.7f, angle %.7f rad, axe %.7f" % [n_cles, pires[0], pires[1], pires[2]])
	_verif(pires[0] < 1e-4, "clés amplifiées unitaires")
	_verif(pires[1] < 2e-3, "angle de chaque clé = angle d'origine × %.1f (même pose moyenne)" % EnvNuee.AMPLEUR_BATTEMENT)
	_verif(pires[2] < 1e-4, "axe de chaque clé inchangé")

# --- 2. orientation de vol
func _cas_regard() -> void:
	var dirs := [Vector3.UP * 0.4, Vector3.DOWN * 2.0, Vector3(0.0, -0.35, 0.0), Vector3(1e-7, 0.5, -1e-7),
		Vector3(0.3, -1.0, 0.2), Vector3(1, 0, 0), Vector3(-0.2, 0.1, 0.9)]
	var avant := _compte()
	var bases: Array[Basis] = []
	for d: Vector3 in dirs:
		bases.append(EnvNuee.base_regard(d))
	var apres := _compte()
	_verif(apres[1] == avant[1], "base de vol (verticale comprise) sans WARNING « colinear » (%d)" % (apres[1] - avant[1]))
	# référence : le VRAI Basis.looking_at du moteur (il avertit pour les 4 directions verticales : attendu, compté à part)
	var pire := 0.0
	for k in dirs.size():
		var ref := Basis.looking_at((dirs[k] as Vector3).normalized(), Vector3.UP)
		for i in 3:
			pire = maxf(pire, (bases[k][i] - ref[i]).length())
	var ref_avert: int = _compte()[1] - apres[1]
	print("INFO   avertissements « colinear » ATTENDUS de la référence moteur : %d (4 directions verticales)" % ref_avert)
	_verif(ref_avert == 4, "référence : le moteur avertit bien sur les 4 directions verticales")
	_verif(pire < 1e-5, "base de vol identique à Basis.looking_at du moteur, verticale comprise (écart %.7f)" % pire)

# --- 3. objet de décor brisé pendant un rappel de physique
func _objet(parent: Node3D, pos: Vector3) -> ObjetVivant:
	var o := ObjetVivant.new()
	o.matiere = "verre"
	o.seuil_casse = CasseObjets.seuil("verre")
	o.mass = 0.5
	o.monter_forme("boite", Vector3(0.25, 0.25, 0.25))
	parent.add_child(o)
	o.global_position = pos
	return o

func _cas_casse() -> void:
	_verif(CasseObjets.actif, "casse des objets active")
	var s := Node3D.new()
	root.add_child(s)
	var sol := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(30, 1, 30)
	cs.shape = bx
	sol.add_child(cs)
	s.add_child(sol)
	sol.position = Vector3(0, -0.5, 0)
	await _images(3)

	# a) chute : l'objet se brise dans SON rappel body_entered (objet_vivant._contact -> recevoir_choc -> casser -> endormir)
	var a := _objet(s, Vector3(0, 3.0, 0))
	_verif(a.reveiller(true), "objet réveillé (corps dynamique)")
	var avant := _compte()
	for i in 240:
		await physics_frame
		if a.casse:
			break
		a.veiller(1.0 / 60.0)      # ce que fait ObjetsVivants._physics_process pour un objet réveillé (vitesse d'avant le pas : _v_prec)
	await _images(3)
	var apres := _compte()
	_verif(a.casse, "objet tombé de 3 m : brisé au contact du sol")
	_verif(apres[0] == avant[0], "casse dans son propre rappel de contact sans ERROR du moteur (%d ; %s)" % [apres[0] - avant[0], _derniers(4) if apres[0] > avant[0] else ""])
	_verif(a.process_mode == Node.PROCESS_MODE_DISABLED, "objet brisé sorti de la simulation (process_mode DISABLED)")
	_verif(not a.contact_monitor, "surveillance des contacts coupée")
	_verif(a.collision_layer == 0 and a.collision_mask == 0 and not a.visible, "objet brisé : sans collision, caché")

	# b) non-régression : objet ENDORMI brisé dans le rappel d'un AUTRE corps (le moteur l'accepte ; le différé doit rester correct)
	var b := _objet(s, Vector3(3, 0.13, 0))
	var proj := RigidBody3D.new()
	var cp := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.1
	cp.shape = sp
	proj.add_child(cp)
	proj.mass = 2.0
	proj.collision_layer = 2
	proj.collision_mask = Cassable.CALQUE
	proj.gravity_scale = 0.0
	proj.contact_monitor = true
	proj.max_contacts_reported = 4
	proj.body_entered.connect(func(autre: Node) -> void:
		if autre is ObjetVivant:
			(autre as ObjetVivant).recevoir_choc(Vector3(12, 0, 0), 2.0, proj.global_position))
	s.add_child(proj)
	proj.global_position = Vector3(1.5, 0.13, 0)
	proj.linear_velocity = Vector3(12, 0, 0)
	avant = _compte()
	for i in 120:
		await physics_frame
		if b.casse:
			break
	await _images(3)
	apres = _compte()
	_verif(b.casse, "objet endormi percuté par un corps lancé : brisé")
	_verif(apres[0] == avant[0], "casse dans le rappel d'un AUTRE corps sans ERROR du moteur (%d ; %s)" % [apres[0] - avant[0], _derniers(4) if apres[0] > avant[0] else ""])
	_verif(b.process_mode == Node.PROCESS_MODE_DISABLED, "objet percuté sorti de la simulation")

	# c) réveil dans la même image qu'un endormissement : la surveillance des contacts reste allumée (garde du différé)
	var c := _objet(s, Vector3(-3, 0.13, 0))
	c.reveiller(true)
	await _images(2)
	c.endormir()
	c.reveiller(true)
	await _images(2)
	_verif(not c.freeze and c.contact_monitor, "endormi puis réveillé dans la même image : contacts toujours surveillés")
	c.endormir()
	await _images(2)
	_verif(c.freeze and not c.contact_monitor, "endormi : contacts plus surveillés")
	s.queue_free()
	await _images(2)
