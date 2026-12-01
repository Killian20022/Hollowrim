extends SceneTree
## Captures et FPS de la météo (fx/meteo, 2026-12-01) : UNE session du vrai monde (foret_test), un cas après l'autre, une image tous les `--pas` images (60 IPS fixes).
##   godot --path . --fixed-fps 60 --script res://outils/capture_meteo.gd -- --nouvelle --paisible --pixelfx --meteo=auto --sortie=<dossier> \
##       [--cas=clair_jour,neige_legere_jour,...,transition,eau_averse,eau_blizzard,orage_eclairs] [--pas=2]
## Cas « <état>_<jour|nuit> » : état imposé SANS fondu, vue du village ; « transition » : clair -> blizzard -> averse (fondus réels, accélérés) ;
## « eau_* » : berge du lac, état imposé ; « orage_eclairs » : orage de nuit, éclairs déclenchés à des images fixes.
## FPS (fenêtre hors écran, SANS --fixed-fps, --disable-vsync) : --cas=fps --etat=<état|base> --duree=12 (base = sans météo, neige calme d'avant : lancer SANS --meteo).
const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node3D
var j: CharacterBody3D
var dossier := ""
var pas := 2
var eau_v: Node
var _s_eau := Vector3.ZERO
var _dir_eau := Vector3.ZERO

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + nom:
			return "1"
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _sol(x: float, z: float, y0 := 400.0) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y0, z), Vector3(x, -400, z))
	q.collision_mask = 1
	var h := j.get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if not h.is_empty() else Vector3(x, m.hauteur(x, z), z)

func _poser(x: float, z: float, lacet: float, tangage: float) -> void:
	var s := _sol(x, z, m.hauteur(x, z) + 4.0)
	j.velocity = Vector3.ZERO
	j.global_position = s + Vector3(0, 0.1, 0)
	j.rotation.y = deg_to_rad(lacet)
	j.tete.rotation.x = deg_to_rad(tangage)

func _surface(x: float, z: float) -> float:
	if eau_v == null:
		return NAN
	if eau_v.eau_libre(x, z):
		return eau_v.LAC_NIVEAU
	for e in [eau_v.riviere, eau_v.ruisseau]:
		if e != null and e.contient(x, z):
			return eau_v.niveau_riviere(x, z)
	return NAN

func _heure(h: float) -> void:
	m.cycle.heure = h
	m.cycle._process(0.0)

func _stabiliser(n: int) -> void:
	for k in n:
		await process_frame

func _go() -> void:
	m = SCENE.instantiate()
	root.add_child(m)
	current_scene = m
	j = m.joueur
	for k in 90:
		await process_frame
	for c in m.get_children():
		if c is CanvasLayer:
			c.visible = false
	var l: Array = m.find_children("*", "EauVillage", true, false)
	eau_v = l[0] if not l.is_empty() else null
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	if m.meteo != null:
		m.meteo.dynamique = false
	var hs: Array = []
	var demi: float = float(m.TAILLE) * 0.5
	for gx in 41:
		for gz in 41:
			hs.append(float(m.hauteur(-demi + demi * 2.0 * gx / 40.0, -demi + demi * 2.0 * gz / 40.0)))
	hs.sort()
	print("HAUTEURS taille=%.0f min=%.1f p10=%.1f p25=%.1f p50=%.1f p75=%.1f p90=%.1f max=%.1f" % [demi * 2.0, hs[0], hs[int(hs.size() * 0.1)], hs[int(hs.size() * 0.25)], hs[int(hs.size() * 0.5)], hs[int(hs.size() * 0.75)], hs[int(hs.size() * 0.9)], hs[hs.size() - 1]])
	dossier = _arg("sortie", "user://meteo")
	pas = int(_arg("pas", "2"))
	for cas in _arg("cas", "clair_jour,orage_nuit").split(","):
		await _cas(cas)
	print("CAPTURES_OK meteo=%s" % (m.meteo != null))
	quit()

func _enregistrer(rep: String, i: int, p: int) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_png("%s/%03d.png" % [rep, i / p])

