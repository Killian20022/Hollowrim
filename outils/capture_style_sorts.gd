extends "res://outils/film_sorts_esprit.gd"
## A/B « Style des sorts » (Pixel / Fin), vue joueur, dans le VRAI jeu (scenes/foret_test.tscn, MainSort) : mêmes plans, mêmes
## instants pour les deux styles. Le style est choisi par l'argument --style-sorts=fin|pixel (couche_magie.gd).
##   godot --path . --resolution 1280x720 [--write-movie <f.avi> --fixed-fps 30] --script res://outils/capture_style_sorts.gd -- --nouvelle
##         --style-sorts=pixel --detail-sorts=eleve --lieu=crypte|dehors --paisible --crypte=0,-24,0,-4 [--images=<dossier>] [--perf]
## --images : une PNG par instant clé (<sort>_<moment>.png, 1280x720). --perf : FPS réels par sort (pas de plafond d'images).
## Dehors : midi, temps figé, neige. Crypte : nuit. Les sorts : boule de feu, jet de flammes, éclat et lance de glace, arc
## électrique, rayon noir, télékinésie, soin. Le joueur ne meurt pas, le mana est rempli entre deux sorts.

var _lieu := "crypte"
var _perf := false
var _ips: Array = []
var _phase := ""

func _image() -> void:
	_t_film += DT
	if j != null:
		j.mana = j.mana_max
		if _phase == "soin":
			j.vie = minf(j.vie, j.vie_max * 0.4)   # le soin ne doit pas être refusé (vie pleine)
		else:
			j.vie = j.vie_max                       # le joueur ne meurt pas (feu, glace, rayon sur des ennemis proches)
	await process_frame
	if _perf:
		_ips.append([_phase, Engine.get_frames_per_second()])

func _cap(nom: String) -> void:
	if _dossier == "":
		return
	await process_frame
	var im := root.get_viewport().get_texture().get_image()
	if im.get_width() != 1280:
		im.resize(1280, 720, Image.INTERPOLATE_NEAREST)
	im.save_png(_dossier.path_join("%s.png" % nom))

func _go() -> void:
	RetourImpact.muet = false
	_lieu = _arg("lieu", "crypte")
	_perf = _arg("perf") != ""
	_dossier = _arg("images", "")
	if _dossier != "":
		DirAccess.make_dir_recursive_absolute(_dossier)
	s = load("res://scenes/foret_test.tscn").instantiate()
	s.set_meta("test", true)
	root.add_child(s)
	current_scene = s
	j = s.joueur
	magie = j.mains.magie
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var y0 := j.global_position.y
	var n := 0
	if _lieu == "crypte":
		while n < 30 * 60 and not (s.tertre != null and s.tertre.dedans and j.global_position.y < y0 - 3.0):
			await process_frame
			n += 1
	else:
		for i in 150:
			await process_frame
		s.cycle.heure = 12.0
		s.cycle.process_mode = Node.PROCESS_MODE_DISABLED
		s.cycle._process(0.0)
		await _clairiere()
	await _attendre(2.5)
	magie.eq.apprendre_tout()
	magie.equiper("droite", "epee")
	if j.touche.is_connected(magie._sur_touche):
		j.touche.disconnect(magie._sur_touche)
	var hud = s.get("hud")
	if hud != null:
		hud.set("aide_t", 0.0)
	for nom in ["CompteurIps"]:
		var c := root.get_node_or_null(nom)
		if c != null:
			c.visible = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	if _perf:
		Engine.max_fps = 0
	# lumière de tournage neutre, très faible (crypte seulement : sans elle les mains sont noires, comme les autres films)
	if _lieu == "crypte":
		var lf := OmniLight3D.new()
		lf.light_color = Color(0.85, 0.82, 0.8)
		lf.light_energy = 0.35
		lf.omni_range = 9.0
		lf.shadow_enabled = false
		j.add_child(lf)
		lf.position = Vector3(0.4, 1.9, 0.6)
	await _regarder(_devant(5.0) + Vector3.UP * 1.4, 0.1)
	var cm: CoucheMagie = GestionMagie.instance.couche if GestionMagie.instance != null else null
	if cm != null:
		print("COUCHE style=%d niveau=%d k=%d m=%d fenetre=%s" % [cm.style, cm.niveau, cm.k, cm.m, root.size])
	await _attendre(0.8)
	_phase = "repos"
	_cibles()
	await _regarder(Elements._centre(_dr), 0.3)
	await _attendre(1.0 if _perf else 0.2)
	await _cap("repos")
	var seul := _arg("seul", "")   # --seul=boule,jet,eclat,lance,arc,rayon,tk,soin : ne joue que ces sorts (reprise d'un plan)
	var liste := seul.split(",")
	if seul == "" or "boule" in liste:
		await _s_boule(_dr)
	if seul == "" or "jet" in liste:
		await _s_jet(_dr)
	if seul == "" or "eclat" in liste:
		_cibles()
		await _s_glace("eclat_glace", _dr)
	if seul == "" or "lance" in liste:
		_cibles()
		await _s_glace("lance_givre", _sq)
	if seul == "" or "arc" in liste:
		_cibles()
		await _s_arc(_dr)
	if seul == "" or "rayon" in liste:
		_cibles()
		await _s_rayon(_dr)
	if seul == "" or "tk" in liste:
		_cibles()
		await _s_tk(_sq)
	if seul == "" or "soin" in liste:
		await _s_soin()
	print("FIN_SEQUENCE")
	if not _ips.is_empty():
		_bilan_ips()
	quit(0)

