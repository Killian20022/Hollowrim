extends SceneTree
## LOT T — AUDIT MÉMOIRE PAR CYCLES (protocole C §5.1 et §5.2 de technical_audit/brouillons/C_memoire_gpu.md).
##   godot [--headless] --path . --script res://outils/audit_memoire_cycles.gd -- --nouvelle --test-butin
##         [--phases=combat,crypte,grotte,interieurs] [--cycles-combat=12] [--cycles-lieux=50] [--n=50] [--variante=A|B]
##         [--combat-s=20] [--sejour=10] [--csv=C:/…/cycles.csv] [--orphelins-detail]
## Fenêtre hors écran (godot_slot.sh) pour la VRAM réelle ; --headless pour la RAM (MEMORY_STATIC) et les nœuds seuls.
##
## combat (×12 : 2 de chauffe + 10 mesurés) : N ennemis (draugrs guerrier/sbire/squelette, ~10 % mages et trolls à IA propre) en
##   anneau autour du joueur dans une clairière, réveillés ; --combat-s s de combat (sorts 1 à 9 en rotation dans les deux mains,
##   coups d'épée, joueur soigné à chaque image) ; mort de tous par recevoir_coup ; variante A : tous les corps fouillés (fenêtre de
##   butin vidée par tout_prendre) ; variante B (défaut) : aucun corps fouillé (C-02) ; 10 s d'attente, puis 3 s + 2 images, relevé.
## crypte / grotte (×50) : vrais passages tertre._passer / grotte_acces._passer (fondu compris), --sejour s dedans et dehors.
## interieurs (×50) : téléportation dans un bâtiment (construction immédiate) puis à > 60 m (libération étalée attendue).
## Critères (C §5.1 / 5.2) affichés « LT CRITERE … OK|ECHEC » puis « LT VERDICT OK|ECHEC » (code 0 / 1 ; 3 = monde non prêt) :
##   orphelins de fin de cycle > fin de chauffe + max(5, 1 %) ; nœuds de fin de cycle k > fin du dernier cycle de chauffe + 1 % ;
##   mémoire statique de fin > chauffe + 3 % ou pente > 0,3 %/cycle ; vidéo > +2 % ; Palette.materiaux qui augmente après la chauffe ;
##   particules / sons 3D / lumières en hausse après la chauffe (> max(2, 2 %)) ; intérieurs : ressources stables ± 0,5 % ;
##   images > 100 ms aux libérations (compte). Référence = fin du dernier cycle de chauffe (le relevé « avant » tombe pendant la mise
##   en place). Les critères de pente / borne demandent ≥ 4 cycles après la chauffe, sinon « non évalué ».
## Variante B : la pente des nœuds est DOCUMENTÉE (cadavres plafonnés attendus) ; échec seulement si aucune borne n'apparaît
## (les 4 derniers cycles en hausse stricte).

const LT := preload("res://outils/lot_t_commun.gd")

var m: Node3D
var j: CharacterBody3D
var err: LT.CompteurErreurs
var csv: FileAccess
var echecs: Array[String] = []
var _phase := ""
var _cycle := 0
var _prec_us := 0
var _longues := 0           # images > 100 ms pendant la phase
var _pire := 0.0
var _t0 := 0
var rng := RandomNumberGenerator.new()

func _init() -> void:
	err = LT.CompteurErreurs.new()
	OS.add_logger(err)
	_go.call_deferred()

func _go() -> void:
	rng.seed = 7
	csv = FileAccess.open(LT.arg("csv", "user://audit_memoire_cycles.csv"), FileAccess.WRITE)
	csv.store_line("phase,cycle,moment," + LT.csv_entete())
	LT.ecrire_pid(LT.arg("pid"))
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	_t0 = Time.get_ticks_msec()
	process_frame.connect(_image)
	await LT.secondes(self, 15.0)
	for ph in LT.arg("phases", "combat,crypte,grotte,interieurs").split(",", false):
		_phase = ph
		_longues = 0
		_pire = 0.0
		err.etiquette = ph
		match ph:
			"combat": await _phase_combat()
			"crypte": await _phase_lieu("crypte")
			"grotte": await _phase_lieu("grotte")
			"interieurs": await _phase_interieurs()
			_: print("LT phase inconnue : ", ph)
	print("LT ERREURS ", err.resume())
	for d in err.distincts(12):
		print("LT ERREUR ×%d %s" % [d[0], d[1]])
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
	if dt < 60000.0 and dt > 100.0:
		_longues += 1
	_pire = maxf(_pire, dt if dt < 60000.0 else 0.0)
	j.vie = j.vie_max       # le joueur ne meurt pas pendant l'audit (la mort est couverte par la session longue)

