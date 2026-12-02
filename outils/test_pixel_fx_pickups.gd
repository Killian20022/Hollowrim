extends SceneTree
## Test sans fenêtre de PixelFX pickups (scripts/fx/pixel_fx_pickups.gd, docs/PIXELFX.md) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx_pickups.gd [-- --sans-pixelfx-pickups]
## planches, raretés, éclat de coffre (+ dédoublonnage), lueur de butin (commun = rien, plafond, extinction quand le corps est vidé),
## ramassage (local, sans joueur = rien), interrupteurs.

var echecs := 0
var racine: Node3D

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _init() -> void:
	_lancer.call_deferred()

func _frames(n: int) -> void:
	for k in n:
		await process_frame

func _actifs() -> int:
	return int(PixelFx.stats()["actifs"])

func _lancer() -> void:
	racine = Node3D.new()
	root.add_child(racine)
	current_scene = racine
	await _frames(2)
	if OS.get_cmdline_user_args().has("--sans-pixelfx-pickups"):
		ok(not PixelFxPickups.actif(), "--sans-pixelfx-pickups coupe")
		PixelFxPickups.coffre(Vector3.ZERO, "rare")
		ok(_actifs() == 0, "rien n'est joué quand c'est coupé")
		quit(1 if echecs > 0 else 0)
		return
	ok(PixelFxPickups.actif(), "actif par défaut")
	for n in ["pk_lueur", "pk_coffre", "pk_eclat", "pk_orbe"]:
		var p := PixelFx.charger(n)
		ok(p != null and p.monde and p.cadres.size() > 8, "planche %s : monde, %d cases" % [n, p.cadres.size() if p != null else 0])
	# raretés
	ok(PixelFxPickups.rarete_max({"pieces": 50}) == "commun", "pièces seules = commun")
	ok(PixelFxPickups.rarete_max({"pieces": 5, "epee_or": 1}) == "rare", "epee_or = rare")
	ok(PixelFxPickups.rarete_max({"epee_or": 1, "epee_skarnholt": 1}) == "unique", "le plus haut gagne : unique")
	ok(PixelFxPickups.rang("legendaire") == PixelFxPickups.rang("unique") and PixelFxPickups.rang("epique") > PixelFxPickups.rang("rare"), "alias épique / légendaire")
	# coffre (sobriété fx/sobriete_1202 : COFFRE_ACTIF = false -> plus aucun sprite ; le comportement d'avant reste testé si on le rallume)
	var on := 1 if PixelFxPickups.COFFRE_ACTIF else 0
	PixelFxPickups.coffre(Vector3(0, 0, 0), "commun")
	var n1 := _actifs()
	ok(n1 == 2 * on, "coffre commun : %s (%d)" % ["éclat + étincelles" if on else "rien (sobriété)", n1])
	PixelFxPickups.coffre(Vector3(0.3, 0, 0), "rare")
	ok(_actifs() == n1, "second appel au même coffre ignoré")
	PixelFx.tout_arreter()
	await _frames(1)
	PixelFxPickups.coffre(Vector3(20, 0, 0), "rare")
	ok(_actifs() == 3 * on, "coffre rare : %s (%d)" % ["2e volée d'étincelles" if on else "rien (sobriété)", _actifs()])
	PixelFx.tout_arreter()
	await _frames(70)   # laisse passer le délai de dédoublonnage
	PixelFxPickups.coffre(Vector3(40, 0, 0), "commun", true)
	ok(_actifs() == 3 * on, "coffre royal : %s (%d)" % ["2e volée (plus large)" if on else "rien (sobriété)", _actifs()])
	PixelFx.tout_arreter()
	# lueur
	var corps := Node3D.new()
	racine.add_child(corps)
	await _frames(1)
	ok(PixelFxPickups.lueur(corps, "commun") == null, "butin commun : aucune lueur")
	var f := PixelFxPickups.lueur(corps, "rare")
	ok(f != null and f.joue("pk_lueur", corps), "butin rare : lueur qui suit le corps")
	corps.global_position = Vector3(3, 0, 2)
	await _frames(2)
	ok(f.global_position.distance_to(Vector3(3, 0.04, 2)) < 0.01, "la lueur suit (%s)" % f.global_position)
	PixelFxPickups.eteindre(f, corps)
	await _frames(1)
	ok(not f.joue("pk_lueur", corps), "éteinte")
	var autres: Array[Node3D] = []
	var nb := 0
	for i in 10:
		var c := Node3D.new()
		racine.add_child(c)
		autres.append(c)
		if PixelFxPickups.lueur(c, "unique") != null:
			nb += 1
	ok(nb == PixelFxPickups.MAX_LUEURS, "plafond de lueurs : %d" % nb)
	PixelFx.tout_arreter()
	# Butin : la lueur suit le contenu du corps
	var b := Node3D.new()
	b.set_script(load("res://scripts/butin.gd"))
	b.contenu = {"epee_or": 1, "pieces": 12}
	racine.add_child(b)
	await _frames(3)
	ok(b._lueur != null and is_instance_valid(b._lueur) and b._lueur.joue("pk_lueur", b), "butin.gd : lueur sur un corps avec un objet rare")
	b.objets.clear()
	b._apres_fouille()
	await _frames(2)
	ok(not PixelFx.new().joue("pk_lueur", b) and (b._lueur == null or not b._lueur.joue("pk_lueur", b)), "corps vidé : lueur éteinte")
	# ramassage : sans joueur local, rien
	b.queue_free()
	PixelFx.tout_arreter()
	await _frames(2)
	PixelFxPickups.ramassage([{"id": "epee_or", "n": 1, "rarete": "rare"}])
	ok(_actifs() == 0, "ramassage sans joueur local : rien")
	var j := Node3D.new()
	j.add_to_group("joueur_local")
	var cam := Camera3D.new()
	racine.add_child(j)
	racine.add_child(cam)
	cam.current = true
	await _frames(2)
	PixelFxPickups.ramassage([{"id": "epee_or", "n": 1, "rarete": "rare"}])
	ok(_actifs() == (1 if PixelFxPickups.RAMASSAGE else 0), "ramassage : orbe seulement si RAMASSAGE (%d)" % _actifs())
	await _frames(60)
	ok(_actifs() == 0, "l'orbe s'éteint seul")
	print("RESULTAT : ", "ECHEC (%d)" % echecs if echecs > 0 else "OK")
	quit(1 if echecs > 0 else 0)
