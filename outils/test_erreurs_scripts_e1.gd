extends SceneTree
## Lot E1 (audit 2026-12-04) : reproduction des 31 SCRIPT ERROR de la session 8 h (code 521dc198), dans le vrai monde, à midi.
##   1. statuts.gd:159 « Nonexistent 'float' constructor » ×18 : sort de feu (statut brûlure) sur un villageois. Avertissement : le civil
##      « encaisse sans mal », aucun statut ne doit lui rester ; agression : la brûlure va au PnjCombat qui a pris son corps (il perd de
##      la vie), jamais au villageois (dont `vie` est le nœud Vie) ; le corps rendu (apaiser) ne lève aucune erreur.
##   2. liquides.gd:196 « Nonexistent 'String' constructor » ×11 : surface d'une goutte sur un Cassable (méthode matiere()) et sur un
##      ObjetVivant (propriété matiere) : bonne matière, aucune erreur.
##   3. session_longue_solo.gd:421 « Invalid access to property or key 'lt_v127_2' » ×2 : l'achèvement des survivants d'une vague
##      (LT.achever_ennemis) quand un ennemi sort du registre `draugrs` (libéré) pendant l'attente entre deux coups.
## Les SCRIPT ERROR sont comptées DANS le processus (LT.CompteurErreurs) : chaque cas exige 0 nouvelle erreur.
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_erreurs_scripts_e1.gd -- --nouvelle --paisible
const SCENE := preload("res://scenes/foret_test.tscn")
const LT := preload("res://outils/lot_t_commun.gd")
var m: Node3D
var cr: Crime
var j: CharacterBody3D
var err: LT.CompteurErreurs
var _echecs := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(ok: bool, msg: String) -> void:
	print(("OK    " if ok else "ECHEC ") + msg)
	if not ok:
		_echecs += 1

func _attendre(s: float) -> void:
	for i in int(s * 60.0):
		if j != null:
			j.vie = j.vie_max
		await physics_frame

func _tester() -> void:
	err = LT.CompteurErreurs.new()
	OS.add_logger(err)
	m = SCENE.instantiate()
	m.set_meta("test", true)
	root.add_child(m)
	var t0 := Time.get_ticks_msec()
	while not m.village.prets and Time.get_ticks_msec() - t0 < 60000:
		await physics_frame
	for i in 30:
		await physics_frame
	cr = Crime.trouver(m)
	j = m.joueur
	j.vie_max = 100000.0
	j.vie = 100000.0
	m.cycle.heure = 12.0
	await _attendre(1.0)
	_verif(cr != null, "nœud Crime branché dans le monde")
	if cr != null:
		await _cas_statuts_villageois()
	_cas_surface_liquides()
	await _cas_registre_draugrs()
	_fin()

# ------------------------------------------------------------------ 1. statuts sur un villageois

func _civil() -> Node3D:
	for v in get_nodes_in_group("villageois"):
		if v is Node3D and v.visible and v.get("vie") is Node and v.get("remplace") == null and not cr.est_garde(v) and v.is_inside_tree():
			return v
	return null

func _cas_statuts_villageois() -> void:
	var v := _civil()
	_verif(v != null, "un villageois civil dont `vie` est le nœud Vie (%s)" % (v.get("vie") if v != null else "aucun"))
	if v == null:
		return
	j.global_position = v.global_position + Vector3(1.5, 0.1, 0.0)
	var info := {"type": "feu", "attaque": "sort", "statut": "brulure", "duree_statut": 3.0, "puissance_statut": 5.0,
		"lanceur": j, "attaquant": j}
	# avertissement : touché sans mal
	var se0 := err.script_err
	var r1 := DegatsCombat.appliquer(v, 10.0, j.global_position, false, info.duplicate())
	await _attendre(2.0)
	_verif(r1 == "touche" and cr.dernier.get("type") == "avertissement", "1er sort de feu sur le civil = avertissement (« %s », %s)" % [r1, cr.dernier.get("type")])
	_verif(v.get_node_or_null(Statuts.NOM) == null, "avertissement : aucun statut posé sur le villageois (il encaisse sans mal)")
	_verif(err.script_err == se0, "avertissement + 2 s de brûlure possible : 0 erreur de script (%d)" % (err.script_err - se0))
	# agression : la brûlure va au combattant qui porte son corps
	se0 = err.script_err
	var r2 := DegatsCombat.appliquer(v, 10.0, j.global_position, false, info.duplicate())
	var c := cr.combattant_de(v)
	_verif(c != null, "2e sort = agression : un PnjCombat a pris le corps (« %s »)" % r2)
	if c == null:
		return
	var st := Statuts.de(c, false)
	_verif(st != null and st.actifs.has("brulure"), "la brûlure est sur le PnjCombat")
	_verif(v.get_node_or_null(Statuts.NOM) == null, "aucun nœud Statuts sous le villageois remplacé")
	var vie0 := float(c.vie)
	await _attendre(1.6)
	_verif(is_instance_valid(c) and float(c.vie) < vie0, "le PnjCombat brûle (vie %.1f → %.1f)" % [vie0, float(c.vie) if is_instance_valid(c) else -1.0])
	_verif(err.script_err == se0, "agression + brûlure : 0 erreur de script (%d)" % (err.script_err - se0))
	# corps rendu : le villageois reprend sa vie, rien ne doit brûler sous lui
	se0 = err.script_err
	cr.apaiser_tous()
	var t := Time.get_ticks_msec()
	while v.get("remplace") != null and Time.get_ticks_msec() - t < 20000:
		await _attendre(0.25)
	await _attendre(3.0)
	_verif(v.get("remplace") == null, "apaisé : le villageois a repris son corps")
	_verif(err.script_err == se0, "corps rendu + 3 s : 0 erreur de script (%d)" % (err.script_err - se0))

