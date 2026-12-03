extends SceneTree
## LOT T — STRESS DE CHARGE (T11-T13 de technical_audit/brouillons/B_stabilite.md ; consigne §9 « nombreux ennemis, nombreux
## projectiles, cadavres/objets accumulés, sorts simultanés »).
##   godot [--headless] --path . --script res://outils/stress_charge.gd -- --nouvelle --test-butin
##         [--scenarios=ennemis50,ennemis100,projectiles500,accumulation,sorts] [--mesure-s=30] [--accu=200] [--csv=C:/…/stress.csv]
## Fenêtre hors écran (godot_slot.sh, --disable-vsync) pour des FPS significatifs ; en --headless les FPS ne mesurent que le CPU
## (pas de rendu) et le critère de perf n'est PAS évalué.
##
## ennemisN : N ennemis (draugrs guerrier/sbire/squelette + ~10 % mages et trolls) réveillés en anneau autour du joueur (clairière),
##   --mesure-s s de mêlée (le joueur frappe et pare, soigné), puis tous tués et 15 s de nettoyage. Le scénario est joué DEUX fois :
##   le 2e nettoyage doit revenir au niveau du 1er (± 1 % de nœuds) — sinon fuite par vague.
## projectiles500 (≈ 4 min : 2 × (6 s + 99 s d'expiration)) : 2 salves de 500 flèches du joueur (Projectile.tirer_joueur, 50 par image, vers le sol, les ennemis et le ciel) ;
##   après VIE_RAMASSABLE (90 s) + VIE_VOL + 5 s, projectiles en scène + groupe armes_plantees ≤ max(10, 2 % de la salve) : tout a expiré.
## accumulation : --accu morts (vagues de 10), --accu lâchers d'objets (Lacher.lacher), --accu casses (Cassable.frapper) ; relevé tous
##   les quarts : la courbe des nœuds doit s'aplatir (dernier quart ≤ avant-dernier + 2 %) hors sacs lâchés (un sac = un objet
##   sauvegardé du joueur : leur nombre est documenté, pas une fuite).
## sorts : 20 ennemis, tous les sorts (raccourcis 1-9 + touches de l'esprit) dans les deux mains en rafale pendant --mesure-s s.
## Pour chaque phase : FPS moyen, 1 % bas, p99 et pire image, ms process / physique, nœuds, orphelins, erreurs.
## Critères d'échec : SCRIPT ERROR > 0, orphelins en hausse après nettoyage (réf. au repos), retours ci-dessus ; en FENÊTRE seulement, perf :
## ennemis50 FPS moyen < 30 ou 1 % bas < 15 → « PERF ECHEC » (compté sauf --sans-perf).

const LT := preload("res://outils/lot_t_commun.gd")

var m: Node3D
var j: CharacterBody3D
var err: LT.CompteurErreurs
var csv: FileAccess
var echecs: Array[String] = []
var rng := RandomNumberGenerator.new()
var centre := Vector3.ZERO
var _dts := PackedFloat32Array()
var _mesure := false
var _prec_us := 0
var _proc := 0.0
var _phys := 0.0
var _t0 := 0
var _vague := 0
var _orph_ref := 0          # orphelins au repos (le jeu en garde hors de l'arbre par conception)
var fenetre := DisplayServer.get_name() != "headless"

func _init() -> void:
	err = LT.CompteurErreurs.new()
	OS.add_logger(err)
	_go.call_deferred()

