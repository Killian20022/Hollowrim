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
		for k in (75 if _arg("v2") != "" else 60):
			_texte("%s en main  (auras PixelFX actives : %d)" % [e[1], _n_px(["boule_feu", "eclat_glace", "foudre_boule"])])
			await _image()
	# 2. changements d'équipement
	var suite := [["eclat_glace", "boule_feu", "deux sorts"], ["boule_feu", "epee", "sort + épée"], ["vide", "epee", "épée seule"], ["vide", "vide", "mains nues"]]
	if _arg("v2") != "":
		suite = [["eclat_glace", "boule_feu", "deux sorts"], ["arc_electrique", "vide", "sort -> sort"], [RayonNoir.ID, "vide", "ténèbres"], ["boule_feu", "epee", "sort + épée"], ["vide", "epee", "épée seule"], ["vide", "vide", "mains nues"]]
	for e in suite:
		magie.equiper("droite", e[1])
		magie.equiper("gauche", e[0])
		for k in 21:
			_texte("changement -> %s  (auras PixelFX : %d)" % [e[2], _n_px(["boule_feu", "eclat_glace", "foudre_boule"])])
			await _image()
	if _arg("v2") != "":   # v2 (effet de main original gardé) : mains + changements seulement, sans compteurs
		return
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
		var d: Vector3 = c - (j.camera.global_position as Vector3)
		j.rotation.y = atan2(-d.x, -d.z)
		j.tete.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		_texte("rayon noir : balayage  (flammes d'ombre : %d)" % _n_px(["ombre_flammes"]))
		await _image()
	magie.relacher("gauche")
	await _regarder(o + Vector3(0, -1.7, -10.0), 0.3)
	var t := 0.0
	while t < 5.6:
		_texte("relâché, t = %.1f s : flammes d'ombre %d" % [t, _n_px(["ombre_flammes"])])
		await _image()
		t += DT

## Effets PixelFX en cours jouant ces planches (compté sur PixelFx._en_cours : marche aussi sur la base, pour le film « avant »).
func _n_px(noms: Array) -> int:
	var n := 0
	for e in PixelFx._en_cours:
		if e != null and is_instance_valid(e) and e._p != null and noms.has(e._p.nom):
			n += 1
	return n

## --avant : même film sur la base (exe 10), étiqueté.
func _texte(t: String) -> void:
	if l != null and _arg("v2") != "":
		l.text = ""
	elif l != null:
		l.text = "" if t == "" else ("AVANT (exe 10) : " if _arg("avant") != "" else "APRES : ") + t