func _releve(moment: String) -> Dictionary:
	var r := LT.releve(self, m, err, {"t_s": (Time.get_ticks_msec() - _t0) / 1000.0, "lieu": _phase, "action": moment, "dt_max_ms": _pire})
	csv.store_line("%s,%d,%s,%s" % [_phase, _cycle, moment, LT.csv_ligne(r)])
	csv.flush()
	return r

func _stabiliser() -> void:
	await LT.secondes(self, 3.0)
	await LT.images(self, 2)
	if LT.arg("orphelins-detail") != "" and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) > 0:
		Node.print_orphan_nodes()

# ------------------------------------------------------------------------------------------------ combat

func _clairiere() -> Vector3:
	# près du départ, côté opposé au village : sol plat recherché sur une petite grille (pente < 0,15)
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

func _phase_combat() -> void:
	var n_cycles := int(LT.arg("cycles-combat", "12"))
	var n := int(LT.arg("n", "50"))
	var variante := LT.arg("variante", "B")
	var combat_s := float(LT.arg("combat-s", "20"))
	var centre := _clairiere()
	j.global_position = centre
	j.velocity = Vector3.ZERO
	await LT.secondes(self, 3.0)
	await _stabiliser()
	var avant := _releve("avant")
	var fins: Array[Dictionary] = []
	print("LT COMBAT %d cycles × %d ennemis, variante %s, centre %s" % [n_cycles, n, variante, centre])
	for c in n_cycles:
		_cycle = c + 1
		var morts_avant: int = m.draugrs.size()
		for i in n:
			var a := TAU * i / n + rng.randf_range(-0.05, 0.05)
			var d := rng.randf_range(7.0, 14.0)
			var p := Vector3(centre.x + cos(a) * d, 0.0, centre.z + sin(a) * d)
			p.y = m.hauteur(p.x, p.z) + 0.1
			var ident := "lt_c%d_%d" % [_cycle, i]
			var r := rng.randf()
			if r < 0.05:
				m.creer_ennemi(m.script_ia("mage_nordique"), p, a + PI, {"ident": ident})
			elif r < 0.10:
				m.creer_ennemi(m.script_ia("troll_givre"), p, a + PI, {"ident": ident})
			else:
				var e: Node = m.creer_draugr(["guerrier", "sbire", "squelette"][i % 3], p, a + PI, false, {"ident": ident})
				e.set_meta("exterieur", true)
			if i % 5 == 4:
				await process_frame
		var pic := _releve("plein")
		await _combat(combat_s)
		var tues := 0
		for id in m.draugrs.keys():
			var e = m.draugrs[id]
			if String(id).begins_with("lt_c%d_" % _cycle) and is_instance_valid(e) and e.has_method("vivant") and e.vivant():
				e.recevoir_coup(99999.0, j.global_position, true, {})
				tues += 1
				if tues % 5 == 0:
					await process_frame
		await LT.secondes(self, 2.0)
		if variante == "A":
			await _fouiller_tout()
		await LT.secondes(self, 10.0)
		await _stabiliser()
		var r := _releve("fin")
		fins.append(r)
		print("LT CYCLE combat %d : plein %d nœuds → fin %d nœuds  orph %d  obj %d  res %d  mem %.1f Mo  video %.1f Mo  cadavres %d  corps_butin %d  registre %d (+%d)  particules %d  sons3d %d  lumieres %d  pire image %.0f ms" % [_cycle, pic["noeuds"], r["noeuds"], r["orphelins"], r["objets"], r["ressources"], r["mem_statique_mo"], r["video_mo"], r["cadavres_suivis"], r["corps_butin"], r["registre_draugrs"], m.draugrs.size() - morts_avant, r["particules"], r["sons3d"], r["lumieres"], _pire])
		_pire = 0.0
	_criteres("combat", avant, fins, 2, variante == "B")

