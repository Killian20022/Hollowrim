extends SceneTree
## Étape 0 de l'agrandissement (technical_audit/WORLD_EXPANSION_READINESS.md §3) : empreintes de déterminisme PAR SYSTÈME.
## Part de outils/empreinte_monde.gd (lot L, empreinte globale) : même construction (--nouvelle, arbre en pause), mais une empreinte
## md5 par système, pour qu'un changement d'un système (graines par morceau, relief extensible…) laisse la preuve que les AUTRES
## n'ont pas bougé. L'empreinte globale du lot L cassera par construction à l'étape 4 ; celles-ci non, système par système.
##
## Systèmes (une ligne « SYSTEME <nom> n=<entrées> md5=<hex> » chacun ; le détail suit en lignes « D <nom> <entrée> ») :
##   relief   : hauteurs des nœuds du maillage (monde.hauteurs_maillage, octets exacts) + monde.hauteur() sur une grille de 1 m
##              décalée de 0,5 m (entre les nœuds) + hauteurs de référence des lieux (h_centre, h_cercle, h_village…) ;
##   foret    : monde.arbres (transforms) + poses MultiMesh de vegetation.gd, sous_bois.gd, details_sol.gd (Instanciation.journal)
##              + collisions des arbres (« CollisionsArbres ») ;
##   rochers  : poses MultiMesh de rochers.gd et sol_v2.gd + collisions (« CollisionsRochers », « SolV2Decor ») ;
##   village  : sous-arbre monde.village + abords / rues / mobilier / eau du village + poses MultiMesh des scripts du village
##              + villageois (id@position) ;
##   grotte   : sous-arbres monde.grotte_acces (et sa grotte) ;
##   crypte   : sous-arbres monde.tertre (tumulus) et monde.tertre.crypte (donjon) ;
##   ennemis  : registre monde.draugrs (id@position) ; ennemis_pos : les mêmes positions SANS les ids (étape 2 : ids à part) ;
##   cercle   : poses MultiMesh de cercle_runique.gd + « Composition » ;
##   reste    : tous les autres Node3D (classe:nom@position), pour que rien n'échappe à la comparaison ;
##   rng      : état du RNG global (graine 1234) après _ready (même ordre de consommation <=> même état).
## Les poses MultiMesh viennent du journal d'Instanciation (les MultiMesh sont vides en --headless : on relève les transforms
## données à Instanciation.repartir, rangées par fichier source SANS numéro de ligne).
## N'utilise que ce qui existe déjà à la base a0843e99 : la même commande marche avant et après les étapes 1-2 (comparaison).
##   godot --headless --path . --script res://outils/empreinte_systemes.gd -- --nouvelle --sortie=C:/…/systemes.txt
## Comparer deux sorties : grep '^SYSTEME' a.txt > a.s ; grep '^SYSTEME' b.txt > b.s ; diff a.s b.s (outils/valider_fondations_0_2.sh).
const SCENE := preload("res://scenes/foret_test.tscn")

## Fichier source d'un appel Instanciation.repartir -> système.
const SOURCES := {
	"vegetation.gd": "foret", "sous_bois.gd": "foret", "details_sol.gd": "foret",
	"rochers.gd": "rochers", "sol_v2.gd": "rochers",
	"cercle_runique.gd": "cercle",
}
## Scripts dont le nœud (enfant du monde) appartient au village.
const SCRIPTS_VILLAGE := ["abords_village.gd", "eau_village.gd", "rues_village.gd", "mobilier_village.gd"]
## Nœuds nommés (enfants du monde) -> système.
const NOMS := {"CollisionsArbres": "foret", "CollisionsRochers": "rochers", "SolV2Decor": "rochers", "Composition": "cercle"}
const ORDRE := ["relief", "foret", "rochers", "village", "grotte", "crypte", "ennemis", "ennemis_pos", "cercle", "reste", "rng"]

var _par_systeme := {}   # nom -> Array[String] (Array : référence, modifiable en place)

func _init() -> void:
	_lancer.call_deferred()

