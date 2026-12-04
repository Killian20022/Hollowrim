extends SceneTree
## AUDIT lot E5 (2026-12-04) : sonde des SACCADES CPU (images > 250 ms de la session 8 h s8h_521dc198). Ne modifie rien du jeu.
##   godot --headless --max-fps 60 --path . --script res://technical_audit/outils/sonde_saccades.gd -- --nouvelle --test-butin
##         --config-joueur --env-maison --critters --meteo=auto [--passes=2] [--seg=menus,pnj,combat,...]
## Monde bâti comme la session longue (outils/lot_t_commun.gd construire_monde), puis les actions du bot de la session, une par une,
## par les mêmes chemins (entrées simulées, API publique du monde), en DEUX passages : le 1er montre le coût « première fois »
## (chargements paresseux), le 2e le coût courant. Pour chaque étape : « SEG <passe> <segment> <étape> max=<ms> appel=<ms> >50=<n> »
## (max = pire image dans la fenêtre de l'étape ; appel = durée de l'appel synchrone quand l'étape en fait un).
## Chaque image > 50 ms imprime « LONGUE <ms> <segment>/<étape> proc=<ms> phys=<ms> obj+<n> nds+<n> ».
const LT := preload("res://outils/lot_t_commun.gd")

var m: Node3D
var j: CharacterBody3D
var rng := RandomNumberGenerator.new()
var _prec := 0
var _etape := ""
var _max := 0.0
var _n50 := 0
var _obj := 0
var _nds := 0
var passe := 1
var resultats: Array = []

func _init() -> void:
	_go.call_deferred()

var _t_pret := 0
var _ajouts: Array = []   # nœuds entrés dans l'arbre depuis l'image précédente (--ajouts : imprimés si l'image dépasse 300 ms)

func _ajout(n: Node) -> void:
	if _ajouts.size() < 40:
		_ajouts.append("%s(%s)<%s" % [n.name, n.get_class(), n.get_parent().name if n.get_parent() != null else "-"])

func _image() -> void:
	var n := Time.get_ticks_usec()
	var dt := (n - _prec) / 1000.0
	_prec = n
	var o := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var d := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if _etape != "":
		_max = maxf(_max, dt)
		if dt > 50.0:
			_n50 += 1
			print("LONGUE %.0f %s proc=%.1f phys=%.1f obj%+d nds%+d t=%.1f" % [dt, _etape, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, o - _obj, d - _nds, (n - _t_pret) / 1e6])
	if dt > 300.0 and not _ajouts.is_empty():
		print("AJOUTS %.0f ms : %s" % [dt, ", ".join(_ajouts)])
	_ajouts.clear()
	_obj = o
	_nds = d

func _debut(nom: String) -> void:
	await process_frame
	_etape = nom
	_max = 0.0
	_n50 = 0

func _fin(appel_ms := -1.0) -> void:
	print("SEG %d %s max=%.1f appel=%s >50=%d" % [passe, _etape, _max, ("%.1f" % appel_ms) if appel_ms >= 0.0 else "-", _n50])
	resultats.append([passe, _etape, _max, appel_ms])
	_etape = ""