func _cas(cas: String) -> void:
	if cas == "fps":
		await _fps()
		return
	if cas == "fps_ab":
		await _fps_ab()
		return
	var rep := "%s/%s" % [dossier, cas]
	DirAccess.make_dir_recursive_absolute(rep)
	var n := 150
	var pas_c := 2 if (cas.begins_with("eau_") or cas == "orage_eclairs") else pas   # cas courts : 30 images/s ; états : 20
	if cas == "transition":
		await _transition(rep)
		return
	if cas.begins_with("eau_"):
		if not _viser_eau():
			print("PAS D'EAU TROUVEE")
			return
		_heure(12.0 if not cas.ends_with("_nuit") else 23.0)
		m.meteo.forcer(cas.get_slice("_", 1), true)
		n = 200
	elif cas == "orage_eclairs":
		_poser(2.5, 8.5, 16, 14)
		_heure(23.0)
		m.meteo.forcer("orage", true)
		n = 260
	else:
		var jour := cas.ends_with("_jour")
		var etat := cas.substr(0, cas.length() - 5)
		_poser(2.5, 8.5, 16, 4)
		_heure(12.0 if jour else 23.0)
		m.meteo.forcer(etat, true)
	await _stabiliser(150)
	var mt: Meteo = m.meteo
	print("ETAT %s : neige=%.2f pluie=%.2f vent=%.2f brume=%.2f froid=%.2f h_sol=%.1f gouttes=%s impacts=%s bancs=%s" % [cas, mt.neige_amt, mt.pluie_amt, mt.vent, mt.brume_amt,
		float(mt.climat["froid"]), m.hauteur(j.global_position.x, j.global_position.z), mt.pluie_fx.gouttes.emitting, mt.pluie_fx.impacts.visible, mt.pluie_fx.bancs.visible])
	for i in n:
		if cas == "orage_eclairs" and i in [20, 110, 190]:
			m.meteo.lancer_eclair(deg_to_rad(-16.0 + float(i % 3) * 14.0 - 14.0), 66.0 + float(i % 3) * 7.0, 1000 + i)
		j.velocity = Vector3.ZERO
		await process_frame
		if i % pas_c == 0:
			await _enregistrer(rep, i, pas_c)
	var pe: PixelFxEau = m.get_node_or_null("PixelFxEau")
	print("CAS_OK ", cas, " anneaux_pluie=", pe.anneaux_pluie if pe != null else -1)

func _transition(rep: String) -> void:
	_poser(2.5, 8.5, 16, 4)
	_heure(15.0)
	m.meteo.forcer("clair", true)
	await _stabiliser(60)
	# fondus réels, 4 fois plus vite (3,5 s au lieu de 14) : on voit la neige monter, la brume se lever, le ciel s'assombrir
	m.meteo.set("instantane", false)
	var suite := ["blizzard", "averse", "orage", "clair"]
	var i := 0
	for e: String in suite:
		m.meteo.forcer(e)
		for k in 170:
			m.meteo.t_acc = 5.0
			j.velocity = Vector3.ZERO
			await process_frame
			if i % pas == 0:
				await _enregistrer(rep, i, pas)
			i += 1
	m.meteo.t_acc = 1.0
	print("CAS_OK transition")

# ------------------------------------------------------------------ eau

func _viser_eau() -> bool:
	if eau_v == null:
		return false
	var c := Vector2(eau_v.LAC_ARRIVEE)
	var meilleur := 1e9
	for a in 24:
		var ang := a * TAU / 24.0
		var d := Vector3(cos(ang), 0, sin(ang))
		for r: float in [11.5, 12.5, 13.5]:
			var s := Vector2(c) - Vector2(d.x, d.z) * r
			if not is_nan(_surface(s.x, s.y)):
				continue
			var g := _sol(s.x, s.y, m.hauteur(s.x, s.y) + 4.0)
			var ok := 0
			for t: float in [3.0, 5.0, 7.0]:
				var q := s + Vector2(d.x, d.z) * t
				if not is_nan(_surface(q.x, q.y)):
					ok += 1
			var haut := absf(g.y - eau_v.LAC_NIVEAU)
			if ok == 3 and haut < meilleur:
				meilleur = haut
				_s_eau = g
				_dir_eau = d
	if meilleur > 1e8:
		return false
	_poser(_s_eau.x, _s_eau.z, rad_to_deg(atan2(-_dir_eau.x, -_dir_eau.z)), -22.0)
	return true