func _go() -> void:
	rng.seed = 11
	csv = FileAccess.open(LT.arg("csv", "user://stress_charge.csv"), FileAccess.WRITE)
	csv.store_line("scenario,moment,fps_moy,un_pc_bas,p99_ms,pire_ms," + LT.csv_entete())
	LT.ecrire_pid(LT.arg("pid"))
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	_t0 = Time.get_ticks_msec()
	process_frame.connect(_image)
	centre = _clairiere()
	j.global_position = centre
	j.velocity = Vector3.ZERO
	await LT.secondes(self, 15.0)
	var r0 := _ligne("reference", "repos", await _mesurer(5.0))
	_orph_ref = int(r0["orphelins"])
	for sc in LT.arg("scenarios", "ennemis50,ennemis100,projectiles500,accumulation,sorts").split(",", false):
		err.etiquette = sc
		if sc.begins_with("ennemis"):
			await _sc_ennemis(int(sc.substr(7)))
		elif sc.begins_with("projectiles"):
			await _sc_projectiles(int(sc.substr(11)))
		elif sc == "accumulation":
			await _sc_accumulation(int(LT.arg("accu", "200")))
		elif sc == "sorts":
			await _sc_sorts()
		else:
			print("LT scénario inconnu : ", sc)
	print("LT ERREURS ", err.resume())
	for d in err.distincts(12):
		print("LT ERREUR ×%d %s" % [d[0], d[1]])
	for p in err.premiers.slice(0, 8):
		print("LT ERREUR_PREMIERE [%s] pendant « %s » : %s" % [p[0], p[2], p[1]])
	if err.script_err > 0:
		echecs.append("SCRIPT ERROR : %d" % err.script_err)
	csv.close()
	if echecs.is_empty():
		print("LT VERDICT OK")
	else:
		for e in echecs:
			print("LT ECHEC ", e)
		print("LT VERDICT ECHEC (%d critères)" % echecs.size())
	quit(0 if echecs.is_empty() else 1)

func _image() -> void:
	var n := Time.get_ticks_usec()
	var dt := (n - _prec_us) / 1000.0
	_prec_us = n
	if j != null and is_instance_valid(j):
		j.vie = j.vie_max
		j.mana = j.mana_max
		j.vigueur = j.vigueur_max
	if _mesure and dt < 60000.0:
		_dts.append(dt)
		_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

## Mesure pendant `s` secondes (la boucle de jeu tourne ; `pendant` est rappelée à chaque image si fournie).
func _mesurer(s: float, pendant := Callable()) -> Dictionary:
	_dts.clear()
	_proc = 0.0
	_phys = 0.0
	_mesure = true
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(s * 1000.0):
		if pendant.is_valid():
			await pendant.call()
		else:
			await process_frame
	_mesure = false
	var tri := _dts.duplicate()
	tri.sort()
	var n := maxi(tri.size(), 1)
	var somme := 0.0
	for d in tri:
		somme += d
	var bas := 0.0      # 1 % bas : FPS moyen du pire centile d'images
	var k := maxi(1, n / 100)
	for i in range(tri.size() - k, tri.size()):
		bas += tri[i]
	return {"fps_moy": 1000.0 * n / maxf(somme, 0.001), "un_pc_bas": 1000.0 * k / maxf(bas, 0.001),
		"p99_ms": tri[int(n * 0.99)] if tri.size() > 0 else 0.0, "pire_ms": tri[-1] if tri.size() > 0 else 0.0,
		"process_ms": _proc / n, "physique_ms": _phys / n}

func _ligne(sc: String, moment: String, mes: Dictionary) -> Dictionary:
	var r := LT.releve(self, m, err, {"t_s": (Time.get_ticks_msec() - _t0) / 1000.0, "lieu": sc, "action": moment})
	r.merge(mes, true)
	if mes.has("fps_moy"):
		r["fps"] = mes["fps_moy"]
		r["dt_max_ms"] = mes["pire_ms"]
	csv.store_line("%s,%s,%.1f,%.1f,%.1f,%.1f,%s" % [sc, moment, mes.get("fps_moy", 0.0), mes.get("un_pc_bas", 0.0), mes.get("p99_ms", 0.0), mes.get("pire_ms", 0.0), LT.csv_ligne(r)])
	csv.flush()
	print("LT %s %-10s fps %.1f  1%%bas %.1f  p99 %.1f ms  pire %.0f ms  process %.1f  physique %.1f | nœuds %d orph %d obj %d mem %.1f Mo video %.1f Mo appels %d | ennemis %d/%d cadavres %d proj %d plantees %d corps_butin %d | %s" % [sc, moment, mes.get("fps_moy", 0.0), mes.get("un_pc_bas", 0.0), mes.get("p99_ms", 0.0), mes.get("pire_ms", 0.0), mes.get("process_ms", 0.0), mes.get("physique_ms", 0.0), r["noeuds"], r["orphelins"], r["objets"], r["mem_statique_mo"], r["video_mo"], r["appels"], r["ennemis_vivants"], r["ennemis_morts"], r["cadavres_suivis"], r["projectiles"], r["armes_plantees"], r["corps_butin"], err.resume()])
	return r

