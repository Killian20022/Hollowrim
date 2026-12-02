extends SceneTree
## Film court de la FRAPPE (mode MINIMAL) : --impact-complet = avant ; --nu = sans aucun effet (mesure de surface) ; --dump=DOSSIER = images des 14 premieres images de chaque coup.
## (godot_slot.sh) ; UN lancement par version, mêmes plans, 30 i/s :
##   AVANT : godot --path . --write-movie <avant.avi> --fixed-fps 30 --resolution 1280x720 --script res://outils/film_frappe.gd -- --sans-pixelfx-combat [--nuit]
##   APRES : idem avec --pixelfx-combat
## Plans : troll (chair), squelette (os), draugr, bouclier ennemi (paré, brisé), bouclier du joueur (bloc, parade, brisée), parade à
## l'épée, mur de bois / de pierre, coup de masse au sol, flèche dans un mur. Le journal « ETAPE <nom> <image> » donne l'image de chaque coup.
const SCENE := preload("res://scenes/test_combat.tscn")
const DRAUGR := preload("res://scripts/draugr.gd")
const TROLL := preload("res://scripts/troll_givre_ia.gd")
const DT := 1.0 / 30.0

var s: Node3D
var j: CharacterBody3D
var mains: Node3D
var l: Label
var _n := 0
var _img := 0

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + nom:
			return "1"
	return ""

func _val(nom: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return ""

var _dump := ""
var _nom := ""
var _k := 0
func _pas(k: int) -> void:
	for i in k:
		mains.avancer(DT)
		_img += 1
		await process_frame
		if _dump != "" and _nom != "" and _k < 14:
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [_dump, _nom, _k])
			# même image SANS les effets d'impact (même état, sans avancer le temps) : sert à mesurer la surface couverte
			var caches: Array = []
			if is_instance_valid(GerbePixels._instance):
				caches.append(GerbePixels._instance)
			for n in root.find_children("*", "PixelFx", true, false):
				caches.append(n)
			for n in caches:
				n.visible = false
			RenderingServer.force_draw()
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d_n.png" % [_dump, _nom, _k])
			for n in caches:
				n.visible = true
			_k += 1

func _etape(nom: String, texte: String) -> void:
	_nom = nom
	_k = 0
	l.text = ""
	print("ETAPE %s %d" % [nom, _img])

func _draugr(genre: String, pos: Vector3, apparence := {}) -> CharacterBody3D:
	_n += 1
	var d := CharacterBody3D.new()
	d.set_script(DRAUGR)
	d.type = genre
	d.joueur = j
	d.hud = s.hud
	d.ident = "film_pfx_%d" % _n
	d.position = pos
	if not apparence.is_empty():
		d.apparence = apparence
	s.add_child(d)
	d.vie = 400.0
	d.vie_max = 400.0
	d.set_physics_process(true)
	d._changer(d.TRAQUE)
	return d

func _coup(e: CharacterBody3D, lourd: bool, h: float) -> String:
	var info := {"point": e.global_position + Vector3(0, h, 0.25), "direction": Vector3(-1, -0.15, 0.1).normalized(), "zone": "torse",
		"attaque": "lourde" if lourd else "legere", "stagger": 28.0 if lourd else 12.0}
	j.ennemi_vise = e
	return e.recevoir_coup(34.0 if lourd else 14.0, j.global_position, lourd, info)

func _coup_draugr(genre: String, nom: String, texte: String, dist := 2.3) -> void:
	s.placer_joueur(Vector3.ZERO, 0.0, -4.0)
	mains.combat.forcer(EtatCombat.REPOS)
	var e := _draugr(genre, Vector3(0.0, 0, -dist))
	e.combat.profil.chance_blocage = 0.0
	await _pas(20)
	e.set_physics_process(false)
	_etape(nom, texte)
	_coup(e, true, 1.2 * e.combat.hauteur / 1.8)
	e.set_physics_process(true)
	await _pas(3)
	if _arg("debug") != "":
		print("PFXDBG ", PixelFx.stats(), " actif=", PixelFxCombat.actif())
		for n in PixelFx._en_cours:
			print("PFXDBG nœud ", n._p.nom, " visible=", n.visible, " pos=", n.global_position, " dist=", n.global_position.distance_to(root.get_viewport().get_camera_3d().global_position), " layers=", n.layers, " cullcam=", root.get_viewport().get_camera_3d().cull_mask)
	if _arg("debug") != "":
		await RenderingServer.frame_post_draw
		var im := root.get_viewport().get_texture().get_image()
		im.save_png("C:/Users/lopezk19/Jeux/rendus/pixelfx_v3_2026-12-01/combat/_dbg_%s.png" % ("eleve" if OS.get_cmdline_user_args().has("--detail-sorts=eleve") else "retro"))
		print("PFXDBG image ", im.get_size())
		quit(0)
		return
	await _pas(14)
	_nom = ""
	e.queue_free()
	await _pas(6)