## Dehors : le point de départ est contre un sapin (branche devant l'objectif) : on cherche la clairière la plus dégagée à moins de
## 14 m (distance au sapin le plus proche) et le cap le plus libre (aucun sapin dans un cône de 35° sur 12 m).
func _clairiere() -> void:
	var n_att := 0
	while (s.get("arbres") as Array).is_empty() and n_att < 30 * 90:
		await process_frame
		n_att += 1
	await _attendre(1.0)
	var arbres: Array = s.get("arbres")
	if arbres.is_empty():
		return
	var o := j.global_position
	var meilleur := o
	var note := -1.0
	for a: int in range(0, 360, 15):
		for r: float in [0.0, 3.0, 5.0, 7.0, 9.0, 12.0]:
			var p := o + Vector3(cos(deg_to_rad(a)), 0, sin(deg_to_rad(a))) * r
			var dmin := 99.0
			for tr: Transform3D in arbres:
				dmin = minf(dmin, Vector2(tr.origin.x - p.x, tr.origin.z - p.z).length())
			if dmin > note:
				note = dmin
				meilleur = p
	var cap := 0.0
	var vide := -1.0
	for a: int in range(0, 360, 10):
		var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
		var n := 0
		for tr: Transform3D in arbres:
			var v := Vector2(tr.origin.x - meilleur.x, tr.origin.z - meilleur.z)
			if v.length() < 12.0 and v.length() > 0.1 and absf(rad_to_deg(v.angle_to(d))) < 35.0:
				n += 1
		var sc := -float(n)
		if sc > vide:
			vide = sc
			cap = float(a)
	j.global_position = _sol(meilleur) + Vector3.UP * 0.1
	j.velocity = Vector3.ZERO
	j.rotation.y = atan2(-cos(deg_to_rad(cap)), -sin(deg_to_rad(cap)))
	j.tete.rotation.x = 0.0
	print("CLAIRIERE pos=%s sapin le plus proche %.1f m, cap %.0f deg, sapins dans le cone %d" % [j.global_position, note, cap, int(-vide)])

func _bilan_ips() -> void:
	var par := {}
	var ordre: Array = []
	for e in _ips:
		if not par.has(e[0]):
			par[e[0]] = []
			ordre.append(e[0])
		(par[e[0]] as Array).append(float(e[1]))
	for k in ordre:
		var l: Array = par[k]
		l.sort()
		var moy := 0.0
		for v in l:
			moy += v
		print("IPS %s : moyenne %.1f, min %.1f, mediane %.1f (%d images)" % [k, moy / l.size(), l[0], l[l.size() / 2], l.size()])

var _dr: CharacterBody3D
var _sq: CharacterBody3D

## Nouvelles cibles (les anciennes brûlées, gelées ou projetées sont retirées) : un draugr et un squelette très résistants.
func _cibles() -> void:
	for e in _ennemis:
		if is_instance_valid(e):
			e.queue_free()
	_ennemis.clear()
	_dr = _draugr(_libre(7.0, -1.0), "guerrier", 5000.0)
	_sq = _draugr(_libre(6.0, 1.6), "squelette", 5000.0)
	for d in [_dr, _sq]:
		d.set_physics_process(false)   # figés : ils subissent (mêmes plans pour les deux styles, joueur jamais frappé)

