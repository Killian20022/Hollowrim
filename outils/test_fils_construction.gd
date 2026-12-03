extends SceneTree
## Audit lot F (technical_audit/lots/LOT_F.md) : constructions en fil d'exécution simultanées, répétées.
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_fils_construction.gd -- --nouvelle [--tours=20] [--grottes=2]
## Avec une fenêtre (godot_slot.sh : hors écran), les fils sont de VRAIS fils (FilVerrou.lancer -> WorkerThreadPool) ; en --headless,
## FilVerrou exécute les constructions sur le fil appelant (serveur de rendu factice) : seuls les comptes sont vérifiés.
## W3 : partie sauvée dans la grotte -> obtenir() reprend la construction lancée d'avance (une seule construction, tâche récupérée).
## W1 + W2 : à chaque tour, intérieur A bâti dans le fil des intérieurs paresseux PENDANT que B se bâtit sur le fil principal
##   (construire_interieur_maintenant) et que `--grottes` grottes se bâtissent dans d'autres fils (GrotteDecor.refus_neige écrit par
##   tous) ; nombre de collisions de A et de B, et de nœuds / formes des grottes, identiques à la référence à chaque tour.

const SCENE := preload("res://scenes/foret_test.tscn")

var m: Node3D
var v: Node3D
var _ok := true
var _n := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	_n += 1
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

func _arg(nom: String, defaut: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nom):
			return int(a.get_slice("=", 1))
	return defaut

func _compte(g: Node) -> Vector3i:
	return Vector3i(g.find_children("*", "", true, false).size(), g.find_children("*", "CollisionShape3D", true, false).size(),
		g.find_children("*", "MeshInstance3D", true, false).size())

func _vider_pose() -> void:
	for i in 2000:
		if v._a_poser.is_empty() and v._faits.is_empty() and v._fil_p < 0:
			break
		await physics_frame

func _tester() -> void:
	m = SCENE.instantiate()
	m.set_meta("test", true)
	root.add_child(m)
	for i in 5:
		await physics_frame
	print("fils réels : %s (serveur %s)" % [str(DisplayServer.get_name() != "headless" and not FilVerrou.sans_fil), DisplayServer.get_name()])
	await _w3()
	v = m.village
	for i in 4800:                 # avec une fenêtre, le village se bâtit en fil : bien plus de 10 s
		if v.prets:
			break
		await physics_frame
	_verif(v.prets, "village prêt")
	m.joueur.set_physics_process(false)
	var lst: Array = v.interieurs.filter(func(ip: Interieur) -> bool: return ip.paresseux)
	_verif(lst.size() >= 2, "au moins 2 intérieurs paresseux (%d)" % lst.size())
	if lst.size() < 2:
		_fin()
		return
	var A: Interieur = lst[0]
	var B: Interieur = lst[1]
	for ip in [A, B]:
		ip.set_process(false)      # pas de chargement / déchargement automatique selon la caméra : le test pilote
	await _vider_pose()
	# références : chacun seul, sur le fil principal
	var ref := {}
	for ip: Interieur in [A, B]:
		if ip.construit:
			ip.decharger()
			await _vider_pose()
		v.construire_interieur_maintenant(ip)
		ref[ip] = ip.collisions.size()
		ip.decharger()
		await _vider_pose()
	print("références : %s = %d collisions, %s = %d collisions" % [A.id, ref[A], B.id, ref[B]])
	_verif(int(ref[A]) > 0 and int(ref[B]) > 0, "les deux intérieurs ont des collisions")
	var tours := _arg("tours", 20)
	var nb_g := _arg("grottes", 2)
	var ref_g := Vector3i.ZERO
	var echecs_tours := 0
	var t0 := Time.get_ticks_msec()
	for tour in tours:
		var gs: Array = []
		var taches: Array = []
		for k in nb_g:
			var g := Grotte.nouvelle(null)
			gs.append(g)
			taches.append(FilVerrou.lancer(GrotteAcces._batir.bind(g), "test_grotte"))
		v.demander_interieur(A)
		v._gerer_paresseux()                  # A : fil des intérieurs paresseux
		var a_en_fil: bool = v._fil_p >= 0
		v.construire_interieur_maintenant(B)  # B : fil principal, pendant que A et les grottes se bâtissent
		var nb_b: int = B.collisions.size()
		for i in 1200:
			if A.construit:
				break
			await physics_frame
		var nb_a: int = A.collisions.size()
		var cg: Array = []
		for k in nb_g:
			FilVerrou.attendre(taches[k])
			cg.append(_compte(gs[k]))
			(gs[k] as Node).free()
		if tour == 0 and nb_g > 0:
			ref_g = cg[0]
		var g_ok := cg.all(func(c: Vector3i) -> bool: return c == ref_g)
		var bon: bool = a_en_fil and A.construit and nb_a == int(ref[A]) and nb_b == int(ref[B]) and g_ok
		if not bon:
			echecs_tours += 1
		print("tour %2d : A %d/%d (fil lancé %s, construit %s), B %d/%d, grottes %s (réf %s) %s" % [tour + 1, nb_a, ref[A], str(a_en_fil),
			str(A.construit), nb_b, ref[B], str(cg), str(ref_g), "" if bon else "<- ÉCART"])
		A.decharger()
		B.decharger()
		await _vider_pose()
	print("MESURE %d tours en %.1f s" % [tours, (Time.get_ticks_msec() - t0) / 1000.0])
	_verif(echecs_tours == 0, "%d tours simultanés (A en fil, B sur le fil principal, %d grotte(s) en fil) : collisions et nœuds identiques à la référence (%d écart(s))" % [tours, nb_g, echecs_tours])
	print("tampons de collisions après les tours : principal %d, fil %d" % [v._coll_principal.size(), v._coll_tache.size()])
	_verif(GrotteDecor.refus_neige is Dictionary, "refus_neige lisible après les tours (%d motifs)" % GrotteDecor.refus_neige.size())
	_fin()

## W3 : la grotte « lancée d'avance » (prelancer, chargement étalé) est reprise par obtenir() au lieu d'une 2e construction.
func _w3() -> void:
	var a: Node3D = m.grotte_acces
	a.attendre_exterieur()
	if a.grotte != null or a._tache >= 0:
		_verif(false, "W3 : grotte encore à construire au départ (grotte %s, tâche %d)" % [str(a.grotte), a._tache])
		return
	GrotteAcces._pre_g = Grotte.nouvelle(null)
	var pre: Grotte = GrotteAcces._pre_g
	GrotteAcces._pre_tache = FilVerrou.lancer(GrotteAcces._batir.bind(pre), "test_pre")
	var g: Grotte = a.obtenir()            # chemin de `restaurer` (partie sauvée dans la grotte)
	_verif(g == pre, "W3 : obtenir() rend la grotte lancée d'avance (une seule construction)")
	_verif(GrotteAcces._pre_tache == -1 and GrotteAcces._pre_g == null, "W3 : tâche d'avance récupérée (plus rien d'orphelin en statique)")
	_verif(g != null and g.is_inside_tree(), "W3 : grotte posée dans la scène")

func _fin() -> void:
	print("ECHECS : %d" % (0 if _ok else 1), "  (", _n, " vérifications)")
	quit(0 if _ok else 1)
