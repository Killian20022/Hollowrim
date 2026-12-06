extends SceneTree
## Lot CORR K (2026-12-06) : preuves AVANT / APRÈS des coups épée coup 3, claymore coup 1 (c2_a) et sprint à deux mains.
## Un seul script, mêmes entrées avant et après (il ne cite rien de propre aux correctifs).
##   godot --path . --fixed-fps 60 --resolution 1280x720 [--write-movie f.avi] --script res://outils/captures_coups_1206.gd --
##         --nouvelle --seq=combo|combo4|poses --arme=<id> --vue=fps|tps --sortie=<dossier> --nom=<fichier> [--coup=3] [--titre=AVANT]
## combo : n clics espacés de 0,75 s sur le mannequin à 1,7 m ; planche de 16 images (une toutes les 3 images de jeu) du coup `coup`.
## poses : repos / garde / sprint tenus (pose figée), planche 3 vignettes + écart des poings (mesure comme test_arme_deux_mains).
const SCENE := preload("res://scenes/test_combat.tscn")
const DT := 1.0 / 60.0
const ORIGINE := Vector3(-12.0, 0.0, 6.0)

var s: Node3D
var j: CharacterBody3D
var mains: Node3D
var l: Label
var _texte := ""
var _vignettes: Array[Image] = []
var _legendes: Array[String] = []
var _capture := false

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _etiquette(parent: Node) -> void:
	var calque := CanvasLayer.new()
	calque.layer = 60
	parent.add_child(calque)
	l = Label.new()
	l.add_theme_font_override("font", Palette.police())
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.position = Vector2(10, 680)
	calque.add_child(l)

func _images(n: int) -> void:
	for i in n:
		j.vigueur = j.vigueur_max
		l.text = "%s — %s" % [_arg("titre", ""), _texte]
		await process_frame

## Prend une vignette (vue entière réduite) si la capture est active.
func _prendre(legende: String) -> void:
	var im := root.get_texture().get_image()
	im.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	_vignettes.append(im)
	_legendes.append(legende)

func _planche(colonnes: int, chemin: String) -> void:
	if _vignettes.is_empty():
		return
	var lignes := ceili(float(_vignettes.size()) / colonnes)
	var w := 480
	var h := 270
	var out := Image.create(colonnes * w, lignes * h, false, Image.FORMAT_RGB8)
	out.fill(Color.BLACK)
	for i in _vignettes.size():
		var im := _vignettes[i]
		im.convert(Image.FORMAT_RGB8)
		out.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % colonnes) * w, (i / colonnes) * h))
	out.save_png(chemin)
	var f := FileAccess.open(chemin.get_basename() + "_legendes.txt", FileAccess.WRITE)
	f.store_string("\n".join(_legendes))
	f.close()
	print("PLANCHE ", chemin)

func _go() -> void:
	RetourCoups.arret_actif = false
	RetourImpact.arret_actif = false
	RetourImpact.muet = true
	s = SCENE.instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	root.add_child(s)
	j = s.joueur
	mains = j.mains
	_etiquette(s)
	var tps := _arg("vue", "fps") == "tps"
	if tps:
		j.basculer_vue(true)
	var sortie := _arg("sortie", "C:/Users/lopezk19/Jeux/captures/coups_1206")
	var nom := _arg("nom", "capture")
	var arme := _arg("arme", "epee_metal")
	DirAccess.make_dir_recursive_absolute(sortie)
	for i in 10:
		await process_frame
	mains.equipement.equiper("droite", CatalogueArmes.donnees(arme) if CatalogueArmes.connu(arme) else load("res://data/armes/%s.tres" % arme))
	s.placer_joueur(ORIGINE, 0.0, 0.0)
	s.mannequin.global_position = ORIGINE + Vector3(0, 0, -1.7)
	if tps:
		j.camera_tp.recaler()
	mains.combat.forcer(EtatCombat.REPOS)
	mains.entrees.relacher()
	mains._combo = 0
	mains._depuis_coup = 9.0
	_texte = "repos"
	await _images(60)
	match _arg("seq", "combo"):
		"combo":
			var cible := int(_arg("coup", "3"))
			for k in cible:
				_texte = "coup %d" % (k + 1)
				mains.entrees.appuyer()
				await _images(3)
				mains.entrees.relacher()
				if k == cible - 1:
					# 16 vignettes, une toutes les 3 images de jeu, depuis le clic
					for v in 16:
						await _images(3)
						var clip: String = mains._clip
						_prendre("%s coup %d t=%.2f s clip %s" % [_arg("titre", ""), cible, (v + 1) * 3 * DT, clip])
					await _images(40)
				else:
					await _images(int(0.75 / DT) - 3)
			await _planche(4, "%s/%s.png" % [sortie, nom])
		"combo4":
			# LOT CORR K3 : le combo complet (4 clics espacés de 0,75 s) ; 4 vignettes par coup (à 0,10 / 0,23 / 0,37 / 0,57 s du clic),
			# une ligne par coup -> planche 4 colonnes x 4 lignes
			for k in 4:
				_texte = "coup %d" % (k + 1)
				mains.entrees.appuyer()
				await _images(3)
				mains.entrees.relacher()
				var passe := 3
				for cible_img in [6, 14, 22, 34]:
					await _images(cible_img - passe)
					passe = cible_img
					_prendre("%s coup %d t=%.2f s clip %s" % [_arg("titre", ""), k + 1, passe * DT, mains._clip])
				await _images(int(0.75 / DT) - passe)
			await _planche(4, "%s/%s.png" % [sortie, nom])
		"poses":
			for p in ["repos_2m:0.0", "garde_2m:0.0", "sprint_2m:0.0"]:
				_texte = p
				mains._pose_figee = p
				await _images(50)
				var poing_g: Vector3 = mains._accroche_g.global_transform * mains.PRISE_G.origin
				var poing_d: Vector3 = mains._accroche_d.global_transform * (mains.PRISE_D * Vector3(0.0, mains._milieu_d, 0.0))
				var axe: Vector3 = (mains.global_transform.basis * mains.pivot_epee.transform.basis.y).normalized()
				var dy := (poing_d - poing_g).dot(axe)
				print("MESURE %s %s %s : poings écartés de %.1f cm le long de la lame" % [arme, _arg("vue", "fps"), p, dy * 100.0])
				_prendre("%s %s : poings écartés %.1f cm" % [_arg("titre", ""), p, dy * 100.0])
			mains._pose_figee = ""
			await _planche(3, "%s/%s.png" % [sortie, nom])
	quit(0)
