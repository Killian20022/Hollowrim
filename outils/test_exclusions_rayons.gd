extends SceneTree
## Lot R (HR-031, audit 2026-12-03) : les rayons qui excluent « tous les ennemis » touchent EXACTEMENT les mêmes choses avant et
## après la mise en cache des listes d'exclusion (scripts/combat/exclusions_groupes.gd).
##   godot --headless --path . --fixed-fps 60 --script res://outils/test_exclusions_rayons.gd -- --nouvelle
## Scène fixe : sol, murs, piliers, un « joueur », 14 ennemis (calque 1, groupe « ennemis »), 3 cibles (« cibles_combat »),
## un ennemi mort (collision_layer = 0, toujours dans le groupe), un membre non physique.
## A. (si le cache existe) liste du cache == ancienne boucle (ensembles de RID) pour « ennemis » et « ennemis|cibles_combat »,
##    et 400 rayons tirés avec l'une puis l'autre donnent les mêmes collisions, après CHAQUE mutation : ennemi qui entre dans le
##    groupe dans son _ready, un libéré + un ajouté dans la même image, bascule de groupe façon pnj_combat, sous-arbre contenant un
##    ennemi, retrait/remise dans l'arbre, membre non physique échangé contre un corps (nombre inchangé), reparentage,
##    add_to_group sur un nœud déjà dans l'arbre.
## B. Vraies fonctions du jeu comparées à l'ancienne boucle refaite ici (et signatures « SIG » à comparer entre deux commits) :
##    draugr._ligne_de_vue, EnnemiBase._ligne_de_vue_vers / _libre(de), BeteQuat._sol_normale, Rivalites._en_vue, Sang.sol_sous,
##    Sang._exclus, PixelCritters._exclusions, ProjectileSort._mur_entre, LanceurSorts._exclus_rids, et des flèches ennemies
##    réelles (Projectile.tirer) qui traversent les ennemis jusqu'au mur.

const EG_CHEMIN := "res://scripts/combat/exclusions_groupes.gd"
const DRAUGR := "res://scripts/draugr.gd"

var _ok := true
var _eg: Script
var scene: Node3D
var joueur: CharacterBody3D
var ennemis: Array[CharacterBody3D] = []
var cibles: Array[CharacterBody3D] = []
var _n := 0

func _init() -> void:
	_go.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

func _boite(pos: Vector3, taille: Vector3, nom: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = nom
	var s := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = taille
	s.shape = f
	b.add_child(s)
	b.position = pos
	scene.add_child(b)
	return b

func _corps(pos: Vector3, groupe := "", nom := "") -> CharacterBody3D:
	_n += 1
	var c := CharacterBody3D.new()
	c.name = nom if nom != "" else "corps_%d" % _n
	var s := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	s.shape = cap
	s.position.y = 0.9
	c.add_child(s)
	c.position = pos
	if groupe != "":
		c.add_to_group(groupe)
	return c

## Ancienne boucle, telle qu'écrite dans les scripts avant le lot R.
func _ref(cle: String) -> Array[RID]:
	var ex: Array[RID] = []
	for g in cle.split("|"):
		for e in get_nodes_in_group(g):
			if e is CollisionObject3D:
				ex.append((e as CollisionObject3D).get_rid())
	return ex

static func _ids(a: Array) -> Array:
	var r := []
	for x: RID in a:
		if not r.has(x.get_id()):
			r.append(x.get_id())
	r.sort()
	return r

func _rayons(ex: Array[RID]) -> PackedStringArray:
	var esp := scene.get_world_3d().direct_space_state
	var res := PackedStringArray()
	for i in 20:
		for k in 10:
			var de := Vector3(-9.5 + i, 0.3 + k * 0.2, 9.0)
			var vers := Vector3(-9.5 + i * 0.8 + k * 0.3, 1.0, -10.0)
			var q := PhysicsRayQueryParameters3D.create(de, vers)
			q.exclude = ex
			res.append(_txt(esp.intersect_ray(q)))
	for i in 20:
		for k in 10:
			var p := Vector3(-9.5 + i, 0.0, -8.0 + k * 1.7)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5.0, p + Vector3.DOWN * 3.0, 1, ex)
			res.append(_txt(esp.intersect_ray(q)))
	return res

static func _txt(r: Dictionary) -> String:
	if r.is_empty():
		return "-"
	var p: Vector3 = r["position"]
	return "%s@%.3f,%.3f,%.3f" % [String((r["collider"] as Node).name), p.x, p.y, p.z]

func _phys(n := 2) -> void:
	for i in n:
		await physics_frame

