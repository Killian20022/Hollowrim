extends SceneTree
## Captures 1re et 3e personne : épée + bouclier, puis claymore (et grand marteau) prise AVEC le bouclier au bras, garde,
## coup, retour à l'épée (le bouclier revient). Régression exe 10 « bouclier resté en main avec la claymore » (2026-12-02).
##   godot --path . --resolution 960x540 --script res://outils/captures_bouclier_deux_mains.gd -- --nouvelle --sortie=<dossier> [--jour=1]
## Une image par étape et par vue (1p_*, 3p_*) + planche.png (4 colonnes).
const DT := 1.0 / 30.0
const ETAPES := [
	["a_epee_bouclier", "epee", ""],
	["b_claymore_depuis_bouclier", "claymore", ""],
	["c_claymore_garde", "claymore", "garde"],
	["d_claymore_coup", "claymore", "coup"],
	["e_grand_marteau", "grand_marteau", ""],
	["f_retour_epee_bouclier", "epee", ""],
]

var s: Node
var j: CharacterBody3D
var mg: Node

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _attendre(sec: float) -> void:
	for i in maxi(1, roundi(sec / DT)):
		j.mana = j.mana_max
		await process_frame

func _image() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func _go() -> void:
	s = load("res://scenes/test_combat.tscn").instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""} if _arg("jour", "") != "" else {"draugr": "aucun", "sans-aide": "", "nuit": ""}
	root.add_child(s)
	j = s.joueur
	mg = j.mains.magie
	mg.eq.apprendre_tout()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	s.mannequin.visible = false
	s.mannequin.process_mode = Node.PROCESS_MODE_DISABLED
	s.hud.visible = false
	var dossier := _arg("sortie", "res://captures/bouclier_deux_mains")
	DirAccess.make_dir_recursive_absolute(dossier)
	await _attendre(1.0)
	var imgs: Array[Image] = []
	for vue in ["1p", "3p"]:
		j.basculer_vue(vue == "3p")
		s.placer_joueur(Vector3(0, 0, 6.0), 0.0, -6.0)
		if vue == "3p":
			j.camera_tp.set("_orbite", deg_to_rad(150.0))
			j.camera_tp.recaler()
		for e in ETAPES:
			if String(e[0]).begins_with("a_"):
				mg.equiper("droite", "epee")
				mg.equiper("gauche", "bouclier")
			else:
				mg.equiper("droite", String(e[1]))
			await _attendre(1.2)
			match String(e[2]):
				"garde":
					j.mains.entrees.forcer_garde(5.0)
					await _attendre(0.9)
				"coup":
					j.mains.entrees.appuyer()
					await _attendre(0.05)
					j.mains.entrees.relacher()
					await _attendre(0.32)
			var img := await _image()
			var nom := "%s_%s" % [vue, e[0]]
			img.save_png(dossier.path_join(nom + ".png"))
			var b1: Node3D = j.mains.get("_modele_gauche")
			var b3: Node3D = j.corps.mains_tps.get("_objet_g")
			print("%s : gauche=%s, bouclier 1P %s, 3P %s" % [nom, mg.eq.categorie("gauche"),
				b1 != null and is_instance_valid(b1) and b1.is_visible_in_tree(), b3 != null and is_instance_valid(b3) and b3.is_visible_in_tree()])
			imgs.append(img)
			j.mains.entrees.relacher()
			await _attendre(0.6)
	# planche : 6 colonnes (étapes) x 2 lignes (1P, 3P), images réduites de moitié
	var w := imgs[0].get_width() / 2
	var h := imgs[0].get_height() / 2
	var planche := Image.create(w * ETAPES.size(), h * 2, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		var im := imgs[i].duplicate() as Image
		im.convert(Image.FORMAT_RGBA8)
		im.resize(w, h, Image.INTERPOLATE_NEAREST)
		planche.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % ETAPES.size()) * w, (i / ETAPES.size()) * h))
	planche.save_png(dossier.path_join("planche.png"))
	print("CAPTURES OK ", dossier)
	quit(0)
