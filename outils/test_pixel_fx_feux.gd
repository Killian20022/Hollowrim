extends SceneTree
## Test sans fenêtre de PixelFX FEUX (scripts/fx/pixel_fx_feux.gd, docs/PIXELFX.md « Feux »), fx/feux_pixel :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx_feux.gd -- --pixelfx
## - planches des 4 types : PNG + JSON, cases dans la texture, pivot dans le cadre, monde / feu / sans_gain ;
## - types d'après l'échelle (bougie < 0,6 ; torche < 1,65 ; brasero au-delà) ;
## - sources : seules les plus proches (et à portée) ont un sprite, au plus MAX_SPRITES, sans jamais voler la place des sorts ;
## - l'ancienne flamme est masquée (calques 0) quand PixelFX feux est actif, rendue à `--sans-pixelfx-feux` / option coupée ;
## - témoin invisible (torche rangée, brasero éteint) : pas de sprite ; sprite recyclé (cle) sans mélange entre sources ;
## - sprite d'une torche tenue qui suit son parent ; départs décalés (t0) ; pas de gain de lieu.

var echecs := 0
var racine: Node3D
var cam: Camera3D

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _init() -> void:
	_lancer.call_deferred()

func _frames(n: int) -> void:
	for k in n:
		await process_frame