func _ajouter(sys: String, entree: String) -> void:
	if not _par_systeme.has(sys):
		_par_systeme[sys] = []
	(_par_systeme[sys] as Array).append(entree)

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

static func _nom(n: Node) -> String:
	var nom := String(n.name)
	if nom.begins_with("@"):
		nom = nom.get_slice("@", 1)
	return nom

static func _fichier_script(n: Node) -> String:
	var sc: Variant = n.get_script()
	return (sc as Script).resource_path.get_file() if sc is Script else ""

## Racines de sous-arbres -> système (id d'instance -> nom). L'ordre compte : la crypte (enfant du monde) avant le tertre.
func _racines(m: Node3D) -> Dictionary:
	var r := {}
	var tertre: Variant = m.get("tertre")
	if tertre is Node and is_instance_valid(tertre):
		var crypte: Variant = (tertre as Node).get("crypte")
		if crypte is Node and is_instance_valid(crypte):
			r[(crypte as Node).get_instance_id()] = "crypte"
		r[(tertre as Node).get_instance_id()] = "crypte"
	var ga: Variant = m.get("grotte_acces")
	if ga is Node and is_instance_valid(ga):
		r[(ga as Node).get_instance_id()] = "grotte"
		var gr: Variant = (ga as Node).get("grotte")
		if gr is Node and is_instance_valid(gr):
			r[(gr as Node).get_instance_id()] = "grotte"
	var gm: Variant = m.get("grotte")
	if gm is Node and is_instance_valid(gm):
		r[(gm as Node).get_instance_id()] = "grotte"
	var vil: Variant = m.get("village")
	if vil is Node and is_instance_valid(vil):
		r[(vil as Node).get_instance_id()] = "village"
	for c in m.get_children():
		if NOMS.has(String(c.name)):
			r[c.get_instance_id()] = NOMS[String(c.name)]
		elif _fichier_script(c) in SCRIPTS_VILLAGE:
			r[c.get_instance_id()] = "village"
	for v in get_nodes_in_group("villageois"):
		r[v.get_instance_id()] = "village"
	return r

## Système d'un nœud : celui de son premier ancêtre (lui compris) qui est une racine ; « reste » sinon.
static func _systeme_de(n: Node, racines: Dictionary, m: Node) -> String:
	var p := n
	while p != null and p != m:
		var id := p.get_instance_id()
		if racines.has(id):
			return racines[id]
		p = p.get_parent()
	return "reste"

func _relief(m: Node3D) -> void:
	var hs: Variant = m.get("hauteurs_maillage")
	if hs is PackedFloat64Array:
		var h64: PackedFloat64Array = hs
		_ajouter("relief", "maillage n=%d md5=%s" % [h64.size(), _md5_octets(h64.to_byte_array())])
	for cle in ["h_centre", "h_cercle", "h_tumulus", "h_village", "h_grotte"]:
		_ajouter("relief", "%s %.6f" % [cle, float(m.get(cle))])
	# monde.hauteur() entre les nœuds (pas de 1 m décalé de 0,5 m) sur l'étendue actuelle du terrain : 240 x 240 appels
	var demi := float(m.TAILLE) * 0.5
	var lignes := PackedStringArray()
	var z := -demi + 0.5
	while z < demi:
		var ligne := PackedFloat64Array()
		var x := -demi + 0.5
		while x < demi:
			ligne.append(float(m.call("hauteur", x, z)))
			x += 1.0
		lignes.append("%.2f:%s" % [z, _md5_octets(ligne.to_byte_array())])
		z += 1.0
	_ajouter("relief", "hauteur_grille_1m n=%d md5=%s" % [lignes.size(), "|".join(lignes).md5_text()])