func _critere(ok: bool, sc: String, texte: String) -> void:
	print("LT CRITERE %s %s : %s" % ["OK   " if ok else "ECHEC", sc, texte])
	if not ok:
		echecs.append(sc + " : " + texte)

func _clairiere() -> Vector3:
	var best: Vector3 = m.depart_joueur
	var bscore := 1e9
	for x in range(-70, -20, 6):
		for z in range(-70, -20, 6):
			var h: float = m.hauteur(x, z)
			var s := absf(m.hauteur(x + 6, z) - h) + absf(m.hauteur(x, z + 6) - h) + absf(m.hauteur(x - 6, z) - h) + absf(m.hauteur(x, z - 6) - h)
			if s < bscore:
				bscore = s
				best = Vector3(x, h, z)
	return best + Vector3(0, 0.15, 0)

func _creer(n: int) -> Array:
	_vague += 1
	var l: Array = []
	for i in n:
		var a := TAU * i / n + rng.randf_range(-0.05, 0.05)
		var d := rng.randf_range(6.0, 6.0 + n * 0.12)
		var p := Vector3(centre.x + cos(a) * d, 0.0, centre.z + sin(a) * d)
		p.y = m.hauteur(p.x, p.z) + 0.1
		var ident := "lt_s%d_%d" % [_vague, i]
		var r := rng.randf()
		var e: Node
		if r < 0.05:
			e = m.creer_ennemi(m.script_ia("mage_nordique"), p, a + PI, {"ident": ident})
		elif r < 0.10:
			e = m.creer_ennemi(m.script_ia("troll_givre"), p, a + PI, {"ident": ident})
		else:
			e = m.creer_draugr(["guerrier", "sbire", "squelette"][i % 3], p, a + PI, false, {"ident": ident})
			e.set_meta("exterieur", true)
		l.append(e)
		if i % 5 == 4:
			await process_frame
	return l

func _tuer(l: Array) -> void:
	var k := 0
	for e in l:
		if is_instance_valid(e) and e.has_method("vivant") and e.vivant():
			e.recevoir_coup(99999.0, j.global_position, true, {})
			k += 1
			if k % 5 == 0:
				await process_frame

func _viser_proche() -> void:
	var best: Node3D = null
	var dmin := 1e9
	for id in m.draugrs:
		var e = m.draugrs[id]
		if is_instance_valid(e) and e is Node3D and e.has_method("vivant") and e.vivant():
			var d := (e as Node3D).global_position.distance_to(j.global_position)
			if d < dmin:
				dmin = d
				best = e
	if best != null:
		var v: Vector3 = best.global_position + Vector3(0, 1.1, 0) - j.camera.global_position
		j.rotation.y = atan2(-v.x, -v.z)
		j.tete.rotation.x = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -1.0, 0.6)