func _flamme_ancienne(parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	mi.position = pos
	parent.add_child(mi)
	return mi

func _lancer() -> void:
	racine = Node3D.new()
	root.add_child(racine)
	current_scene = racine
	cam = Camera3D.new()
	racine.add_child(cam)
	cam.current = true
	await _frames(2)
	var voulu := not OS.get_cmdline_user_args().has("--sans-pixelfx-feux")
	ok(PixelFxFeux.actif() == voulu, "interrupteur : PixelFxFeux.actif() = %s" % voulu)
	# ---- planches
	for nom: String in PixelFxFeux.CATALOGUE.keys():
		var p := PixelFx.charger(nom)
		ok(p != null, "planche %s chargée" % nom)
		if p == null:
			continue
		ok(p.monde and p.feu and p.sans_gain, "%s : caméra du monde, plafond feux, sans gain de lieu" % nom)
		# langues du feu de camp (passe 3, outils/gen_langues_feu.gd) : boucle courte de 8 images
		ok(p.cadres.size() >= (6 if nom.begins_with("feu_langue_") else 24) and p.boucle, "%s : %d cases, boucle" % [nom, p.cadres.size()])
		ok(p.pivot.x >= 0 and p.pivot.y >= 0 and p.pivot.x <= p.taille.x and p.pivot.y <= p.taille.y, "%s : pivot %s dans le cadre %s" % [nom, p.pivot, p.taille])
		var dans := true
		for c in p.cadres:
			dans = dans and c.x >= 0.0 and c.y >= 0.0 and c.x + c.z <= 1.0 and c.y + c.w <= 1.0
		ok(dans, "%s : toutes les cases dans la texture" % nom)
		ok(p.pivot.y > p.taille.y * 0.5, "%s : pivot au pied de la flamme (braises au-dessus)" % nom)
	ok(PixelFxFeux.type_de(0.4) == "bougie" and PixelFxFeux.type_de(1.0) == "torche" and PixelFxFeux.type_de(1.5) == "torche" and PixelFxFeux.type_de(2.4) == "brasero", "types d'après l'échelle")
	ok(PixelFx.charger("feu_torche").mat.get_shader_parameter("eclat") == 1.1, "éclat de base 1,1")
	if not voulu:
		print("(mode --sans-pixelfx-feux : le reste vérifie que rien ne change)")
	# ---- sources : 40 torches en ligne, la caméra à l'origine, qui regarde le long de la ligne (les sources hors champ n'ont pas de sprite : fx/feux_v2)
	cam.look_at(Vector3(40, 0, -4), Vector3.UP)
	var anciens: Array[MeshInstance3D] = []
	for i in 40:
		var mi := _flamme_ancienne(racine, Vector3(float(i) * 2.0, 0.0, -4.0))
		anciens.append(mi)
		PixelFxFeux.poser(racine, mi.position, 1.0, [mi])
	await _frames(40)
	var st := PixelFxFeux.stats()
	print("  stats ", st)
	if voulu:
		var portee := float(PixelFxFeux.TYPES["torche"]["portee"])
		var attendu := 0
		for i in 40:
			if sqrt(pow(float(i) * 2.0, 2.0) + 16.0) <= portee:
				attendu += 1
		attendu = mini(attendu, PixelFxFeux.MAX_SPRITES)
		ok(int(st["sprites"]) == attendu, "40 torches (2 m d'écart, portée %.0f m, plafond testé plus bas) : %d sprites, %d attendus (plafond %d)" % [portee, int(st["sprites"]), attendu, PixelFxFeux.MAX_SPRITES])
		ok(anciens[0].layers == 0 and anciens[39].layers == 0, "anciennes flammes masquées (calques 0)")
		ok(anciens[0].visible, "sa visibilité logique est intacte (le jeu la commande)")
		var plus_proche_ok := true
		for fx: PixelFx in racine.find_children("*", "PixelFx", true, false):
			if fx.is_visible_in_tree() and fx.global_position.length() > 2.0 * PixelFxFeux.MAX_SPRITES + 2.0:
				plus_proche_ok = false
		ok(plus_proche_ok, "seules les plus proches ont un sprite")
		# les sorts gardent leur place : on remplit MAX_ACTIFS d'effets de combat pendant que 24 flammes brûlent
		var sorts := 0
		for i in PixelFx.MAX_ACTIFS + 5:
			if PixelFx.jouer("boule_feu", Vector3(0, 1, -3), {"boucle": true}) != null:
				sorts += 1
		ok(sorts == PixelFx.MAX_ACTIFS, "les flammes ne prennent pas la place des sorts (%d/%d)" % [sorts, PixelFx.MAX_ACTIFS])
		for fx: PixelFx in racine.find_children("*", "PixelFx", true, false):
			if fx.cle == 0:
				fx.arreter()
		# départs décalés
		var t0s := {}
		for fx: PixelFx in racine.find_children("*", "PixelFx", true, false):
			if fx.cle != 0:
				t0s[snappedf(fx._t, 0.05)] = true
		ok(t0s.size() > 3, "départs décalés (%d phases différentes)" % t0s.size())
		# la caméra recule : plus rien à portée -> aucun sprite
		cam.global_position = Vector3(0, 0, 400)
		await _frames(40)
		ok(int(PixelFxFeux.stats()["sprites"]) == 0, "caméra à 400 m : plus aucun sprite")
		cam.global_position = Vector3.ZERO
		await _frames(40)
		ok(int(PixelFxFeux.stats()["sprites"]) == attendu, "retour : %d sprites" % int(PixelFxFeux.stats()["sprites"]))
		# témoin éteint (brasero du mécanisme, torche rangée) : le sprite part
		for i in 10:
			anciens[i].visible = false
		await _frames(40)
		var vus := 0
		for fx: PixelFx in racine.find_children("*", "PixelFx", true, false):
			if fx.cle != 0 and fx.en_cours() and fx.global_position.x < 19.0:
				vus += 1
		ok(vus == 0, "flammes éteintes (visible = false) : aucun sprite sur elles")
		for i in 10:
			anciens[i].visible = true
		# option coupée : les anciennes flammes reviennent, les sprites s'arrêtent
		PixelFxLoin.regler(false)
		await _frames(40)
		ok(anciens[3].layers == 1 and anciens[30].layers == 1, "option coupée : anciennes flammes rendues (calques 1)")
		ok(int(PixelFxFeux.stats()["sprites"]) == 0, "option coupée : aucun sprite")
		PixelFxLoin.regler(true)
		await _frames(40)
		ok(anciens[3].layers == 0 and int(PixelFxFeux.stats()["sprites"]) == attendu, "option remise : sprites et masque de retour")
		# torche tenue : le sprite suit son porteur
		var porteur := Node3D.new()
		racine.add_child(porteur)
		porteur.position = Vector3(0, 0, -1.5)
		var pil := Node3D.new()
		porteur.add_child(pil)
		var fl := _flamme_ancienne(pil, Vector3.ZERO)
		PixelFxFeux.poser(pil, Vector3.ZERO, 0.38, [fl], {"type": "torche", "ratio": 0.38, "temoin": pil, "mobile": true})
		await _frames(40)
		var mien: PixelFx = null
		for fx: PixelFx in racine.find_children("*", "PixelFx", true, false):
			if fx._suit == pil:
				mien = fx
		ok(mien != null, "torche tenue : un sprite sur le pilote")
		if mien != null:
			porteur.position = Vector3(1.0, 0.5, -1.5)
			await _frames(3)
			ok(mien.global_position.distance_to(pil.global_position) < 0.05, "torche tenue : le sprite suit (écart %.3f m)" % mien.global_position.distance_to(pil.global_position))
			ok(absf(mien.scale.x - 0.38) < 0.01, "torche tenue : taille 0.38")
			var cle_pil := mien.cle
			pil.visible = false   # torche rangée
			await _frames(40)
			ok(not mien.en_cours() or mien.cle != cle_pil, "torche rangée : le sprite est rendu")
		PixelFxFeux.vider()
		await _frames(5)
		ok(anciens[0].layers == 1, "vider() : anciennes flammes rendues")
	else:
		ok(int(st["sprites"]) == 0, "coupé : aucun sprite")
		ok(anciens[0].layers == 1 and anciens[20].layers == 1, "coupé : anciennes flammes intactes")
	# ---- pas de fuite
	PixelFx.tout_arreter()
	await _frames(5)
	print("ECHECS ", echecs)
	quit(1 if echecs > 0 else 0)