## A : cache == ancienne boucle (immédiatement après la mutation, puis rayons après synchronisation physique).
func _comparer(etape: String) -> void:
	if _eg == null:
		return
	for cle in ["ennemis", "ennemis|cibles_combat"]:
		var c: Array = _eg.call("rids", self, cle)
		_verif(_ids(c) == _ids(_ref(cle)), "A %s : liste « %s » du cache = ancienne boucle (%d RID)" % [etape, cle, _ids(c).size()])
	await _phys()
	for cle in ["ennemis", "ennemis|cibles_combat"]:
		var c: Array[RID] = _eg.call("rids", self, cle)
		_verif(_ids(c) == _ids(_ref(cle)), "A %s : liste « %s » après 2 pas" % [etape, cle])
		_verif(_rayons(c) == _rayons(_ref(cle)), "A %s : 400 rayons identiques (« %s »)" % [etape, cle])

func _go() -> void:
	if ResourceLoader.exists(EG_CHEMIN):
		_eg = load(EG_CHEMIN)
	print("cache ExclusionsGroupes : %s" % ("présent" if _eg != null else "ABSENT (commit d'avant le lot R : seules les signatures B comptent)"))
	scene = Node3D.new()
	root.add_child(scene)
	_boite(Vector3(0, -0.5, 0), Vector3(80, 1, 80), "sol")
	_boite(Vector3(0, 1.5, -10.5), Vector3(30, 3, 0.4), "mur_fond")
	_boite(Vector3(-3, 1.0, -2), Vector3(0.6, 2, 0.6), "pilier_g")
	_boite(Vector3(4, 1.0, 1), Vector3(0.6, 2, 0.6), "pilier_d")
	_boite(Vector3(1, 0.4, 4), Vector3(3, 0.8, 0.4), "muret")
	joueur = _corps(Vector3(0, 0, 8), "", "joueur")
	scene.add_child(joueur)
	for i in 14:
		var e := _corps(Vector3(-7.5 + (i % 7) * 2.3, 0, -6.0 + int(i / 7) * 5.5), "ennemis", "ennemi_%d" % i)
		scene.add_child(e)
		ennemis.append(e)
	for i in 3:
		var c := _corps(Vector3(-5 + i * 5, 0, 2.5), "cibles_combat", "cible_%d" % i)
		scene.add_child(c)
		cibles.append(c)
	var mort := _corps(Vector3(6.5, 0, -3.0), "ennemis", "ennemi_mort")
	mort.collision_layer = 0
	mort.collision_mask = 0
	scene.add_child(mort)
	var fantome := Node3D.new()
	fantome.name = "membre_non_physique"
	fantome.add_to_group("ennemis")
	scene.add_child(fantome)
	await _phys(3)

	# ---------------------------------------------------------------- A : mutations
	await _comparer("départ")
	var sc := GDScript.new()
	sc.source_code = "extends CharacterBody3D\nfunc _ready() -> void:\n\tadd_to_group(\"ennemis\")\n"
	sc.reload()
	if _eg != null:
		_eg.call("rids", self, "ennemis")   # cache chaud AVANT la mutation
	var tardif := _corps(Vector3(-1, 0, -3.5), "", "ennemi_ready")
	tardif.set_script(sc)
	scene.add_child(tardif)
	await _comparer("groupe ajouté dans _ready")
	if _eg != null:
		_eg.call("rids", self, "ennemis")
	var vieux := ennemis[3]
	ennemis.remove_at(3)
	scene.remove_child(vieux)
	vieux.free()
	var neuf := _corps(Vector3(-0.6, 0, -6.0), "ennemis", "ennemi_neuf")   # même nombre de membres : seul node_removed le voit
	scene.add_child(neuf)
	ennemis.append(neuf)
	await _comparer("un libéré + un ajouté dans la même image")
	if _eg != null:
		_eg.call("rids", self, "ennemis|cibles_combat")
		_eg.call("rids", self, "ennemis")
	# bascule façon pnj_combat._regler_groupes (qui appelle ExclusionsGroupes.invalider())
	var a := ennemis[0]
	var b := cibles[0]
	a.remove_from_group("ennemis")
	a.add_to_group("cibles_combat")
	b.remove_from_group("cibles_combat")
	b.add_to_group("ennemis")
	if _eg != null:
		_eg.call("invalider")
	await _comparer("bascule de groupes (pnj_combat)")
	var sous := Node3D.new()
	sous.name = "sous_arbre"
	var niche := _corps(Vector3(2.0, 0, -8.0), "ennemis", "ennemi_niche")
	sous.add_child(niche)
	scene.add_child(sous)
	await _comparer("sous-arbre avec un ennemi")
	if _eg != null:
		_eg.call("rids", self, "ennemis")
	var sorti := ennemis[5]
	scene.remove_child(sorti)
	await _comparer("ennemi retiré de l'arbre (non libéré)")
	scene.add_child(sorti)
	await _comparer("ennemi remis dans l'arbre")
	if _eg != null:
		_eg.call("rids", self, "ennemis")
	scene.remove_child(fantome)
	fantome.free()
	var remplacant := _corps(Vector3(5.5, 0, -7.0), "ennemis", "ennemi_remplacant")
	scene.add_child(remplacant)
	await _comparer("membre non physique remplacé par un corps")
	if _eg != null:
		_eg.call("rids", self, "ennemis")
	niche.reparent(scene)
	await _comparer("reparentage")
	if _eg != null:
		_eg.call("rids", self, "ennemis")
	cibles[1].add_to_group("ennemis")
	await _comparer("add_to_group sur un nœud déjà dans l'arbre")
	if _eg != null:
		_eg.call("rids", self, "ennemis")
	ennemis[6].collision_layer = 0   # mort : calque 0, reste dans le groupe (draugr.gd / ennemi_base.gd)
	await _comparer("mort (collision_layer = 0)")

	# ---------------------------------------------------------------- B : vraies fonctions
	await _vraies_fonctions()
	print("RESUME test_exclusions_rayons : %s" % ("OK" if _ok else "ECHEC"))
	quit(0 if _ok else 1)

