extends "res://outils/film_rayon_v3.gd"
## FILM COURT des retours exe 10 (2026-12-02), 1re personne, arène de nuit de film_rayon_v3 :
##   1. feu, glace, électricité tenus en main : l'aura PixelFX SEULE (plus l'ancien effet de main en plus) ;
##   2. changements de sort / d'arme : l'aura est remplacée ou retirée tout de suite (compteur à l'écran) ;
##   3. balayage du rayon noir au sol : flammes d'ombre laissées, qui s'éteignent en fondu au plus 5 s après (compteur à l'écran).
## godot --path . --fixed-fps 30 --write-movie <f.avi> --resolution 640x360 --script res://outils/film_magie_retours.gd -- --nouvelle --paisible

func _film() -> void:
	var hud = s.get("hud")
	if hud != null:
		hud.visible = false
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_constant_override("outline_size", 4)
	l.position = Vector2(8, 336)
	await _site_ouvert()
	var o: Vector3 = j.camera.global_position
	await _regarder(o + Vector3(0, -0.6, -10.0), 0.2)
	magie.equiper("droite", "vide")
	print("DEBUT_SEQUENCE %.3f" % (Engine.get_process_frames() * DT))
	# 1. auras tenues
	for e in [["boule_feu", "feu"], ["eclat_glace", "glace"], ["arc_electrique", "électricité"]]:
		magie.equiper("gauche", e[0])
		for k in 60:
			_texte("%s en main : aura PixelFX seule  (auras actives : %d)" % [e[1], PixelFxLoin.auras_actives()])
			await _image()
	# 2. changements d'équipement
	for e in [["eclat_glace", "boule_feu", "deux sorts"], ["boule_feu", "epee", "sort + épée"], ["vide", "epee", "épée seule"], ["vide", "vide", "mains nues"]]:
		magie.equiper("droite", e[1])
		magie.equiper("gauche", e[0])
		for k in 21:
			_texte("changement -> %s  (auras actives : %d)" % [e[2], PixelFxLoin.auras_actives()])
			await _image()
	# 3. rayon noir : balayage au sol, puis on regarde les flammes s'éteindre
	magie.equiper("gauche", RayonNoir.ID)
	o = j.camera.global_position
	var a := o + Vector3(-6.0, -1.7, -9.0)
	var b := o + Vector3(6.0, -1.7, -11.0)
	await _regarder(a, 0.4)
	magie.appuyer("gauche")
	var n := 90
	for k in n:
		var u := float(k) / float(n - 1)
		var c := a.lerp(b, smoothstep(0.0, 1.0, u))
		var d := c - j.camera.global_position
		j.rotation.y = atan2(-d.x, -d.z)
		j.tete.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		_texte("rayon noir : balayage  (flammes d'ombre : %d)" % PixelFxV4.flammes_ombre())
		await _image()
	magie.relacher("gauche")
	await _regarder(o + Vector3(0, -1.7, -10.0), 0.3)
	var t := 0.0
	while t < 5.6:
		_texte("relâché, t = %.1f s : flammes d'ombre %d (plus aucune à 5 s)" % [t, PixelFxV4.flammes_ombre()])
		await _image()
		t += DT