## Bandit humain (chair, sang) : type « sbire » en tenue de la grotte, comme monde.creer_draugr.
func _bandit(b: int, nom: String, texte: String) -> void:
	s.placer_joueur(Vector3.ZERO, 0.0, -4.0)
	mains.combat.forcer(EtatCombat.REPOS)
	var e := _draugr("sbire", Vector3(0.0, 0, -2.3), GrotteJeu.apparence_humain(b, "casque_nasal" if b == 1 else ""))
	e.combat.profil.chance_blocage = 0.0
	await _pas(20)
	e.set_physics_process(false)
	_etape(nom, texte)
	print("MATIERE ", e.combat.matiere_gerbe())
	_coup(e, true, 1.2 * e.combat.hauteur / 1.8)
	e.set_physics_process(true)
	await _pas(14)
	_nom = ""
	e.queue_free()
	await _pas(6)

func _troll() -> void:
	s.placer_joueur(Vector3.ZERO, 0.0, 6.0)
	mains.combat.forcer(EtatCombat.REPOS)
	_n += 1
	var t := CharacterBody3D.new()
	t.set_script(TROLL)
	t.joueur = j
	t.hud = s.hud
	t.ident = "film_troll_%d" % _n
	t.position = Vector3(0.0, 0.05, -3.2)
	s.add_child(t)
	await _pas(20)
	t.set_physics_process(false)
	t.vie = 600.0
	_etape("troll_chair", "Chair : coup lourd sur un troll")
	_coup(t, true, 1.3 * t.combat.hauteur / 1.8)
	await _pas(14)
	_nom = ""
	t.queue_free()
	await _pas(6)

func _bouclier_ennemi() -> void:
	s.placer_joueur(Vector3.ZERO, 0.0, -4.0)
	var e := _draugr("guerrier", Vector3(0.0, 0, -2.3))
	e.combat.profil.chance_blocage = 1.0
	await _pas(25)
	for essai in 14:
		e.set_physics_process(false)
		e.etat = e.TRAQUE
		var r := _coup(e, false, 1.2)
		e.set_physics_process(true)
		if r == "bloque":
			_etape("bouclier_ennemi", "Parade d'un ennemi (bouclier / garde)")
			break
		await _pas(40)
	await _pas(34)
	e.queue_free()
	await _pas(12)

func _garde_joueur(arme_g: String, nom: String, texte: String) -> void:
	var magie: Node = mains.magie
	magie.equiper("droite", "epee")
	if arme_g != "":
		magie.equiper("gauche", arme_g)
	s.placer_joueur(Vector3.ZERO, 0.0, -4.0)
	mains.combat.forcer(EtatCombat.REPOS)
	await _pas(40)
	var devant := j.global_position + Vector3(0, 0, -2.0)
	# garde tenue : bloc
	mains.entrees.forcer_garde(30.0)
	await _pas(30)
	_etape(nom + "_bloc", texte + " : coup bloqué")
	j.recevoir_coup(18.0, devant)
	await _pas(34)
	mains.entrees.forcer_garde(0.0)
	j.vie = j.vie_max
	j.vigueur = j.vigueur_max
	await _pas(40)
	# parade parfaite
	mains.combat.forcer(EtatCombat.REPOS)
	mains.defense = DefenseJoueur.new()
	mains.entrees.forcer_garde(5.0)
	await _pas(4)
	_etape(nom + "_parade", texte + " : parade parfaite")
	j.recevoir_coup(18.0, devant)
	await _pas(34)
	mains.entrees.forcer_garde(0.0)
	j.vie = j.vie_max
	j.vigueur = j.vigueur_max
	await _pas(40)
	# garde brisée : coup énorme sur garde tenue, vigueur vide
	mains.combat.forcer(EtatCombat.REPOS)
	mains.entrees.forcer_garde(30.0)
	j.vigueur = 1.0
	await _pas(30)
	_etape(nom + "_brisee", texte + " : garde brisée")
	j.recevoir_coup(60.0, devant)
	await _pas(40)
	mains.entrees.forcer_garde(0.0)
	j.vie = j.vie_max
	j.vigueur = j.vigueur_max
	await _pas(50)

