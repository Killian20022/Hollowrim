extends SceneTree
## Captures avant/après « sans factions » : menu du personnage (barre d'onglets : Quêtes, Personnage), dialogue du garde, de la völva
## et de la chasseuse (choix proposés : plus de « Rejoindre » ni de promotion). Fenêtre via godot_slot.sh (hors écran).
##   godot --path . --script res://outils/capture_sans_factions.gd -- --nouvelle --paisible --res=640x360 --sortie=<dossier absolu> --prefixe=avant
var monde: Node

func _init() -> void:
	monde = (load("res://scenes/foret_test.tscn") as PackedScene).instantiate()
	root.add_child(monde)
	_lancer.call_deferred()

func _arg(nom: String, defaut: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % nom):
			return a.substr(nom.length() + 3)
	return defaut

func _attendre(s: float) -> void:
	var fin := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < fin:
		await process_frame

func _photo(sortie: String, nom: String) -> void:
	await _attendre(0.5)
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(sortie.path_join(nom + ".png"))
	print("CAPTURE ", nom)

func _pnj(id: String) -> Node3D:
	for p in get_nodes_in_group("villageois"):
		if String(p.donnees.get("id", "")) == id:
			return p
	for p in get_nodes_in_group("gardes_village"):
		if String(p.donnees.get("id", "")) == id:
			return p
	return null

func _devant(j: CharacterBody3D, n: Node3D) -> void:
	n.set_physics_process(false)
	var dir := Vector3(sin(n.global_rotation.y), 0, cos(n.global_rotation.y))
	j.global_position = n.global_position + dir * 1.8 + Vector3(0, 0.1, 0)
	j.velocity = Vector3.ZERO
	j.rotation.y = atan2(dir.x, dir.z)
	j.tete.rotation.x = atan2(n.global_position.y + 1.6 - j.tete.global_position.y, 1.8)

func _choix(sortie: String, nom: String, pnj: Node3D) -> void:
	var d: Control = monde.dialogue
	d.engager(pnj)
	await _attendre(0.3)
	for k in 80:
		if d._choix_vis or not d._ouvert:
			break
		d._texte.visible_characters = d._texte.text.length()
		d._t = 99.0
		await process_frame
		if d._choix_vis or not d._ouvert:
			break
		d._suite()
		await process_frame
	d._t = 99.0
	d._texte.visible_characters = d._texte.text.length()
	await _photo(sortie, nom)
	print("OPTIONS ", nom, " ", d._options.map(func(o: Dictionary) -> String: return String(o["texte"])))
	d._fermer()
	await _attendre(0.4)

func _lancer() -> void:
	await _attendre(7.0)
	var sortie := _arg("sortie", "/tmp")
	var pre := _arg("prefixe", "x")
	DirAccess.make_dir_recursive_absolute(sortie)
	var j: CharacterBody3D = monde.joueur
	j.mains.visible = false
	monde.cycle.heure = 12.0
	monde.cycle._process(0.0)
	j.vie_max = 100000.0
	j.vie = 100000.0
	for onglet in ["quetes", "personnage"]:
		monde.inventaire_ui.ouvrir(onglet)
		await _photo(sortie, "%s_menu_%s" % [pre, onglet])
		monde.inventaire_ui.fermer()
		await _attendre(0.4)
	for id in ["garde", "volva", "chasseuse"]:
		var n := _pnj(id)
		if n == null:
			print("PNJ absent ", id)
			continue
		_devant(j, n)
		await _attendre(1.0)
		await _choix(sortie, "%s_dialogue_%s" % [pre, id], n)
	quit(0)
