extends SceneTree
## Test sans fenêtre de PixelFX v3 (magie) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx_magie.gd -- --pixelfx
## - les planches de PixelFxMagie.CATALOGUE se chargent ; - zones / réactions / décharges / chaînes ne jouent que feu, glace, électricité, soin ;
## - EXCLUSIONS : protection, esprit (force) ne déclenchent JAMAIS de PixelFX ; v4 (2026-12-01) : l'exclusion « ombre » est LEVÉE (shadow du pack) ; - --sans-pixelfx / actif=false coupe tout ;
## - le gain de lieu reste dans [1 ; GAIN_MAX] ; - rien ne fuit après les effets.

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

func _lancer() -> void:
	racine = Node3D.new()
	root.add_child(racine)
	current_scene = racine
	var cam := Camera3D.new()
	racine.add_child(cam)
	cam.current = true
	await _frames(2)
	ok(PixelFxLoin.actif(), "PixelFxLoin actif (--pixelfx)")
	for nom: String in PixelFxMagie.CATALOGUE.keys():
		var p := PixelFx.charger(nom)
		ok(p != null and p.cadres.size() > 0 and PixelFx.existe(nom), "planche magie %s chargée (%d cases)" % [nom, p.cadres.size() if p != null else 0])
	var loin := Vector3(0, 0, -15)
	var proche := Vector3(0, 0, -2)
	# écoles reprises
	for e in ["feu", "glace", "electricite", "soin"]:
		var k := PixelFxMagie.zone(e, loin, 2.0, 2.0)
		ok(k > 0.95 and PixelFx.stats().actifs > 0, "zone %s à 15 m : PixelFX joué (poids %.2f)" % [e, k])
		PixelFx.tout_arreter()
		ok(PixelFxMagie.zone(e, proche, 2.0, 2.0) < 0.05 and PixelFx.stats().actifs > 0, "zone %s à 2 m : PixelFX joué aussi (passe 3), effet du jeu entier" % e)
		PixelFx.tout_arreter()
	# exclusions (force, protection) ; l'ombre est reprise depuis v4
	for e in ["protection", "esprit"]:
		var k2 := PixelFxMagie.zone(e, loin, 2.0, 2.0)
		ok(PixelFx.stats().actifs == 0 and k2 >= 0.0, "EXCLUSION zone %s : aucun PixelFX" % e)
		ok(not PixelFxLoin.IMPACT.has(e) and not PixelFxLoin.PROJECTILE.has(e), "EXCLUSION %s : ni impact ni projectile PixelFX" % e)
	ok(PixelFxV4.actif(), "PixelFxV4 actif (--pixelfx)")
	PixelFxMagie.zone("tenebres", loin, 2.6, 2.0)
	ok(PixelFx.stats().actifs >= 3, "v4 zone ténèbres : tentacules et mains (%d sprites)" % PixelFx.stats().actifs)
	PixelFx.tout_arreter()
	ok(PixelFxLoin.STATUT.has("corruption") and PixelFxLoin.STATUT.has("gel") and not PixelFxLoin.ENCHANT.has("tenebres"), "v4 : statut corruption repris ; enchant ombre non repris")
	for r in ["cristaux_corrompus", "flammes_obscures", "arcs_violets"]:
		ok(PixelFxMagie.reaction(r, loin, 2.0) > 0.95 and PixelFx.stats().actifs > 0, "v4 réaction %s (ombre) : PixelFX joué" % r)
		PixelFx.tout_arreter()
	PixelFxLoin.impact("tenebres", proche, Vector3.UP, 1.0)
	ok(PixelFx.stats().actifs == 4, "v4 impact ténèbres à 2 m : 3 flammes d'ombre + touffe de tentacules (sol)")
	PixelFx.tout_arreter()
	# v4 foudre de zone : 4 à 6 éclairs décalés
	PixelFxMagie.zone("electricite", loin, 3.0, 2.4)
	var nz: int = PixelFx.stats().actifs
	ok(nz >= 4 and nz <= 6, "v4 zone d'électricité : %d éclairs (4 à 6)" % nz)
	PixelFx.tout_arreter()
	# v4 foudre sur un corps : arcs le long du squelette + zap + étincelles, flash de silhouette rendu ensuite
	var corps := Node3D.new()
	var sq := Skeleton3D.new()
	corps.add_child(sq)
	var prec := -1
	for i in 8:
		sq.add_bone("os%d" % i)
		if prec >= 0:
			sq.set_bone_parent(i, prec)
		sq.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0)))
		prec = i
	sq.reset_bone_poses()
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	corps.add_child(mi)
	corps.add_to_group("ennemis")
	racine.add_child(corps)
	corps.global_position = Vector3(0, 0, -4)
	await _frames(2)
	ok(PixelFxV4.segments(corps).size() >= 6, "v4 segments de squelette : %d os utilisables" % PixelFxV4.segments(corps).size())
	PixelFxLoin.impact("electricite", Vector3(0, 1.0, -4), Vector3.UP, 1.0)
	ok(PixelFx.stats().actifs >= 6, "v4 impact d'électricité sur un corps : arcs + zap + étincelles (%d sprites)" % PixelFx.stats().actifs)
	ok(mi.material_overlay != null, "v4 flash de silhouette posé")
	await create_timer(0.4).timeout
	ok(mi.material_overlay == null, "v4 flash retiré, matériau d'origine rendu")
	PixelFx.tout_arreter()
	corps.queue_free()
	PixelFxV4._etat = 0
	PixelFxMagie.zone("tenebres", loin, 2.6, 2.0)
	ok(PixelFx.stats().actifs == 0, "--sans-v4 : plus de ténèbres PixelFX (état du jeu d'avant)")
	PixelFxV4._etat = 1
	for r in ["vapeur", "decharge", "decharge_incendiaire"]:
		ok(PixelFxMagie.reaction(r, loin, 2.0) > 0.95 and PixelFx.stats().actifs > 0, "réaction %s : PixelFX joué" % r)
		PixelFx.tout_arreter()
	# passe 3 : PixelFX de près aussi (impact, réaction, main), jamais ombre / force / protection
	for e in ["feu", "glace", "electricite", "soin"]:
		PixelFxLoin.impact(e, proche, Vector3.UP, 1.0)
		ok(PixelFx.stats().actifs > 0, "impact %s à 2 m : PixelFX joué" % e)
		PixelFx.tout_arreter()
	for e in ["protection", "force"]:
		PixelFxLoin.impact(e, proche, Vector3.UP, 1.0)
		ok(PixelFx.stats().actifs == 0, "EXCLUSION impact %s à 2 m" % e)
	var main := Node3D.new()
	racine.add_child(main)
	PixelFxLoin.aura(main, "feu", 0.8)
	ok(PixelFx.stats().actifs == 1, "aura de main feu : 1 sprite")
	PixelFxLoin.aura(main, "feu", 0.0)
	ok(PixelFx.stats().actifs == 0, "aura de main éteinte : sprite rendu")
	for e in ["tenebres", "protection", "soin"]:
		PixelFxLoin.aura(main, e, 1.0)
		ok(PixelFx.stats().actifs == 0, "aura de main %s : aucun PixelFX" % e)
	PixelFxMagie.decharge("tenebres", loin, 1.0)
	ok(PixelFx.stats().actifs == 0, "décharge ténèbres : rien (pas d'éclair du ciel)")
	PixelFxMagie.decharge("electricite", loin, 1.0)
	ok(PixelFx.stats().actifs == 1, "décharge électrique : 1 éclair du ciel")
	PixelFx.tout_arreter()
	var pts: Array[Vector3] = [Vector3(0, 1, -14), Vector3(2, 1, -15), Vector3(-2, 1, -16)]
	PixelFxMagie.chaine("tenebres", pts)
	ok(PixelFx.stats().actifs == 0, "EXCLUSION chaîne ténèbres")
	PixelFxMagie.chaine("electricite", pts)
	ok(PixelFx.stats().actifs == 2, "chaîne électrique : une onde par cible touchée (hors départ)")
	PixelFx.tout_arreter()
	# gain de lieu
	var g := PixelFxLoin.gain_lieu()
	ok(g >= 1.0 and g <= PixelFxLoin.GAIN_MAX, "gain de lieu %.2f dans [1 ; %.1f]" % [g, PixelFxLoin.GAIN_MAX])
	# interrupteur
	PixelFx.actif = false
	ok(PixelFxMagie.zone("feu", loin, 2.0, 2.0) == 0.0, "PixelFx.actif = false : zone coupée")
	PixelFx.actif = true
	await _frames(4)
	print("STATS ", PixelFx.stats())
	print("TEST_PIXELFX_MAGIE ", "OK" if echecs == 0 else "%d ECHEC(S)" % echecs)
	quit(0 if echecs == 0 else 1)