func _touche(code: Key, appuye: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = appuye
	Input.parse_input_event(e)

func _taper(code: Key) -> void:
	_touche(code, true)
	await LT.images(self, 2)
	_touche(code, false)
	await process_frame

func _action_ev(nom: String, appuye: bool) -> void:
	if not InputMap.has_action(nom):
		return
	var e := InputEventAction.new()
	e.action = nom
	e.pressed = appuye
	e.strength = 1.0 if appuye else 0.0
	Input.parse_input_event(e)

func _fermer() -> void:
	for k in 8:
		if not paused and not (is_instance_valid(j) and j.en_dialogue):
			break
		await _taper(KEY_ESCAPE)
		await LT.images(self, 6)

func _sol(x: float, z: float) -> Vector3:
	return Vector3(x, m.hauteur(x, z) + 0.15, z)

func _go() -> void:
	rng.seed = 4
	var segs := LT.arg("seg", "menus,pnj,combat,sorts,telekinesie,interieur,crypte,grotte,sauvegarde,mort").split(",", false)
	var passes := int(LT.arg("passes", "2"))
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	_prec = Time.get_ticks_usec()
	_t_pret = _prec
	process_frame.connect(_image)
	if OS.get_cmdline_user_args().has("--ajouts"):
		node_added.connect(_ajout)
	if not OS.get_cmdline_user_args().has("--sans-espion"):
		_espionner_compagnon()
	await _debut("attente")   # images longues de l'attente (sans action) après le chargement, t = s depuis monde prêt
	await LT.secondes(self, float(LT.arg("attente", "15")))
	await _fin()
	for p in passes:
		passe = p + 1
		for s in segs:
			await call("_s_" + s)
			await _fermer()
			await LT.secondes(self, 1.0)
	print("SONDE FIN")
	quit(0)

func _s_menus() -> void:
	for k in [KEY_TAB, KEY_I, KEY_K, KEY_J, KEY_M, KEY_T, KEY_E]:
		await _debut("menus/" + OS.get_keycode_string(k))
		await _taper(k)
		await LT.images(self, 20)
		await _fermer()
		await LT.images(self, 10)
		await _fin()

func _s_pnj() -> void:
	var pnj: Array = get_nodes_in_group("villageois").filter(func(v): return is_instance_valid(v) and (v as Node3D).is_inside_tree() and (v as Node3D).visible)
	for i in mini(3, pnj.size()):
		var v: Node3D = pnj[i]
		await _debut("pnj/teleport%d" % i)
		var face := v.global_basis.z
		face.y = 0.0
		j.global_position = v.global_position + face.normalized() * 1.4 + Vector3(0, 0.15, 0)
		j.velocity = Vector3.ZERO
		await LT.images(self, 20)
		await _fin()
		var vv: Vector3 = v.global_position + Vector3(0, 1.5, 0) - j.camera.global_position
		j.rotation.y = atan2(-vv.x, -vv.z)
		await _debut("pnj/E%d" % i)
		await _taper(KEY_E)
		await LT.images(self, 30)
		await _taper(KEY_1)
		await LT.images(self, 20)
		await _fermer()
		await _fin()

func _s_combat() -> void:
	j.global_position = _sol(20.0, 20.0)
	j.velocity = Vector3.ZERO
	await LT.images(self, 30)
	var crees: Array = []
	var types := ["guerrier", "sbire", "mage", "troll"]
	for i in types.size():
		var a := TAU * i / 4.0
		var p := _sol(j.global_position.x + cos(a) * 8.0, j.global_position.z + sin(a) * 8.0)
		await _debut("combat/creer_" + types[i])
		var t := Time.get_ticks_usec()
		var e: Node
		var ident := "e5_%d_%d" % [passe, i]
		if types[i] == "mage":
			e = m.creer_ennemi(m.script_ia("mage_nordique"), p, a + PI, {"ident": ident})
		elif types[i] == "troll":
			e = m.creer_ennemi(m.script_ia("troll_givre"), p, a + PI, {"ident": ident})
		else:
			e = m.creer_draugr(types[i], p, a + PI, false, {"ident": ident})
			e.set_meta("exterieur", true)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		await LT.images(self, 15)
		await _fin(ms)
		crees.append(e)
	await LT.secondes(self, 2.0)
	for i in crees.size():
		var e = crees[i]
		if not is_instance_valid(e) or not e.has_method("recevoir_coup"):
			continue
		await _debut("combat/tuer_" + types[i])
		var t := Time.get_ticks_usec()
		e.recevoir_coup(99999.0, j.global_position, true, {})
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		await LT.images(self, 40)
		await _fin(ms)

func _s_sorts() -> void:
	var magie: Node = j.mains.magie
	if magie == null:
		return
	for r in 10:
		await _debut("sorts/raccourci%d" % r)
		magie.raccourci(r)
		magie.appuyer("gauche")
		await LT.images(self, 25)
		magie.relacher("gauche")
		await LT.images(self, 40)
		await _fin()
	for nom in ["telekinesie", "repulsion", "levitation", "attraction", "rayon_noir", "arret_temps"]:
		await _debut("sorts/" + nom)
		_action_ev(nom, true)
		await LT.images(self, 15)
		_action_ev(nom, false)
		await LT.images(self, 40)
		await _fin()
	await LT.secondes(self, 3.0)

func _s_telekinesie() -> void:
	var objs := get_nodes_in_group("telekinesable").filter(func(o): return is_instance_valid(o) and (o as Node3D).is_inside_tree())
	if objs.is_empty():
		return
	var o: Node3D = objs[0]
	await _debut("telekinesie/saisir_lancer")
	j.global_position = _sol(o.global_position.x + 2.5, o.global_position.z)
	await LT.images(self, 5)
	_action_ev("telekinesie", true)
	await LT.images(self, 2)
	_action_ev("telekinesie", false)
	await LT.images(self, 5)
	_action_ev("main_gauche", true)
	await LT.images(self, 40)
	_action_ev("main_gauche", false)
	await LT.images(self, 30)
	_action_ev("telekinesie", true)
	await LT.images(self, 2)
	_action_ev("telekinesie", false)
	await LT.images(self, 10)
	await _fin()

func _s_interieur() -> void:
	if m.get("village") == null:
		return
	for ib in m.village.interieurs:
		await _debut("interieur/entrer_" + String(ib.get("id")))
		j.global_position = ib.to_global(Vector3(0.0, float(ib.get("sol_y")) + 0.05, 0.6))
		j.velocity = Vector3.ZERO
		await LT.images(self, 30)
		await _fin()
		await _debut("interieur/sortir_" + String(ib.get("id")))
		j.global_position = _sol(-70.0, -70.0)
		j.velocity = Vector3.ZERO
		await LT.secondes(self, 1.5)
		await _fin()

func _donjon(acces: Node3D, nom: String) -> void:
	if acces == null:
		return
	await _debut(nom + "/entrer")
	j.global_position = acces.porte_dehors + Vector3(0, 0.2, 0)
	j.rotation.y = acces.orientation + PI
	j.velocity = Vector3.ZERO
	await LT.images(self, 5)
	acces._passer(true)
	var t := Time.get_ticks_msec()
	while not acces.dedans and Time.get_ticks_msec() - t < 30000:
		await process_frame
	await LT.secondes(self, 1.5)
	await _fin()
	await _debut(nom + "/explorer")
	_action_ev("avant", true)
	await LT.secondes(self, 4.0)
	_action_ev("avant", false)
	await _fin()
	await _debut(nom + "/sortir")
	acces._passer(false)
	t = Time.get_ticks_msec()
	while acces.dedans and Time.get_ticks_msec() - t < 8000:
		await process_frame
	await LT.secondes(self, 1.2)
	await _fin()

func _s_crypte() -> void:
	await _donjon(m.tertre, "crypte")

func _s_grotte() -> void:
	await _donjon(m.grotte_acces, "grotte")

func _s_sauvegarde() -> void:
	await _debut("sauvegarde/rapide")
	_action_ev("sauvegarde_rapide", true)
	await LT.images(self, 2)
	_action_ev("sauvegarde_rapide", false)
	await LT.secondes(self, 1.0)
	await _fin()
	await _debut("sauvegarde/auto")
	var t := Time.get_ticks_usec()
	m.autosauvegarder(true)
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	await LT.secondes(self, 1.0)
	await _fin(ms)
	await _debut("sauvegarde/sauvegarder")
	t = Time.get_ticks_usec()
	m.sauvegarder()
	ms = (Time.get_ticks_usec() - t) / 1000.0
	await LT.secondes(self, 1.0)
	await _fin(ms)

func _s_mort() -> void:
	j.global_position = _sol(20.0, 20.0)
	await LT.images(self, 10)
	await _debut("mort/mourir")
	var t := Time.get_ticks_usec()
	j.recevoir_coup(j.vie + 500.0, j.global_position + Vector3(1, 0, 0), {})
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	var t2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t2 < 20000:
		await process_frame
		if not j.mort and Time.get_ticks_msec() - t2 > 2000:
			break
	await LT.secondes(self, 1.0)
	await _fin(ms)

## Détail du 1er affichage du menu du personnage (Tab / I / K / J / M), étape par étape (chronos Time.get_ticks_usec), dans un
## processus neuf (--seg=menus_detail --passes=1) : chaque onglet ouvert pour la 1re fois et la pire image des 15 qui suivent
## (l'onglet Carte bâtissait sa maquette dans son _process). A/B lot E5 : --sans-opti-menu = avant ; --prep-sonde (avec
## --sans-opti-menu) chronomètre MenuPersonnage.preparer_ouverture ; --details : CarteMonde.construire étape par étape.
func _s_menus_detail() -> void:
	var ui: Node = m.get("inventaire_ui")
	if ui == null:
		return
	var details := OS.get_cmdline_user_args().has("--details")
	var t := Time.get_ticks_usec()
	if OS.get_cmdline_user_args().has("--prep-sonde"):   # coût de MenuPersonnage.preparer_ouverture (à lancer avec --sans-opti-menu)
		ui.preparer_ouverture()
		print("DETAIL preparer_ouverture %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
		await LT.images(self, 5)
	for o: Dictionary in ui.get("tabs"):
		var id := String(o["id"])
		await _debut("menus_detail/" + id)
		t = Time.get_ticks_usec()
		if not bool(ui.get("ouvert")):
			ui.ouvrir(id)
		else:
			ui.changer_onglet(id)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		await LT.images(self, 15)
		await _fin(ms)
		if OS.get_cmdline_user_args().has("--livres"):   # tailles du livre en cache (racine) et taille courante
			var cles := []
			for k in root.get_meta_list():
				if String(k).begins_with("parchemin_livre"):
					cles.append(String(k))
			print("DETAIL livres %s taille_livre=%s vue=%s" % [cles, ui.get("_taille_livre"), (ui.get("_vue") as Control).size])
	ui.fermer()
	await LT.images(self, 5)
	if not details:
		return
	# maquette de la carte seule, par étape (une 2e, hors de l'onglet : coût de construction, sans le SubViewport)
	var c := CarteMonde.new()
	c.monde = m
	t = Time.get_ticks_usec()
	c.construire(m)
	print("DETAIL CarteMonde.construire %.1f ms (temps_ms interne %d)" % [(Time.get_ticks_usec() - t) / 1000.0, c.temps_ms])
	var c2 := CarteMonde.new()
	for k in ["monde", "hs", "n", "demi", "pas", "h_min", "h_max", "tex_nuages"]:
		c2.set(k, c.get(k))
	for etape in ["_couleurs", "_relief", "_sapins", "_batiments", "_reperes", "_nuages", "_lumiere"]:
		t = Time.get_ticks_usec()
		c2.call(etape)
		print("DETAIL carte %s %.1f ms" % [etape, (Time.get_ticks_usec() - t) / 1000.0])
	c.free()
	c2.free()

## Détail du 1er affichage de l'onglet Sac (--seg=sac_detail --passes=1, processus neuf) : icônes des objets du sac (16 px puis 32 px),
## puis l'ouverture de l'onglet et l'image qui suit (dessin).
func _s_sac_detail() -> void:
	var ui: Node = m.get("inventaire_ui")
	var ids: Array = (j.inventaire.objets as Dictionary).keys()
	var t := Time.get_ticks_usec()
	var pire := 0.0
	var pire_id := ""
	for id in ids:
		var t1 := Time.get_ticks_usec()
		MenuStyle.icone_objet(String(id))
		var d := (Time.get_ticks_usec() - t1) / 1000.0
		if d > pire:
			pire = d
			pire_id = String(id)
	print("DETAIL icones16 %d objets %.1f ms (pire %s %.1f ms)" % [ids.size(), (Time.get_ticks_usec() - t) / 1000.0, pire_id, pire])
	t = Time.get_ticks_usec()
	for id in ids:
		MenuStyle.icone_objet_32(String(id))
	print("DETAIL icones32 %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	await _debut("sac_detail/ouvrir_sac")
	t = Time.get_ticks_usec()
	ui.ouvrir("sac")
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	await LT.images(self, 15)
	await _fin(ms)
	ui.fermer()

## Corps du compagnon de la crypte (--seg=compagnon, après --attente=30 : son ragdoll est figé) : ce que coûte ce qui suit le
## gel du ragdoll (Ragdoll.fige -> CrypteDonjon.ombre_contact dans le pas de physique, puis _apres_chute différé : sang séché,
## torche, épée, bouclier), chaque morceau rejoué une fois et chronométré.
func _s_compagnon() -> void:
	var c := root.find_child("CorpsCompagnon", true, false) as Node3D
	if c == null:
		print("DETAIL compagnon absent")
		return
	var rd := c.get_node_or_null("Ragdoll") as Ragdoll
	var dj: CrypteDonjon = null
	for n in m.find_children("*", "Node3D", true, false):
		if n.get("donjon") is CrypteDonjon:
			dj = n.get("donjon")
			break
	print("DETAIL compagnon ragdoll=%s fige=%s donjon=%s" % [rd != null, rd.get("_fige") if rd != null else "-", dj != null])
	var t := Time.get_ticks_usec()
	CrypteDonjon._img_sang_seche(0)
	CrypteDonjon._img_sang_seche(1)
	print("DETAIL compagnon _img_sang_seche x2 %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	if rd == null:
		return
	t = Time.get_ticks_usec()
	CrypteDonjon.ombre_contact(c, rd, c.global_position.y - 0.02)
	print("DETAIL compagnon ombre_contact %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	var omb: MeshInstance3D = null
	for k in c.get_parent().get_children():
		if k is MeshInstance3D and String(k.name).begins_with("OmbreContact"):
			omb = k
	if omb != null:
		var neuve := ((omb.material_override as StandardMaterial3D).albedo_texture as ImageTexture).get_image()
		t = Time.get_ticks_usec()
		var ancienne := _ombre_ancienne(rd, c.global_position.y - 0.02)
		print("DETAIL compagnon ombre (algorithme d'avant) %.1f ms ; identique=%s (%s)" % [(Time.get_ticks_usec() - t) / 1000.0,
			ancienne != null and ancienne.get_data() == neuve.get_data(), neuve.get_size()])
	# Ragdoll._figer : 16 os physiques passés en STATIC (Jolt). Rejoué : RIGID (dynamique) puis STATIC, chaque passe chronométrée.
	var oss: Array = (rd.get("os") as Dictionary).values()
	for mode in [PhysicsServer3D.BODY_MODE_RIGID, PhysicsServer3D.BODY_MODE_STATIC]:
		await _debut("compagnon/mode%d" % mode)
		t = Time.get_ticks_usec()
		for pb: PhysicalBone3D in oss:
			PhysicsServer3D.body_set_mode(pb.get_rid(), mode)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		print("DETAIL compagnon body_set_mode %d x%d %.1f ms" % [mode, oss.size(), ms])
		await LT.images(self, 10)
		await _fin(ms)
	if dj != null:
		t = Time.get_ticks_usec()
		dj._apres_chute(c, rd)
		print("DETAIL compagnon _apres_chute (textures en cache) %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])

## 1res lectures de ce que _apres_chute charge (processus neuf, --attente=2 : avant le gel du ragdoll du compagnon).
func _s_compagnon_charge() -> void:
	var t := Time.get_ticks_usec()
	var ps := load(CrypteDonjon.BOUCLIER_SOL) as PackedScene
	print("DETAIL charge bouclier load %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	t = Time.get_ticks_usec()
	var sb: Node3D = ps.instantiate()
	BouclierNordique.habiller(sb)
	print("DETAIL charge bouclier instancier+habiller %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	t = Time.get_ticks_usec()
	var e: Node3D = CrypteDonjon.EPEE_SOL.instantiate()
	GardeTripo._matieres_epee(e)
	print("DETAIL charge epee instancier+matieres %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	sb.free()
	e.free()

## Copie de l'ombre de contact AVANT le lot E5 (tous les segments sur chaque pixel) : référence de l'identité au pixel près.
func _ombre_ancienne(rd: Ragdoll, sol_y: float) -> Image:
	var chaines := [["pelvis", "spine_01", "spine_03", "Head"], ["upperarm_l", "lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r", "hand_r"],
		["pelvis", "thigh_l", "calf_l", "foot_l"], ["pelvis", "thigh_r", "calf_r", "foot_r"], ["spine_03", "upperarm_l"], ["spine_03", "upperarm_r"]]
	var segs: Array = []
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for ch: Array in chaines:
		for k in ch.size() - 1:
			var a: Variant = rd.pose_monde(ch[k])
			var b: Variant = rd.pose_monde(ch[k + 1])
			if a == null or b == null:
				continue
			var pa := (a as Transform3D).origin
			var pb := (b as Transform3D).origin
			if minf(pa.y, pb.y) - sol_y > 0.25:
				continue
			var r := 0.16 if String(ch[0]) == "pelvis" and ch.size() == 4 and String(ch[1]) == "spine_01" else 0.09
			segs.append([Vector2(pa.x, pa.z), Vector2(pb.x, pb.z), r])
			for q: Vector2 in [Vector2(pa.x, pa.z), Vector2(pb.x, pb.z)]:
				mn = mn.min(q - Vector2.ONE * 0.3)
				mx = mx.max(q + Vector2.ONE * 0.3)
	if segs.is_empty():
		return null
	var px := 0.025
	var w := ceili((mx.x - mn.x) / px)
	var h := ceili((mx.y - mn.y) / px)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var q := mn + Vector2(x + 0.5, y + 0.5) * px
			var dmin := INF
			for sg: Array in segs:
				var a2: Vector2 = sg[0]
				var b2: Vector2 = sg[1]
				var ab := b2 - a2
				var t := clampf((q - a2).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				dmin = minf(dmin, (a2 + ab * t).distance_to(q) - float(sg[2]))
			var al := 0.45 if dmin < 0.0 else (0.28 if dmin < 0.05 else (0.12 if dmin < 0.1 else 0.0))
			img.set_pixel(x, y, Color(0, 0, 0, al))
	return img

## Espion (par défaut ; --sans-espion pour l'ôter) : horodate le VRAI gel du ragdoll du compagnon (début du pas de physique, après les écouteurs synchrones de
## Ragdoll.fige dont CrypteDonjon.ombre_contact, après les écouteurs différés dont _apres_chute, image suivante).
var _t_pas := 0
var _t_fige := 0
func _espionner_compagnon() -> void:
	var c := root.find_child("CorpsCompagnon", true, false) as Node3D
	var rd := c.get_node_or_null("Ragdoll") as Ragdoll if c != null else null
	if rd == null:
		print("ESPION pas de ragdoll")
		return
	physics_frame.connect(func() -> void: _t_pas = Time.get_ticks_usec())
	rd.fige.connect(func() -> void:
		_t_fige = Time.get_ticks_usec()
		print("ESPION fige : %.1f ms depuis le début du pas de physique (écouteurs synchrones compris)" % [(_t_fige - _t_pas) / 1000.0])
		, CONNECT_ONE_SHOT)
	if OS.get_cmdline_user_args().has("--espion-detail"):   # le _apres_chute du jeu est remplacé par le même, chronométré par morceaux
		for cx: Dictionary in rd.fige.get_connections():
			var cb: Callable = cx["callable"]
			if cb.get_method() == "_apres_chute":
				var dj: Object = cb.get_object()
				rd.fige.disconnect(cb)
				rd.fige.connect(func() -> void:
					var t0 := Time.get_ticks_usec()
					var esp := c.get_world_3d().direct_space_state
					for k in 20:
						var q := c.global_position + Vector3(0.1 * k, 0.0, 0.0)
						esp.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.2, q - Vector3.UP * 0.3))
					var t1 := Time.get_ticks_usec()
					var ti := CrypteDonjon.texture_sang_seche(0)
					CrypteDonjon.texture_sang_seche(1)
					var t2 := Time.get_ticks_usec()
					dj.call("_apres_chute", c, rd)
					var t3 := Time.get_ticks_usec()
					print("ESPION détail : 20 rayons %.1f ms, textures sang %.1f ms, _apres_chute %.1f ms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
					, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	rd.fige.connect(func() -> void:
		print("ESPION différés : %.1f ms après fige (_apres_chute compris)" % [(Time.get_ticks_usec() - _t_fige) / 1000.0])
		await process_frame
		print("ESPION image suivante : %.1f ms après fige" % [(Time.get_ticks_usec() - _t_fige) / 1000.0])
		, CONNECT_ONE_SHOT | CONNECT_DEFERRED)

## Coût des matériaux du bouclier nordique faits à froid (--seg=bouclier_mat --attente=1 --sans-opti-bouclier, processus neuf) :
## ce que le lot E5 déplace sous l'écran de chargement.
func _s_bouclier_mat() -> void:
	var t := Time.get_ticks_usec()
	var deja := not BouclierNordique._mats.is_empty()
	BouclierNordique.materiaux()
	print("DETAIL BouclierNordique.materiaux %.1f ms (déjà en cache : %s)" % [(Time.get_ticks_usec() - t) / 1000.0, deja])
	t = Time.get_ticks_usec()
	CrypteDonjon.texture_sang_seche(0)
	CrypteDonjon.texture_sang_seche(1)
	print("DETAIL texture_sang_seche x2 %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