# ------------------------------------------------------------------ FPS

func _fps() -> void:
	_poser(2.5, 8.5, 16, 4)
	_heure(12.0)
	var etat := _arg("etat", "base")
	if etat != "base" and m.meteo != null:
		m.meteo.forcer(etat, true)
	await _stabiliser(240)
	var duree := float(_arg("duree", "12"))
	var dts: Array = []
	var t := 0.0
	var k := 0
	var dernier := Time.get_ticks_usec()
	while t < duree:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - dernier) / 1e6
		dernier = now
		t += dt
		k += 1
		if t > 1.0:
			dts.append(dt)
		if etat == "orage" and k % 150 == 0:
			m.meteo.lancer_eclair(-0.28 + 0.2 * float((k / 150) % 3), 70.0, k)
	var somme := 0.0
	for d in dts:
		somme += float(d)
	dts.sort()
	var pires := dts.slice(int(dts.size() * 0.99))
	var sp := 0.0
	for d in pires:
		sp += float(d)
	print("FPS_RESULTAT etat=%s images=%d moyenne=%.1f ips p1_bas=%.1f ips" % [etat, dts.size(), dts.size() / somme, pires.size() / maxf(sp, 0.0001)])

## A/B entrelacé dans UNE session (mêmes conditions, ordre base, clair, blizzard, orage répété `--passes` fois) : « base » = le jeu d'avant la météo
## (nœud Meteo éteint et masqué, `monde.meteo = null` : monde.gd retrouve son appel PixelFxNeige.meteo et la neige calme 0,6 d'origine).
func _fps_ab() -> void:
	_poser(2.5, 8.5, 16, 4)
	m.cycle.process_mode = Node.PROCESS_MODE_INHERIT   # le vrai jeu : cycle actif
	_heure(12.0)
	var mt: Meteo = m.meteo
	var passes := int(_arg("passes", "3"))
	var duree := float(_arg("duree", "10"))
	var res := {}
	for p in passes:
		for etat in ["base", "clair", "blizzard", "orage"]:
			if etat == "base":
				mt.set_process(false)
				mt.pluie_fx.visible = false
				PixelFxEau.pluie(0.0)
				m.meteo = null
				m.cycle.tempete = 0.0
				m.neige.emitting = true
				PixelFxNeige.meteo(m.neige, -1.0)
				var em = m.get_node_or_null("EnvMaison")
				if em != null:
					em.set("densite_meteo", 1.0)   # EnvMaison (vent visible) retrouve sa pleine densité d'avant
				m.cycle.process_mode = Node.PROCESS_MODE_INHERIT
			else:
				m.meteo = mt
				mt.set_process(true)
				mt.pluie_fx.visible = true
				mt.forcer(etat, true)
			await _stabiliser(240)
			var dts: Array = []
			var t := 0.0
			var k := 0
			var dernier := Time.get_ticks_usec()
			while t < duree:
				await process_frame
				var now := Time.get_ticks_usec()
				var dt := float(now - dernier) / 1e6
				dernier = now
				t += dt
				k += 1
				if t > 0.5:
					dts.append(dt)
				if etat == "orage" and k % 200 == 0:
					mt.lancer_eclair(-0.28 + 0.2 * float((k / 200) % 3), 70.0, k)
			var somme := 0.0
			for d in dts:
				somme += float(d)
			var ips := dts.size() / somme
			dts.sort()
			var pires := dts.slice(int(dts.size() * 0.99))
			var sp := 0.0
			for d in pires:
				sp += float(d)
			if not res.has(etat):
				res[etat] = []
			res[etat].append(ips)
			print("FPS_PASSE %d %s moyenne=%.1f ips p1_bas=%.1f ips (%d images)" % [p + 1, etat, ips, pires.size() / maxf(sp, 0.0001), dts.size()])
	for etat in res:
		var tot := 0.0
		for v in res[etat]:
			tot += float(v)
		print("FPS_MOYENNE %s %.1f ips sur %d passes : %s" % [etat, tot / res[etat].size(), res[etat].size(), res[etat]])