func _clic(appuye: bool, bouton := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = appuye
	Input.parse_input_event(e)

var _k_melee := 0
func _melee() -> void:
	_viser_proche()
	_k_melee += 1
	_clic(_k_melee % 20 < 2)
	_clic(_k_melee % 90 > 75, MOUSE_BUTTON_RIGHT)
	await process_frame

# ------------------------------------------------------------------------------------------------ scénarios

func _sc_ennemis(n: int) -> void:
	var sc := "ennemis%d" % n
	var mes_s := float(LT.arg("mesure-s", "30"))
	var nettoyes: Array[Dictionary] = []
	for passe in 2:
		var l: Array = await _creer(n)
		await LT.secondes(self, 2.0)
		var r := _ligne(sc, "melee_%d" % (passe + 1), await _mesurer(mes_s, _melee))
		_clic(false)
		_clic(false, MOUSE_BUTTON_RIGHT)
		if passe == 0 and fenetre and n == 50 and LT.arg("sans-perf") == "":
			var ok: bool = r["fps"] >= 30.0 and float(r["un_pc_bas"]) >= 15.0
			print("LT %s %s : 50 ennemis FPS moyen %.1f (≥ 30) 1 %% bas %.1f (≥ 15)" % ["PERF OK" if ok else "PERF ECHEC", sc, r["fps"], r["un_pc_bas"]])
			if not ok:
				echecs.append("%s : PERF FPS %.1f / 1 %% bas %.1f" % [sc, r["fps"], r["un_pc_bas"]])
		await _tuer(l)
		await LT.secondes(self, 15.0)
		await LT.images(self, 2)
		nettoyes.append(_ligne(sc, "nettoye_%d" % (passe + 1), await _mesurer(3.0)))
	var a := float(nettoyes[0]["noeuds"])
	var b := float(nettoyes[1]["noeuds"])
	_critere(b <= a * 1.01, sc, "2e nettoyage ≤ 1er + 1 %% de nœuds (%d → %d)" % [int(a), int(b)])
	_critere(LT.orphelins_ok(int(nettoyes[1]["orphelins"]), _orph_ref), sc, "orphelins après nettoyage sans hausse (%d, repos %d)" % [nettoyes[1]["orphelins"], _orph_ref])

var _tires := 0
var _n_tir := 0
var _k_sorts := 0
func _sc_projectiles(n: int) -> void:
	var sc := "projectiles%d" % n
	var cibles: Array = await _creer(10)
	await LT.secondes(self, 1.0)
	var apres: Array[Dictionary] = []
	_n_tir = n
	for salve in 2:
		_tires = 0
		var debut := func() -> void:   # (les lambdas capturent les locales PAR VALEUR : compteur en membre)
			if _tires < _n_tir:
				for k in 50:
					if _tires >= _n_tir:
						break
					var a := rng.randf() * TAU
					var el := rng.randf_range(-0.5, 0.6)
					var dir := Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el)).normalized()
					Projectile.tirer_joueur(m, j.global_position + Vector3(0, 1.5, 0) + dir * 0.8, dir, j, 20.0, rng.randf_range(25.0, 60.0), true)
					_tires += 1
			await process_frame
		_ligne(sc, "salve_%d" % (salve + 1), await _mesurer(6.0, debut))
		# flèches ramassables : durée de vie Projectile.VIE_RAMASSABLE (90 s) par conception → on attend qu'elles aient toutes expiré
		await LT.secondes_physiques(self, Projectile.VIE_RAMASSABLE + Projectile.VIE_VOL + 5.0)   # temps de jeu, pas l'horloge
		apres.append(_ligne(sc, "apres_%d" % (salve + 1), await _mesurer(2.0)))
	await _tuer(cibles)
	var p1 := int(apres[0]["projectiles"]) + int(apres[0]["armes_plantees"])
	var p2 := int(apres[1]["projectiles"]) + int(apres[1]["armes_plantees"])
	var tol := maxi(10, n / 50)
	_critere(p1 <= tol and p2 <= tol, sc, "projectiles + armes plantées expirés après VIE_RAMASSABLE + 9 s (salve 1 : %d, salve 2 : %d ; tolérance %d)" % [p1, p2, tol])
	_critere(LT.orphelins_ok(int(apres[1]["orphelins"]), _orph_ref), sc, "orphelins sans hausse (%d, repos %d)" % [apres[1]["orphelins"], _orph_ref])