func _combat(secondes: float) -> void:
	var magie: Node = j.mains.magie
	var t := Time.get_ticks_msec()
	var rac := 0
	var t_sort := 0
	while Time.get_ticks_msec() - t < int(secondes * 1000.0):
		j.mana = j.mana_max
		var cible: Node3D = null
		var dmin := 1e9
		for id in m.draugrs:
			var e = m.draugrs[id]
			if is_instance_valid(e) and e is Node3D and e.has_method("vivant") and e.vivant():
				var d := (e as Node3D).global_position.distance_to(j.global_position)
				if d < dmin:
					dmin = d
					cible = e
		if cible != null:
			var v: Vector3 = cible.global_position + Vector3(0, 1.1, 0) - j.camera.global_position
			j.rotation.y = atan2(-v.x, -v.z)
			j.tete.rotation.x = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -1.0, 0.6)
		if magie != null and Time.get_ticks_msec() - t_sort > 2500:
			t_sort = Time.get_ticks_msec()
			magie.relacher("gauche")
			magie.relacher("droite")
			rac = (rac + 1) % 9
			magie.raccourci(rac)
			magie.appuyer("gauche")
			magie.appuyer("droite")
		await process_frame
	if magie != null:
		magie.relacher("gauche")
		magie.relacher("droite")

func _fouiller_tout() -> void:
	for b in get_nodes_in_group("corps_butin"):
		if not is_instance_valid(b) or not b.has_method("fouiller"):
			continue
		j.global_position = (b as Node3D).global_position + Vector3(1.0, 0.2, 0)
		if b.fouiller():
			await LT.images(self, 2)
			var f := FenetreButin.trouver(m)
			if f != null:
				f.tout_prendre()
				await LT.images(self, 2)
				if f.ouvert:
					f.fermer()
			await LT.images(self, 1)
	for k in 6:
		if not paused:
			break
		for appuye in [true, false]:
			var e := InputEventKey.new()
			e.keycode = KEY_ESCAPE
			e.physical_keycode = KEY_ESCAPE
			e.pressed = appuye
			Input.parse_input_event(e)
			await LT.images(self, 3)
	paused = false

# ------------------------------------------------------------------------------------------------ crypte / grotte / intérieurs

func _phase_lieu(nom: String) -> void:
	var acces: Node3D = m.tertre if nom == "crypte" else m.grotte_acces
	var n_cycles := int(LT.arg("cycles-lieux", "50"))
	var sejour := float(LT.arg("sejour", "10"))
	j.global_position = acces.porte_dehors + Vector3(0, 0.2, 0)
	await LT.secondes(self, sejour)
	await _stabiliser()
	var avant := _releve("avant")
	var fins: Array[Dictionary] = []
	var longues_dedans := 0
	for c in n_cycles:
		_cycle = c + 1
		_longues = 0
		acces._passer(true)
		var t := Time.get_ticks_msec()
		while not acces.dedans and Time.get_ticks_msec() - t < 60000:
			await process_frame
		if not acces.dedans:
			echecs.append("%s : entrée impossible au cycle %d" % [nom, _cycle])
			return
		if nom == "grotte":
			m._sous_terre(true)
		await LT.secondes(self, sejour)
		var dedans := _releve("dedans")
		acces._passer(false)
		t = Time.get_ticks_msec()
		while acces.dedans and Time.get_ticks_msec() - t < 20000:
			await process_frame
		await LT.secondes(self, sejour)
		await _stabiliser()
		var r := _releve("fin")
		fins.append(r)
		longues_dedans += _longues
		if _cycle <= 3 or _cycle % 10 == 0 or _cycle == n_cycles:
			print("LT CYCLE %s %d : dedans %d nœuds → dehors %d  orph %d  obj %d  res %d  mem %.1f Mo  video %.1f Mo  images>100ms %d  pire %.0f ms" % [nom, _cycle, dedans["noeuds"], r["noeuds"], r["orphelins"], r["objets"], r["ressources"], r["mem_statique_mo"], r["video_mo"], _longues, _pire])
		_pire = 0.0
	print("LT %s images > 100 ms sur %d cycles : %d" % [nom, n_cycles, longues_dedans])
	_criteres(nom, avant, fins, 5, false)