## Nœud dans l'arbre auquel on donne APRÈS COUP un script du jeu (son _ready ne tourne pas : pas de modèle, pas de groupe).
func _porteur(script_: Script, pos: Vector3, nom: String, corps := true) -> Node:
	var n: Node3D = _corps(pos, "", nom) if corps else Node3D.new()
	n.name = nom
	if not corps:
		n.position = pos
	scene.add_child(n)
	n.set_script(script_)
	n.set_process(false)
	n.set_physics_process(false)
	return n

func _legacy_vue(soi: CollisionObject3D, de: Vector3, vers: Vector3, avec_joueur := true) -> bool:
	var q := PhysicsRayQueryParameters3D.create(de, vers)
	var ex: Array[RID] = [soi.get_rid()]
	if avec_joueur:
		ex.append(joueur.get_rid())
	ex.append_array(_ref("ennemis"))
	q.exclude = ex
	return scene.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _vraies_fonctions() -> void:
	var points: Array[Vector3] = []
	for i in 9:
		for k in 4:
			points.append(Vector3(-8.0 + i * 2.0, 0.0, -9.0 + k * 4.5))
	var sig := PackedStringArray()
	# draugr._ligne_de_vue
	var d := _porteur(load(DRAUGR), Vector3(0, 0, -9.5), "porteur_draugr")
	d.set("joueur", joueur)
	await _phys()
	var diff := 0
	for p in points:
		(d as Node3D).global_position = p
		await _phys(1)
		var v: bool = d.call("_ligne_de_vue")
		var ref := _legacy_vue(d, p + Vector3(0, 1.5, 0), joueur.global_position + Vector3(0, 1.2, 0))
		diff += 0 if v == ref else 1
		sig.append("1" if v else "0")
	_verif(diff == 0, "B draugr._ligne_de_vue = ancienne boucle sur %d positions" % points.size())
	print("SIG draugr_vue " + "".join(sig))
	# EnnemiBase / BeteQuat
	var eb := _porteur(BeteQuat, Vector3(0, 0, -9.5), "porteur_bete")
	eb.set("joueur", joueur)
	await _phys()
	sig = PackedStringArray()
	diff = 0
	for p in points:
		var de := p + Vector3(0, 1.4, 0)
		var vers := joueur.global_position + Vector3(0, 1.2, 0)
		var v: bool = eb.call("_ligne_de_vue_vers", de, vers)
		diff += 0 if v == _legacy_vue(eb, de, vers) else 1
		var dir := (Vector3(vers.x, de.y, vers.z) - de).normalized()
		var l: bool = eb.call("_libre", dir, 6.0, p + Vector3(0, 0.5, 0))
		var ql := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) + dir * 6.0)
		var exl: Array[RID] = [eb.get_rid(), joueur.get_rid()]
		exl.append_array(_ref("ennemis"))
		ql.exclude = exl
		diff += 0 if l == scene.get_world_3d().direct_space_state.intersect_ray(ql).is_empty() else 1
		var s: Dictionary = eb.call("_sol_normale", p + Vector3(0.3, 0, 0.3))
		var qs := PhysicsRayQueryParameters3D.create(p + Vector3(0.3, 1.2, 0.3), p + Vector3(0.3, -3.0, 0.3))
		qs.exclude = exl
		var hs := scene.get_world_3d().direct_space_state.intersect_ray(qs)
		diff += 0 if (s.is_empty() == hs.is_empty() and (s.is_empty() or (s["p"] as Vector3).is_equal_approx(hs["position"]))) else 1
		sig.append("%d%d%s" % [int(v), int(l), "-" if s.is_empty() else "%.2f" % (s["p"] as Vector3).y])
	_verif(diff == 0, "B EnnemiBase._ligne_de_vue_vers / _libre / BeteQuat._sol_normale = ancienne boucle")
	print("SIG ennemi_base " + ",".join(sig))
	# Rivalites._en_vue (soi = porteur draugr : sa propriété joueur est exclue)
	sig = PackedStringArray()
	diff = 0
	for i in ennemis.size():
		var soi := ennemis[i]
		var cible := ennemis[(i + 5) % ennemis.size()]
		var v: bool = Rivalites._en_vue(soi, cible)
		var q := PhysicsRayQueryParameters3D.create(soi.global_position + Vector3(0, 0.8, 0), cible.global_position + Vector3(0, 0.8, 0))
		q.exclude = _ref("ennemis")
		diff += 0 if v == scene.get_world_3d().direct_space_state.intersect_ray(q).is_empty() else 1
		sig.append("1" if v else "0")
	_verif(diff == 0, "B Rivalites._en_vue = ancienne boucle")
	print("SIG rivalites " + "".join(sig))
	# Sang
	_verif(_ids(Sang._exclus(self)) == _ids(_ref("ennemis")), "B Sang._exclus = ancienne boucle")
	sig = PackedStringArray()
	diff = 0
	for p in points:
		for o in [Vector3.ZERO, Vector3(0.35, 0, 0), Vector3(0, 0, 0.35)]:
			var pos: Vector3 = p + o + Vector3(0, 1.0, 0)
			var r := Sang.sol_sous(joueur, pos, 0.6, 3.0)
			var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6, pos + Vector3.DOWN * 3.0, 1, _ref("ennemis"))
			var h := scene.get_world_3d().direct_space_state.intersect_ray(q)
			var hr: Dictionary = {} if h.is_empty() or not Sang._surface(h) else h
			diff += 0 if _txt(r) == _txt(hr) else 1
			sig.append(_txt(r))
	_verif(diff == 0, "B Sang.sol_sous = ancienne boucle sur %d points" % sig.size())
	print("SIG sang " + str(hash(",".join(sig))))
	# PixelCritters._exclusions
	var pc := _porteur(PixelCritters, Vector3.ZERO, "porteur_critters", false)
	pc.set("joueur", joueur)
	var exc: Array = pc.call("_exclusions")
	var refc: Array[RID] = [joueur.get_rid()]
	refc.append_array(_ref("ennemis"))
	_verif(_ids(exc) == _ids(refc), "B PixelCritters._exclusions = ancienne boucle")
	# ProjectileSort._mur_entre
	var ps := _porteur(ProjectileSort, Vector3.ZERO, "porteur_sort", false)
	sig = PackedStringArray()
	diff = 0
	for p in points:
		var a := p + Vector3(0, 1.0, 0)
		var b := joueur.global_position + Vector3(0, 1.0, 0)
		var v: bool = ps.call("_mur_entre", a, b)
		var q := PhysicsRayQueryParameters3D.create(a, b)
		q.exclude = _ref("ennemis|cibles_combat")
		diff += 0 if v == not scene.get_world_3d().direct_space_state.intersect_ray(q).is_empty() else 1
		sig.append("1" if v else "0")
	_verif(diff == 0, "B ProjectileSort._mur_entre = ancienne boucle")
	print("SIG projectile_sort " + "".join(sig))
	# LanceurSorts._exclus_rids
	var ls := LanceurSorts.new(joueur, "ennemis")
	var refl: Array[RID] = [joueur.get_rid()]
	refl.append_array(_ref("ennemis|cibles_combat"))
	_verif(_ids(ls._exclus_rids()) == _ids(refl), "B LanceurSorts._exclus_rids = ancienne boucle")
	# flèches ennemies réelles : traversent les ennemis, se plantent dans le mur / le muret / le joueur (sans recevoir_coup)
	var tireur := ennemis[0]
	var fleches: Array = []
	for i in 12:
		var dep := Vector3(-6.0 + i * 1.1, 1.3, 7.0)
		var dir := (Vector3(-7.0 + i * 1.3, 1.1, -10.3) - dep).normalized()
		fleches.append(Projectile.tirer(scene, dep, dir, tireur, 5.0, null))
	await _phys(150)
	sig = PackedStringArray()
	var traverse := 0
	for f in fleches:
		if is_instance_valid(f):
			var p: Vector3 = (f as Node3D).global_position
			sig.append("%s@%.2f,%.2f,%.2f" % [String(f.get("resultat")), p.x, p.y, p.z])
			traverse += 1 if p.z < -9.0 else 0
		else:
			sig.append("libre")
	_verif(traverse > 0, "B flèches ennemies : %d traversent les rangs d'ennemis jusqu'au mur" % traverse)
	print("SIG fleches " + " ".join(sig))