func _sc_accumulation(n: int) -> void:
	var sc := "accumulation"
	var quarts: Array[Dictionary] = []
	var morts := 0
	var lachers := 0
	var casses := 0
	var cassables: Array = get_nodes_in_group("cassables").filter(func(c): return is_instance_valid(c) and c.has_method("frapper"))
	print("LT %s : %d morts, %d lâchers, %d casses visés (%d cassables dans le monde)" % [sc, n, n, n, cassables.size()])
	var q := maxi(1, n / 4)
	while morts < n or lachers < n:
		if morts < n:
			var l: Array = await _creer(mini(10, n - morts))
			await LT.images(self, 10)
			await _tuer(l)
			morts += l.size()
		for k in 10:
			if lachers < n:
				if j.inventaire.nombre("potion_soin") < 1:
					j.inventaire.ajouter("potion_soin", 20)
				j.rotation.y = rng.randf() * TAU
				Lacher.lacher(j, m.hud, "potion_soin", 1)
				lachers += 1
				await process_frame
		for k in 10:
			if casses < n and casses < cassables.size():
				var c = cassables[casses]
				if is_instance_valid(c) and not c.est_casse():
					c.frapper(true, (c as Node3D).global_position + Vector3(1, 1, 0))
				casses += 1
				await process_frame
		await LT.secondes(self, 2.0)
		if quarts.size() < 4 and (morts >= q * (quarts.size() + 1) or (morts >= n and lachers >= n)):
			await LT.secondes(self, 8.0)
			quarts.append(_ligne(sc, "quart_%d" % (quarts.size() + 1), await _mesurer(3.0)))
	if quarts.size() >= 3:
		var a := float(quarts[-2]["noeuds"]) - float(quarts[-2]["corps_butin"]) * 6.0
		var b := float(quarts[-1]["noeuds"]) - float(quarts[-1]["corps_butin"]) * 6.0
		print("LT DOC %s : sacs/corps fouillables %d → %d (sacs lâchés par le joueur : sauvegardés, attendus) ; cadavres suivis %d ; casses faites %d" % [sc, quarts[0]["corps_butin"], quarts[-1]["corps_butin"], quarts[-1]["cadavres_suivis"], casses])
		_critere(b <= a * 1.02, sc, "nœuds (hors ~6 par sac) : dernier quart ≤ avant-dernier + 2 %% (%d → %d)" % [int(a), int(b)])
		_critere(LT.orphelins_ok(int(quarts[-1]["orphelins"]), _orph_ref), sc, "orphelins sans hausse (%d, repos %d)" % [quarts[-1]["orphelins"], _orph_ref])
	else:
		print("LT CRITERE (non évalué) %s : %d quarts relevés" % [sc, quarts.size()])

func _sc_sorts() -> void:
	var sc := "sorts"
	var l: Array = await _creer(20)
	var magie: Node = j.mains.magie
	var touches := ["telekinesie", "repulsion", "levitation", "attraction", "rayon_noir", "arret_temps"]
	_k_sorts = 0
	var rafale := func() -> void:
		_k_sorts += 1
		var k := _k_sorts
		_viser_proche()
		if magie != null and k % 20 == 0:
			magie.relacher("gauche")
			magie.relacher("droite")
			magie.raccourci((k / 20) % 9)
			magie.appuyer("gauche")
			magie.appuyer("droite")
		if k % 97 == 0:
			var e := InputEventAction.new()
			e.action = touches[(k / 97) % touches.size()]
			e.pressed = true
			Input.parse_input_event(e)
			await process_frame
			e = e.duplicate()
			e.pressed = false
			Input.parse_input_event(e)
		await process_frame
	_ligne(sc, "rafale", await _mesurer(float(LT.arg("mesure-s", "30")), rafale))
	if magie != null:
		magie.relacher("gauche")
		magie.relacher("droite")
	await _tuer(l)
	await LT.secondes(self, 15.0)
	var r := _ligne(sc, "nettoye", await _mesurer(3.0))
	_critere(LT.orphelins_ok(int(r["orphelins"]), _orph_ref), sc, "orphelins sans hausse (%d, repos %d)" % [r["orphelins"], _orph_ref])
	_critere(Engine.time_scale > 0.99, sc, "time_scale revenu à 1 (%.2f)" % Engine.time_scale)