func _phase_interieurs() -> void:
	var lst: Array = (m.village.interieurs if m.get("village") != null else []).duplicate()
	# les intérieurs PARESSEUX d'abord (BatimentsOuverts) : ce sont ceux dont la construction / libération est testée
	lst.sort_custom(func(a, b) -> bool: return bool(a.get("paresseux")) and not bool(b.get("paresseux")))
	if lst.is_empty():
		echecs.append("interieurs : aucun bâtiment")
		return
	var n_cycles := int(LT.arg("cycles-lieux", "50"))
	var sejour := float(LT.arg("sejour", "10"))
	var loin := Vector3(-70.0, 0.0, -70.0)
	loin.y = m.hauteur(loin.x, loin.z) + 0.15
	j.global_position = loin
	await LT.secondes(self, sejour)
	await _stabiliser()
	var avant := _releve("avant")
	var fins: Array[Dictionary] = []
	var longues := 0
	for c in n_cycles:
		_cycle = c + 1
		_longues = 0
		var ib: Node3D = lst[c % lst.size()]
		j.global_position = ib.to_global(Vector3(0.0, float(ib.get("sol_y")) + 0.05, 0.6))
		j.velocity = Vector3.ZERO
		await LT.secondes(self, sejour)
		var dedans := _releve("dedans:" + String(ib.get("id")))
		j.global_position = loin
		j.velocity = Vector3.ZERO
		var t := Time.get_ticks_msec()
		while (bool(ib.get("construit")) or bool(ib.get("en_cours"))) and bool(ib.get("paresseux")) and Time.get_ticks_msec() - t < 30000:
			await process_frame
		await LT.secondes(self, sejour)
		await _stabiliser()
		var r := _releve("fin")
		fins.append(r)
		longues += _longues
		if _cycle <= 3 or _cycle % 10 == 0 or _cycle == n_cycles:
			print("LT CYCLE interieurs %d (%s, paresseux=%s construit=%s) : dedans %d nœuds → loin %d  orph %d  obj %d  res %d  mem %.1f Mo  images>100ms %d  pire %.0f ms" % [_cycle, ib.get("id"), ib.get("paresseux"), ib.get("construit"), dedans["noeuds"], r["noeuds"], r["orphelins"], r["objets"], r["ressources"], r["mem_statique_mo"], _longues, _pire])
		_pire = 0.0
	print("LT interieurs images > 100 ms sur %d cycles : %d (critère C §5.2 : aucune à la libération)" % [n_cycles, longues])
	if longues > 0 and DisplayServer.get_name() != "headless":
		echecs.append("interieurs : %d images > 100 ms" % longues)
	elif longues > 0:
		print("LT DOC interieurs : images > 100 ms non jugées en --headless (machine partagée, pas de rendu) — critère évalué en fenêtre")
	_criteres("interieurs", avant, fins, 5, false)
	if fins.size() > 5:
		var r0 := float(fins[4]["ressources"])
		var rmax := 0.0
		for k in range(5, fins.size()):
			rmax = maxf(rmax, absf(float(fins[k]["ressources"]) - r0) / maxf(r0, 1.0))
		_critere(rmax <= 0.005, "interieurs", "ressources stables ± 0,5 %% (écart max %.2f %%)" % (rmax * 100.0))

# ------------------------------------------------------------------------------------------------ critères

func _critere(ok: bool, phase: String, texte: String) -> void:
	print("LT CRITERE %s %s : %s" % ["OK   " if ok else "ECHEC", phase, texte])
	if not ok:
		echecs.append(phase + " : " + texte)