## Mur de bois / de pierre, sol à la masse : RetourCoups.mur appelé comme le fait la trace de la lame (mains._resoudre_impact).
func _decor() -> void:
	var magie: Node = mains.magie
	magie.equiper("droite", "epee")
	s.placer_joueur(Vector3.ZERO, 0.0, -10.0)
	mains.combat.forcer(EtatCombat.REPOS)
	await _pas(25)
	_etape("mur_bois", "Épée contre du bois")
	RetourCoups.mur(j, Vector3(0.25, 1.0, -2.4), Vector3(0, 0, 1), "bois", false)
	await _pas(26)
	_etape("mur_pierre", "Épée contre de la pierre")
	RetourCoups.mur(j, Vector3(-0.25, 1.1, -2.4), Vector3(0, 0, 1), "pierre", false)
	await _pas(26)
	await _sol("sol_masse", "Coup de masse au sol", 2.2)

## Coup de masse au sol à `dist` m devant le joueur.
func _sol(nom: String, texte: String, dist: float) -> void:
	s.placer_joueur(Vector3.ZERO, 0.0, -10.0)
	mains.combat.forcer(EtatCombat.REPOS)
	await _pas(20)
	_etape(nom, texte)
	RetourCoups.mur(j, Vector3(0.0, 0.02, -dist), Vector3(0, 1, 0), "pierre", true)
	await _pas(14)
	_nom = ""

func _fleche() -> void:
	s.placer_joueur(Vector3.ZERO, 0.0, -2.0)
	s.mur.position = Vector3(0.0, 1.3, -6.0)
	s.mur.rotation.y = PI * 0.5
	await _pas(20)
	for k in 2:
		Projectile.tirer_joueur(s, Vector3(-0.5 + 1.0 * k, 1.4, -0.8), Vector3(0, 0.02, -1), j, 20.0, 42.0)
		if k == 0:
			_etape("fleche_mur", "Fleche dans un mur")
		await _pas(30)

func _go() -> void:
	RetourImpact.muet = true
	RetourCoups.arret_actif = false
	RetourImpact.arret_actif = false
	Sang.niveau_force = 2
	if _arg("nu") != "":
		GerbePixels.actif = false
		PixelFx.actif = false
	_dump = _val("dump")
	s = SCENE.instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	if _arg("nuit") != "":
		s.options["nuit"] = ""
	root.add_child(s)
	current_scene = s
	j = s.joueur
	mains = j.mains
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mains.pas_manuel = true
	s.mannequin.position = Vector3(30, 0, 30)
	s.hud.visible = false
	var ips := root.get_node_or_null("CompteurIps")
	if ips != null:
		ips.set_process(false)
		ips.set("visible", false)
	var cl := CanvasLayer.new()
	cl.layer = 100
	l = Label.new()
	l.position = Vector2(10, 6)
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	cl.add_child(l)
	root.add_child(cl)
	for i in 40:
		await process_frame
	await _coup_draugr("squelette", "squelette_os", "")
	await _coup_draugr("guerrier", "draugr", "")
	await _bandit(0, "bandit_chair", "")
	await _bandit(1, "bandit_casque", "")
	await _troll()
	var magie0: Node = mains.magie
	magie0.equiper("droite", "epee")
	await _sol("sol_masse", "", 2.2)
	await _garde_joueur_court()
	print("FIN %d" % _img)
	quit(0)

func _garde_joueur_court() -> void:
	var magie: Node = mains.magie
	magie.equiper("droite", "epee")
	magie.equiper("gauche", "bouclier")
	s.placer_joueur(Vector3.ZERO, 0.0, -4.0)
	mains.combat.forcer(EtatCombat.REPOS)
	await _pas(20)
	var devant := j.global_position + Vector3(0, 0, -2.0)
	mains.entrees.forcer_garde(30.0)
	await _pas(20)
	_etape("bouclier_bloc", "")
	j.recevoir_coup(18.0, devant)
	await _pas(14)
	_nom = ""
	mains.entrees.forcer_garde(0.0)
