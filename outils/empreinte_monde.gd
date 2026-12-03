extends SceneTree
## Lot L (audit 2026-12-03) : empreinte du monde au démarrage, pour prouver qu'un changement de monde.gd ne modifie RIEN en jeu normal.
## Bâtit le monde comme les tests (--nouvelle, sans chargement étalé), puis écrit :
##   - l'état du RNG global (graine 1234) juste après _ready : même ordre de consommation <=> même état ;
##   - les arbres (monde.arbres), les instances de tous les MultiMesh, le registre des ennemis (monde.draugrs), les villageois ;
##   - le multiensemble (classe, nom sans @n, position arrondie au mm) de tous les Node3D de l'arbre, avec une empreinte par famille.
## Sortie : une ligne « CLE valeur » par mesure, sur la sortie standard et dans --sortie=<fichier> (chemin Windows ou user://).
##   godot --headless --path . --script res://outils/empreinte_monde.gd -- --nouvelle --sortie=C:/…/empreinte.txt
const SCENE := preload("res://scenes/foret_test.tscn")

var _lignes: PackedStringArray = []

func _init() -> void:
	_lancer.call_deferred()

func _note(cle: String, valeur: Variant) -> void:
	var l := "%s %s" % [cle, str(valeur)]
	_lignes.append(l)
	print("EMPREINTE ", l)

static func _v(p: Vector3) -> String:
	return "%.3f,%.3f,%.3f" % [p.x, p.y, p.z]

static func _xf(t: Transform3D) -> String:
	return "%s|%s|%s|%s" % [_v(t.basis.x), _v(t.basis.y), _v(t.basis.z), _v(t.origin)]

static func _dans_un_corps(n: Node, racine: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != racine:
		if p is CharacterBody3D or p is Skeleton3D:
			return true
		p = p.get_parent()
	return false

func _lancer() -> void:
	var m: Node3D = SCENE.instantiate()
	m.set_meta("test", true)
	paused = true   # ennemis, PNJ et faune figés : leurs positions restent celles de leur pose ; _ready continue (process_frame)
	var t0 := Time.get_ticks_msec()
	root.add_child(m)   # partie synchrone de _ready
	_note("sync_rng_etat", m.rng.state)
	_note("sync_node3d_n", m.find_children("*", "Node3D", true, false).size())
	while not m.pret and Time.get_ticks_msec() - t0 < 300000:
		await process_frame
	print("EMPREINTE monde pret=%s en %.1f s" % [str(m.pret), (Time.get_ticks_msec() - t0) / 1000.0])
	_note("pret", m.pret)
	_note("rng_etat", m.rng.state)
	_note("rng_graine", m.rng.seed)
	var arbres: PackedStringArray = []
	for t: Transform3D in m.arbres:
		arbres.append(_xf(t))
	_note("arbres_n", arbres.size())
	_note("arbres_hash", "|".join(arbres).hash())
	var ennemis: PackedStringArray = []
	for id in m.draugrs:
		var e = m.draugrs[id]
		ennemis.append("%s@%s" % [id, _v(e.global_position) if is_instance_valid(e) and e.is_inside_tree() else "hors"])
	ennemis.sort()
	_note("ennemis_n", ennemis.size())
	_note("ennemis_hash", "|".join(ennemis).hash())
	for e in ennemis:
		_lignes.append("ennemi " + e)
	var pnj: PackedStringArray = []
	for v in get_nodes_in_group("villageois"):
		pnj.append("%s@%s" % [str(v.get("donnees").get("id", v.name)) if v.get("donnees") is Dictionary else str(v.name), _v(v.global_position)])
	pnj.sort()
	_note("villageois_n", pnj.size())
	_note("villageois_hash", "|".join(pnj).hash())
	# toutes les instances de MultiMesh (sapins, rochers, touffes…) et tous les Node3D
	var mm: PackedStringArray = []
	var noeuds: PackedStringArray = []
	var familles := {}
	for n: Node in m.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if not n3.is_inside_tree():
			continue
		var nom := String(n3.name)
		if nom.begins_with("@"):
			nom = nom.get_slice("@", 1)
		# dans un corps animé (CharacterBody3D : squelette, cibles des pieds, arme tenue), la pose dépend de l'image où l'on lit :
		# seul le corps porte sa position, ses descendants sont comptés sans position
		var cle := "%s:%s@%s" % [n3.get_class(), nom, "corps" if _dans_un_corps(n3, m) else _v(n3.global_position)]
		noeuds.append(cle)
		var fam := n3.get_class()
		familles[fam] = int(familles.get(fam, 0)) + 1
		if n3 is MultiMeshInstance3D and (n3 as MultiMeshInstance3D).multimesh != null:
			var mmr := (n3 as MultiMeshInstance3D).multimesh
			var tt: PackedStringArray = []
			for i in mmr.instance_count:
				tt.append(_xf(mmr.get_instance_transform(i)))
			mm.append("%s:%d:%d" % [nom, mmr.instance_count, "|".join(tt).hash()])
	mm.sort()
	noeuds.sort()
	_note("multimesh_n", mm.size())
	_note("multimesh_hash", "|".join(mm).hash())
	for l in mm:
		_lignes.append("multimesh " + l)
	_note("node3d_n", noeuds.size())
	_note("node3d_hash", "|".join(noeuds).hash())
	for l in noeuds:
		_lignes.append("noeud " + l)
	var fk := familles.keys()
	fk.sort()
	for f in fk:
		_lignes.append("famille %s %d" % [f, familles[f]])
	var sortie := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie="):
			sortie = a.substr(9)
	if sortie != "":
		var f := FileAccess.open(sortie, FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(_lignes) + "\n")
			f.close()
	print("EMPREINTE FIN")
	paused = false
	m.queue_free()
	await process_frame
	quit(0)
