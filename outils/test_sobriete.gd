extends SceneTree
## Test sans fenêtre de la SOBRIÉTÉ des effets (fx/sobriete_1202, docs/PIXELFX.md « Sobriété ») :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_sobriete.gd
## Les effets coupés ne posent plus rien (aucun sprite PixelFX, aucune gerbe) ; les effets gardés jouent encore.

var echecs := 0
var racine: Node3D

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _init() -> void:
	_lancer.call_deferred()

func _frames(n: int) -> void:
	for k in n:
		await process_frame

func _actifs() -> int:
	return int(PixelFx.stats()["actifs"])

func _zero(nom: String, f: Callable) -> void:
	PixelFx.tout_arreter()
	await _frames(1)
	var e0 := GerbePixels.emissions
	f.call()
	await _frames(2)
	ok(_actifs() == 0 and GerbePixels.emissions == e0, "coupé : %s (sprites %d, gerbes %d)" % [nom, _actifs(), GerbePixels.emissions - e0])

func _lancer() -> void:
	racine = Node3D.new()
	root.add_child(racine)
	current_scene = racine
	var cam := Camera3D.new()
	racine.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.7, 6)
	await _frames(2)
	ok(PixelFx.actif and PixelFxMonde.actif() and PixelFxCreatures.actif() and PixelFxPickups.actif(), "PixelFX actif par défaut")
	var p := Vector3(0, 0, 0)
	# ---- coupés
	await _zero("bouffée de neige d'un pas", func() -> void: PixelFxMonde.neige(p, 1.0))
	await _zero("poussière de casse", func() -> void: PixelFxMonde.poussiere(p, 0.9))
	await _zero("nuage de gravats", func() -> void: PixelFxMonde.pierre(p, 1.0))
	await _zero("poussière de pas en crypte", func() -> void: PixelFxMonde.crypte(p, 1.0))
	await _zero("éclat doré du butin", func() -> void: PixelFxCreatures.butin(p))
	await _zero("étincelles de coffre", func() -> void: PixelFxPickups.coffre(p, "unique", true))
	var corps := Node3D.new()
	racine.add_child(corps)
	await _zero("réveil du draugr", func() -> void: PixelFxCreatures.reveil(corps))
	var bete := Node3D.new()
	racine.add_child(bete)
	for k in 20:   # une bête qui court à 8 m/s
		bete.position.x += 8.0 / 60.0
		PixelFxCreatures.bete(bete, 1.0 / 60.0)
		await process_frame
	ok(not bete.has_meta("_pfxc") and _actifs() == 0, "coupé : poussière de course des bêtes (aucun suivi par image)")
	ok(not EffetsSol.GERBE_PAS and not EffetsSol.GERBE_MARCHEURS, "coupé : gerbes de neige des pas (joueur, avatars, bêtes, ennemis)")
	for m in ["bois", "pierre", "poterie", "verre"]:
		var n := roundf(float(GerbePixels.MATIERES[m]["n"]) * CasseObjets.force_casse(m, 1.5))
		ok(n <= 3.0, "casse %s : %d éclats de gerbe (<= 3)" % [m, int(n)])
	ok(not CasseObjets.POUSSIERE_CASSE_ACTIF, "coupé : gerbe de poussière au pied d'une casse")
	# ---- mort d'une créature (retour utilisateur : « enlève les effets pixel, laisse juste la poussière »)
	ok(not PixelFxCreatures.MORT_SORT_ACTIF and not PixelFxCreatures.AME_ACTIF and not PixelFxCreatures.MORT_ECLAT_ACTIF, "mort : embrasement / givre / âme / éclat du coup qui tue coupés")
	for cas in [["draugr", "", "épée"], ["draugr", "feu", "feu"], ["loup", "glace", "glace"], ["os", "", "épée (squelette)"]]:
		PixelFx.tout_arreter()
		await _frames(1)
		var mort := Node3D.new()
		racine.add_child(mort)
		PixelFxCreatures.mort(mort, null, String(cas[0]), {"info": {"ecole": cas[1]}}, "legere")
		var noms := {}
		for k in 90:   # 1,5 s : tout ce que la mort pose est parti
			await process_frame
			for f in PixelFx._en_cours:
				if is_instance_valid(f) and f._p != null:
					noms[f._p.nom] = true
		ok(noms.keys() == ["poussiere_os"], "mort %s par %s : seulement la poussière au sol (%s)" % [cas[0], cas[2], ", ".join(noms.keys())])
		mort.queue_free()
	# ---- gardés
	PixelFx.tout_arreter()
	await _frames(1)
	PixelFxMonde.tombe(p, 1.0)
	ok(_actifs() == 1, "gardé : poussière de la herse qui se lève (%d)" % _actifs())
	PixelFx.tout_arreter()
	await _frames(1)
	PixelFxCreatures.respawn(p)
	ok(_actifs() >= 1, "gardé : colonne de réapparition (%d)" % _actifs())
	PixelFx.tout_arreter()
	await _frames(1)
	ok(PixelFxCreatures.poudre(p, 30) and _actifs() >= 1, "gardé : nuage de l'impact du dragon")
	PixelFx.tout_arreter()
	await _frames(1)
	var l := PixelFxPickups.lueur(corps, "rare")
	ok(l != null, "gardé : lueur au sol d'un corps à butin rare")
	ok(PixelFxPickups.lueur(corps, "commun") == null, "commun : pas de lueur")
	PixelFx.tout_arreter()
	print("RESULTAT : ", "ECHEC (%d)" % echecs if echecs > 0 else "OK")
	quit(1 if echecs > 0 else 0)