func _viser(cible: Node3D, d := 0.3) -> void:
	if is_instance_valid(cible):
		await _regarder(Elements._centre(cible), d)

# ---- sorts ---------------------------------------------------------------------------------------------------

func _s_boule(c: Node3D) -> void:
	_phase = "boule_feu"
	magie.equiper("gauche", "boule_feu")
	await _viser(c)
	await _attendre(0.6)
	await _cap("boule_feu_main")          # sort équipé, paume au repos
	magie.appuyer("gauche")
	await _attendre(0.9)
	await _cap("boule_feu_charge")        # charge tenue dans la main
	await _attendre(0.5)
	magie.relacher("gauche")
	await _attendre(0.16)
	await _cap("boule_feu_vol")
	await _attendre(0.2)
	await _cap("boule_feu_impact")
	await _attendre(1.6)

func _s_jet(c: Node3D) -> void:
	_phase = "jet_flammes"
	magie.equiper("gauche", "jet_flammes")
	await _viser(c)
	await _attendre(0.2)
	magie.appuyer("gauche")
	await _attendre(0.35)
	await _cap("jet_flammes_depart")
	await _attendre(0.9)
	await _cap("jet_flammes")
	await _attendre(0.9)
	magie.relacher("gauche")
	await _attendre(0.8)

func _s_glace(id: String, c: Node3D) -> void:
	_phase = id
	magie.equiper("gauche", id)
	await _viser(c)
	await _attendre(0.5)
	await _cap(id + "_main")
	magie.appuyer("gauche")
	await _attendre(0.1)
	magie.relacher("gauche")
	await _attendre(0.2)
	await _cap(id + "_vol")
	await _attendre(0.25)
	await _cap(id + "_impact")
	await _attendre(1.6)

func _s_arc(c: Node3D) -> void:
	_phase = "arc_electrique"
	magie.equiper("gauche", "arc_electrique")
	await _viser(c)
	await _attendre(0.2)
	magie.appuyer("gauche")
	await _attendre(0.3)
	await _cap("arc_electrique_depart")
	await _attendre(1.0)
	await _cap("arc_electrique")
	await _attendre(0.9)
	magie.relacher("gauche")
	await _attendre(0.8)

func _s_rayon(c: Node3D) -> void:
	_phase = "rayon_noir"
	magie.raccourci_sort_gauche(RayonNoir.ID)
	await _viser(c)
	await _attendre(0.5)
	await _cap("rayon_noir_main")
	magie.appuyer("gauche")
	await _attendre(0.3)
	await _cap("rayon_noir_depart")
	await _attendre(1.2)
	await _cap("rayon_noir")
	await _attendre(0.9)
	magie.relacher("gauche")
	await _attendre(1.0)

func _s_tk(c: Node3D) -> void:
	_phase = "telekinesie"
	var tonneau := CorpsTelekinesie.creer("pq_tonneau", s, Transform3D(Basis(Vector3.UP, 0.4), _sol(_devant(2.8, -0.7))))
	magie.equiper("gauche", "telekinesie")
	await _regarder(Telekinesie.centre(tonneau), 0.4)
	await _attendre(0.5)
	await _cap("telekinesie_main")         # orbe d'esprit au repos
	magie.appuyer("gauche")
	await _attendre(0.5)
	await _cap("telekinesie_saisie")
	await _regarder(Elements._centre(c).lerp(j.camera.global_position, 0.5) + Vector3.UP * 0.3, 0.5)
	await _cap("telekinesie_tenue")
	await _viser(c, 0.4)
	magie.relacher("gauche")
	await _attendre(0.2)
	await _cap("telekinesie_lancer")
	await _attendre(1.4)

func _s_soin() -> void:
	_phase = "soin"
	magie.equiper("gauche", "soin")
	j.vie = j.vie_max * 0.4
	await _regarder(_devant(6.0) + Vector3.UP * 1.0, 0.4)
	await _attendre(0.4)
	magie.appuyer("gauche")
	await _attendre(0.5)
	await _cap("soin_depart")
	await _attendre(0.9)
	await _cap("soin")
	for i in 4:
		await _attendre(0.25)
		await _cap("soin_%d" % i)
	magie.relacher("gauche")
	await _attendre(1.0)