func _criteres(phase: String, avant: Dictionary, fins: Array[Dictionary], chauffe: int, documenter_noeuds: bool) -> void:
	if fins.size() <= chauffe:
		print("LT CRITERE (non évalué) %s : %d cycles ≤ chauffe %d — mesure indicative seulement" % [phase, fins.size(), chauffe])
		return
	var ref: Dictionary = fins[chauffe - 1]
	var orph := 0
	var n_max := 0.0
	for k in range(chauffe, fins.size()):
		orph = maxi(orph, int(fins[k]["orphelins"]))
		n_max = maxf(n_max, float(fins[k]["noeuds"]))
	# référence = fin du dernier cycle de chauffe (le relevé « avant » tombe pendant la mise en place : orphelins transitoires)
	_critere(LT.orphelins_ok(orph, int(ref["orphelins"])), phase, "orphelins en fin de cycle sans hausse : max %d, fin de chauffe %d (avant la phase %d)" % [orph, ref["orphelins"], avant["orphelins"]])
	var seuil_n := float(ref["noeuds"]) * 1.01
	if documenter_noeuds:
		var hausse := fins.size() >= chauffe + 4
		for k in range(fins.size() - 3, fins.size()):
			if k <= 0 or float(fins[k]["noeuds"]) <= float(fins[k - 1]["noeuds"]):
				hausse = false
		print("LT DOC %s nœuds : chauffe %d, max %d, fin %d (+%.1f %%), pente %+.0f nœuds/cycle" % [phase, ref["noeuds"], n_max, fins[-1]["noeuds"], (float(fins[-1]["noeuds"]) / maxf(float(ref["noeuds"]), 1.0) - 1.0) * 100.0, _pente_cycles(fins, chauffe, "noeuds")])
		if fins.size() >= chauffe + 4:
			_critere(not hausse, phase, "une borne apparaît (pas de hausse stricte sur les 4 derniers cycles)")
		else:
			print("LT CRITERE (non évalué) %s : borne des nœuds — il faut ≥ 4 cycles après la chauffe (%d)" % [phase, fins.size() - chauffe])
	else:
		_critere(n_max <= seuil_n, phase, "nœuds de fin ≤ chauffe + 1 %% (chauffe %d, max %d)" % [ref["noeuds"], n_max])
	var mem0 := float(ref["mem_statique_mo"])
	if mem0 > 0.0:
		var p := _pente_cycles(fins, chauffe, "mem_statique_mo") / mem0 * 100.0
		_critere(float(fins[-1]["mem_statique_mo"]) <= mem0 * 1.03 and p <= 0.3, phase, "mémoire statique fin ≤ chauffe + 3 %% et pente ≤ 0,3 %%/cycle (%.1f → %.1f Mo, %+.2f %%/cycle)" % [mem0, fins[-1]["mem_statique_mo"], p])
	else:
		print("LT CRITERE (non mesuré) %s : MEMORY_STATIC = 0 (exe release) — voir ram.csv du lanceur" % phase)
	var v0 := float(ref["video_mo"])
	if v0 > 0.0:
		_critere(float(fins[-1]["video_mo"]) <= v0 * 1.02, phase, "vidéo ≤ chauffe + 2 %% (%.1f → %.1f Mo)" % [v0, fins[-1]["video_mo"]])
	else:
		print("LT CRITERE (non mesuré) %s : VIDEO = 0 (--headless) — relancer en fenêtre pour la VRAM" % phase)
	_critere(int(fins[-1]["materiaux_palette"]) <= int(ref["materiaux_palette"]), phase, "Palette.materiaux n'augmente pas après la chauffe (%d → %d)" % [ref["materiaux_palette"], fins[-1]["materiaux_palette"]])
	for cle in ["particules", "sons3d", "lumieres"]:   # vs fin de chauffe (variante B : les corps restent, avec leurs effets) ; tolérance max(2, 2 %)
		var r0 := int(ref[cle])
		_critere(int(fins[-1][cle]) <= r0 + maxi(2, r0 / 50), phase, "%s sans hausse après la chauffe (%d → %d ; avant la phase %d)" % [cle, r0, fins[-1][cle], avant[cle]])
	var o0 := float(ref["objets"])
	print("LT DOC %s objets %d → %d (%+.2f %%), ressources %d → %d, registre draugrs %d → %d" % [phase, ref["objets"], fins[-1]["objets"], (float(fins[-1]["objets"]) / maxf(o0, 1.0) - 1.0) * 100.0, ref["ressources"], fins[-1]["ressources"], ref["registre_draugrs"], fins[-1]["registre_draugrs"]])

func _pente_cycles(fins: Array[Dictionary], depuis: int, cle: String) -> float:
	var xs: Array = []
	var ys: Array = []
	for k in range(maxi(depuis - 1, 0), fins.size()):   # depuis la fin de chauffe incluse
		xs.append(float(k) * 60.0)     # pente() rend « par minute » : x = cycle × 60 donne « par cycle »
		ys.append(float(fins[k][cle]))
	return LT.pente(xs, ys)
