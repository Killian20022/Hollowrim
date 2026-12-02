extends "res://outils/video_impacts_lances.gd"
## FILM 1re PERSONNE du sort « Arrêt du temps » (docs/ARRET_TEMPS.md). Fenêtre hors écran (godot_slot.sh) :
##   godot --path . --write-movie <x.avi> --fixed-fps 30 --resolution 1280x720 --script res://outils/video_arret_temps.gd -- --nouvelle --sans-hud
##        --decor=jour|crypte [--sortie=<dossier de PNG>]
## Plan : trois draugr chargent, deux flèches en l'air ; le joueur lance le sort (mana pleine), l'onde gèle l'image, il avance parmi
## les figés, frappe l'un d'eux (les coups s'appliquent), puis reprise (flash) : le monde repart.

var _fps: Array = []

func _attendre(sec: float) -> void:
	var t := 0.0
	while t < sec:
		await process_frame
		t += 1.0 / 30.0
		_fps.append([ArretTemps.actif(), Engine.get_frames_per_second()])

## Plaine de jour habillée avec les arbres et rochers du jeu (Arbres, Rochers) : un fond de forêt derrière les draugr.
func _decor_jour() -> void:
	var d := Node3D.new()
	d.name = "DecorFilm"
	s.add_child(d)
	var mats := Arbres.materiaux_epicea()
	var arbres: Array[Mesh] = [Arbres.epicea(0, 11, mats), Arbres.epicea(1, 12, mats), Arbres.epicea(2, 13, mats), Arbres.arbre_mort(14)]
	var pos := [Vector3(-9, 0, -19), Vector3(-4.5, 0, -24), Vector3(1.5, 0, -27), Vector3(6.5, 0, -22), Vector3(11, 0, -18),
		Vector3(-13, 0, -13), Vector3(14, 0, -27), Vector3(-1, 0, -34), Vector3(8.5, 0, -33), Vector3(-7.5, 0, -31)]
	for i in pos.size():
		var mi := MeshInstance3D.new()
		mi.mesh = arbres[3 if i == 5 else i % 3]
		mi.transform = Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * (0.9 + 0.08 * (i % 4))), pos[i])
		d.add_child(mi)
	var roche := TexturesBati.m_roche()
	var rpos := [Vector3(-4.0, 0, -13), Vector3(4.5, 0, -15.5), Vector3(-7.0, 0, -7.0), Vector3(7.5, 0, -9.0), Vector3(2.5, 0, -20)]
	for i in rpos.size():
		var mr := MeshInstance3D.new()
		var m := Rochers.rocher_mesh(40 + i % 4)
		m.surface_set_material(0, roche)
		mr.mesh = m
		var k := 0.7 + 0.35 * (i % 3)
		mr.transform = Transform3D(Basis(Vector3.UP, i * 2.3).scaled(Vector3(k, k * 0.7, k)), rpos[i])
		d.add_child(mr)

func _go() -> void:
	var decor := _arg("decor", "jour")
	sortie = _arg("sortie", "")
	if sortie != "":
		DirAccess.make_dir_recursive_absolute(sortie)
	s = SCENE.instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	if decor == "crypte":
		s.options["nuit"] = ""
	root.add_child(s)
	current_scene = s
	for i in 20:
		await process_frame
	s.mannequin.position = Vector3(30, 0, 30)
	s.mur.position = Vector3(30, 1.3, 30)
	s.hud.visible = false
	for n in root.get_children():
		if n is CanvasLayer and n.get_script() != null and String(n.get_script().resource_path).ends_with("compteur_ips.gd"):
			n.visible = false   # pas de compteur IPS dans le film ; il se rallume avec l'option « Afficher les IPS » : passer --sans-hud (en-tête)
	Sang.niveau_force = 2
	var j: CharacterBody3D = s.joueur
	var magie: MainSort = j.mains.magie
	var z0 := 3.5 if decor == "crypte" else 3.0
	if decor == "jour":
		_decor_jour()
	if decor == "crypte":
		_salle()
		_tournage()
		s.joueur.visible = true
	s.placer_joueur(Vector3(0, 0, z0), 0.0)
	for l in j.find_children("*", "Light3D", true, false):
		(l as Light3D).visible = true
	magie.eq.sorts_connus.append("arret_temps")
	magie.eq.equiper("gauche", "arret_temps")
	j.mana = j.mana_max
	for i in 30:
		await process_frame
	# trois draugr qui chargent
	var pos := [Vector3(-1.4, 0, -4.2), Vector3(1.6, 0, -5.4), Vector3(0.1, 0, -6.2)] if decor == "crypte" else [Vector3(-2.2, 0, -8.5), Vector3(2.4, 0, -10.0), Vector3(0.2, 0, -12.5)]
	var ennemis: Array = []
	for k in 3:
		var d: CharacterBody3D = s.creer_draugr(pos[k], false)
		d.type = "guerrier" if k == 0 else "sbire"
		d.vie_max = 400.0
		d.vie = 400.0
		d.combat.profil.chance_blocage = 0.0
		d.alerter()
		ennemis.append(d)
	await _attendre(0.6 if decor == "crypte" else 1.2)
	# lancement : appui, incantation, deux flèches ennemies tirées pendant l'incantation
	magie.appuyer("gauche")
	await _attendre(0.2)
	for k in 2:
		var dep := Vector3(-4.0 + 8.0 * k, 1.5, -9.0) if decor == "crypte" else Vector3(-5.0 + 10.0 * k, 1.6, -15.0)
		var cible := j.global_position + Vector3(0.4 - 0.8 * k, 1.3, 0.0)
		Projectile.tirer(s, dep, Projectile.cap_visee(dep, cible), ennemis[k], 8.0, j)
	await _attendre(0.55)
	magie.relacher("gauche")
	# l'arrêt : le joueur reste planté 1 s (onde, horloge), puis avance et frappe
	await _attendre(1.3)
	var cible_e: CharacterBody3D = ennemis[0]
	var depart := j.global_position
	var but := cible_e.global_position + Vector3(0.3, 0, 1.8)
	for i in 36:
		j.global_position = depart.lerp(Vector3(but.x, depart.y, but.z), float(i + 1) / 36.0)
		await process_frame
	for k in 3:
		j.mains.attaquer(k == 2)
		await _attendre(0.75)
	await _attendre(0.2)
	# attend la reprise puis laisse repartir le monde
	var garde := 0
	while ArretTemps.actif() and garde < 400:
		await process_frame
		garde += 1
	await _attendre(2.4)
	var a := [0.0, 0]
	var b := [0.0, 0]
	for f in _fps:
		var k: Array = a if not f[0] else b
		k[0] += float(f[1])
		k[1] += 1
	print("FPS moyen hors arrêt %.1f (%d images), pendant l'arrêt %.1f (%d images)" % [a[0] / maxf(a[1], 1), a[1], b[0] / maxf(b[1], 1), b[1]])
	print("FILM ok, mana=%.1f arret_actif=%s" % [j.mana, ArretTemps.actif()])
	quit(0)