static func _md5_octets(o: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(o)
	return ctx.finish().hex_encode()

func _journal_instanciation(journal: Array) -> void:
	var sans_source := 0
	for e: Dictionary in journal:
		var src := String(e.get("source", "?")).get_slice(":", 0)
		if src == "?":
			sans_source += 1   # get_stack() vide (pas de débogueur) : la pose reste comptée, dans « reste »
		var sys: String = SOURCES.get(src, "")
		if sys == "":
			sys = "village" if (src.begins_with("village") or src.begins_with("abords_village") or src.begins_with("rues_village") or src.begins_with("mobilier_village") or src.begins_with("eau_village")) else ""
		if sys == "":
			sys = "crypte" if (src.begins_with("crypte") or src.begins_with("tertre") or src.begins_with("donjon")) else ""
		if sys == "":
			sys = "grotte" if src.begins_with("grotte") else "reste"
		var mesh: Variant = e.get("mesh")
		var aabb := (mesh as Mesh).get_aabb() if mesh is Mesh else AABB()
		var xfs: Array = e.get("xfs", [])
		var tt := PackedStringArray()
		for t: Transform3D in xfs:
			tt.append(_xf(t))
		_ajouter(sys, "mm %s %s n=%d p=%s %s" % [src, _v(aabb.position) + "/" + _v(aabb.size), xfs.size(), str(e.get("principal", true)), "|".join(tt).md5_text()])
	print("EMPREINTE_SYS journal d'Instanciation : %d poses, %d sans fichier source%s" % [journal.size(), sans_source,
		" (AVERTISSEMENT : forêt / rochers / cercle ne contiennent alors que leurs arbres et collisions)" if sans_source > 0 else ""])

func _lancer() -> void:
	Instanciation.journal = []   # poses de tous les MultiMesh (voir l'en-tête)
	var m: Node3D = SCENE.instantiate()
	m.set_meta("test", true)
	paused = true   # ennemis, PNJ et faune figés : positions de leur pose ; _ready continue (process_frame)
	var t0 := Time.get_ticks_msec()
	root.add_child(m)
	while not m.pret and Time.get_ticks_msec() - t0 < 300000:
		await process_frame
	print("EMPREINTE_SYS monde pret=%s en %.1f s" % [str(m.pret), (Time.get_ticks_msec() - t0) / 1000.0])
	var journal: Array = Instanciation.journal if Instanciation.journal is Array else []
	Instanciation.journal = null
	_ajouter("rng", "etat %s graine %s" % [str(m.rng.state), str(m.rng.seed)])
	_relief(m)
	for t: Transform3D in m.arbres:
		_ajouter("foret", "arbre " + _xf(t))
	_journal_instanciation(journal)
	for id in m.draugrs:
		var e = m.draugrs[id]
		var pos := _v(e.global_position) if is_instance_valid(e) and e.is_inside_tree() else "hors"
		_ajouter("ennemis", "%s@%s" % [id, pos])
		_ajouter("ennemis_pos", pos)
	for v in get_nodes_in_group("villageois"):
		var vid := str(v.get("donnees").get("id", v.name)) if v.get("donnees") is Dictionary else str(v.name)
		_ajouter("village", "pnj %s@%s" % [vid, _v(v.global_position)])
	var racines := _racines(m)
	for n: Node in m.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if not n3.is_inside_tree():
			continue
		var cle := "%s:%s@%s" % [n3.get_class(), _nom(n3), "corps" if _dans_un_corps(n3, m) else _v(n3.global_position)]
		_ajouter(_systeme_de(n3, racines, m), "noeud " + cle)
	var lignes := PackedStringArray()
	var tries := {}
	for sys: String in ORDRE:
		var l: Array = (_par_systeme.get(sys, []) as Array).duplicate()
		l.sort()
		tries[sys] = l
		var s := "SYSTEME %s n=%d md5=%s" % [sys, l.size(), "\n".join(PackedStringArray(l)).md5_text()]
		print("EMPREINTE_SYS ", s)
		lignes.append(s)
	for sys: String in ORDRE:
		for e in (tries[sys] as Array):
			lignes.append("D %s %s" % [sys, String(e)])
	var sortie := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie="):
			sortie = a.substr(9)
	if sortie != "":
		var f := FileAccess.open(sortie, FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(lignes) + "\n")
			f.close()
		else:
			print("EMPREINTE_SYS ERREUR : écriture impossible de ", sortie)
	print("EMPREINTE_SYS FIN")
	paused = false
	m.queue_free()
	await process_frame
	quit(0)
