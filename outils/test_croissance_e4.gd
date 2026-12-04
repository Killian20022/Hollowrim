extends SceneTree
## Lot E4 de l'audit technique (croissance mémoire de la session de 8 h s8h_521dc198) : non-régression des accumulations trouvées.
## N cycles d'une action, puis : croissance des nœuds, des orphelins, des caches statiques et de MEMORY_STATIC ≤ seuil.
##   godot --headless --path . --script res://outils/test_croissance_e4.gd -- --nouvelle [--cycles=120] [--scenarios=casse]
## Scénarios :
##   casse : un Cassable (urne / tonneau de la crypte, de la grotte, objets de composition) déplacé puis brisé (chemin de la
##     télékinésie et des chocs : CasseObjets.eclater sur le maillage PROPRE de l'objet), libéré, ×N. Avant le correctif, chaque casse
##     laissait dans CasseObjets._decoupes une entrée (clé = id du maillage libéré, jamais relue) avec ses ArrayMesh de morceaux.
const SEUIL_NOEUDS := 10          # nœuds en plus après N cycles (hors chauffe), tolérance du pool d'éclats
const SEUIL_ORPHELINS := 5
const SEUIL_MEM_MO := 1.0         # MEMORY_STATIC en plus après N cycles (hors chauffe)

var echecs := 0
var racine: Node3D
var _mat: Material

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _arg(nom: String, defaut: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nom):
			return a.get_slice("=", 1)
	return defaut

func _init() -> void:
	_lancer.call_deferred()

func _lancer() -> void:
	racine = Node3D.new()
	racine.name = "E4"
	root.add_child(racine)
	var sol := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	sol.add_child(cs)
	racine.add_child(sol)
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.45, 0.33, 0.2))
	_mat = Palette.materiau(ImageTexture.create_from_image(img))
	var n := int(_arg("cycles", "120"))
	for sc in _arg("scenarios", "casse").split(",", false):
		match sc:
			"casse": await _casse(n)
			_: ok(false, "scénario inconnu : " + sc)
	print("VERDICT %s (%d échec(s))" % ["OK" if echecs == 0 else "ECHEC", echecs])
	quit(0 if echecs == 0 else 1)

func _images(k: int) -> void:
	for i in k:
		await physics_frame
		await process_frame

## Tampon d'un tonneau (cylindre 24 côtés, triangles non indexés) au format de Cassable.monter.
func _tampon() -> Dictionary:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.36
	cm.bottom_radius = 0.38
	cm.height = 0.95
	cm.radial_segments = 24
	cm.rings = 6
	var a := cm.get_mesh_arrays()
	var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uu: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	for i in ii:
		v.append(vv[i] + Vector3(0, 0.475, 0))
		n.append(nn[i])
		u.append(uu[i])
		c.append(Color.WHITE)
	return {"nom": "bois", "v": v, "n": n, "u": u, "c": c}

func _un_cycle(k: int, tampon: Dictionary) -> void:
	var o := Cassable.new()
	o.monter("e4:tonneau:%d" % k, "tonneau", 1.0, [tampon], {"bois": _mat})
	racine.add_child(o)
	o.position = Vector3(float(k % 5) * 3.0 - 6.0, 0.0, -4.0)
	await _images(2)
	o.deplace = true                      # saisi par la télékinésie / bousculé (saisi_telekinesie, recevoir_choc)
	o.casser(true, o.global_position + Vector3(1, 0.5, 0))
	await _images(3)
	o.queue_free()
	await _images(2)

func _releve() -> Dictionary:
	await _images(4)
	return {"noeuds": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphelins": Node.get_orphan_node_ids().size(),
		"mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"decoupes": CasseObjets._decoupes.size(), "donnees": CasseObjets._donnees.size(),
		"eclats": CasseObjets.nb_eclats()}

func _casse(n: int) -> void:
	var tampon := _tampon()
	var chauffe := 10
	for k in chauffe:
		await _un_cycle(k, tampon)
	var a := await _releve()
	print("E4 casse : après %d cycles de chauffe : %s" % [chauffe, a])
	for k in n:
		await _un_cycle(chauffe + k, tampon)
		if (k + 1) % 40 == 0:
			print("E4 casse : cycle %d : %s" % [k + 1, await _releve()])
	var b := await _releve()
	print("E4 casse : après %d cycles : %s" % [n, b])
	ok(int(b["decoupes"]) - int(a["decoupes"]) <= 2, "casse ×%d : cache de découpes borné (%d → %d entrées)" % [n, a["decoupes"], b["decoupes"]])
	# un éclat = RigidBody3D + CollisionShape3D + MeshInstance3D ; au plus MAX_ECLATS en vie (VIE s) : on compare hors éclats
	var na := int(a["noeuds"]) - 3 * int(a["eclats"])
	var nb := int(b["noeuds"]) - 3 * int(b["eclats"])
	ok(nb - na <= SEUIL_NOEUDS, "casse ×%d : nœuds hors éclats %d → %d (≤ +%d ; éclats en vie %d → %d, borne %d)" % [n, na, nb, SEUIL_NOEUDS, a["eclats"], b["eclats"], CasseObjets.MAX_ECLATS])
	ok(int(b["orphelins"]) - int(a["orphelins"]) <= SEUIL_ORPHELINS, "casse ×%d : orphelins %d → %d (≤ +%d)" % [n, a["orphelins"], b["orphelins"], SEUIL_ORPHELINS])
	ok(float(b["mem"]) - float(a["mem"]) <= SEUIL_MEM_MO, "casse ×%d : MEMORY_STATIC %.2f → %.2f Mo (≤ +%.1f Mo)" % [n, a["mem"], b["mem"], SEUIL_MEM_MO])