# ------------------------------------------------------------------ 2. surface d'une goutte

func _surface(c: Object) -> String:
	return Liquides.surface({"collider": c, "position": Vector3(0, 1, 0), "normal": Vector3(0, 0, 1)})

func _cas_surface_liquides() -> void:
	var se0 := err.script_err
	var cas := []
	var urne := Cassable.new()
	urne.genre = "urne"
	cas.append([urne, "pierre", "Cassable urne (poterie)"])
	var ton := Cassable.new()
	ton.genre = "tonneau"
	cas.append([ton, "bois", "Cassable tonneau"])
	var fer := Cassable.new()
	fer.genre = "objet"
	fer.matiere_objet = "fer"
	cas.append([fer, "metal", "Cassable objet en fer"])
	var verre := ObjetVivant.new()
	verre.matiere = "verre"
	cas.append([verre, "pierre", "ObjetVivant en verre"])
	var nu := ObjetVivant.new()
	cas.append([nu, "bois", "ObjetVivant sans matière"])
	for k: Array in cas:
		var s0 := err.script_err
		var s := _surface(k[0])
		_verif(s == k[1] and err.script_err == s0, "surface d'une goutte sur %s = « %s » (attendu « %s », %d erreur(s) de script)" % [k[2], s, k[1], err.script_err - s0])
		(k[0] as Node).free()
	_verif(err.script_err == se0, "surfaces : 0 erreur de script")

# ------------------------------------------------------------------ 3. registre des ennemis modifié pendant l'achèvement

func _cas_registre_draugrs() -> void:
	var se0 := err.script_err
	var base := j.global_position + Vector3(8, 0, 0)
	var a: Node = m.creer_draugr("sbire", base, 0.0, false, {"ident": "e1t_a"})
	var b: Node = m.creer_draugr("sbire", base + Vector3(2, 0, 0), 0.0, false, {"ident": "e1t_b"})
	await _attendre(0.5)
	_verif(m.draugrs.get("e1t_a") == a and m.draugrs.get("e1t_b") == b, "deux ennemis e1t_a, e1t_b au registre, dans cet ordre")
	# pendant l'attente qui suit la mort de A, B est libéré (comme un cadavre retiré par le plafond de ragdolls) : il sort du registre
	var liberer := func() -> void:
		if is_instance_valid(b):
			b.queue_free()
	process_frame.connect(liberer, CONNECT_ONE_SHOT)
	var tues := await LT.achever_ennemis(self, m, j, "e1t_", 2, 1)
	_verif(not m.draugrs.has("e1t_b"), "B libéré pendant l'attente : sorti du registre (lot D)")
	_verif(tues == 1 and not a.vivant(), "achever_ennemis : A achevé, B ignoré (%d tué)" % tues)
	_verif(err.script_err == se0, "achèvement avec registre modifié : 0 erreur de script (%d)" % (err.script_err - se0))

func _fin() -> void:
	for l in err.distincts(10):
		if String(l[1]).begins_with("SCRIPT"):
			print("  erreur vue ×%d : %s" % [l[0], l[1]])
	print("ECHECS : %d" % _echecs)
	print("RESULTAT : " + ("OK" if _echecs == 0 else "ÉCHEC"))
	OS.remove_logger(err)
	m.queue_free()
	await process_frame
	quit(1 if _echecs > 0 else 0)
