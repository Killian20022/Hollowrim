extends SceneTree
## Test sans fenêtre de PixelFX v3 (magie) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx_magie.gd -- --pixelfx
## - les planches de PixelFxMagie.CATALOGUE se chargent ; - zones / réactions / décharges / chaînes ne jouent que feu, glace, électricité, soin ;
## - EXCLUSIONS : ténèbres, protection, esprit (force) ne déclenchent JAMAIS de PixelFX ; - --sans-pixelfx / actif=false coupe tout ;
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
	# exclusions
	for e in ["tenebres", "protection", "esprit"]:
		var k2 := PixelFxMagie.zone(e, loin, 2.0, 2.0)
		ok(PixelFx.stats().actifs == 0 and k2 >= 0.0, "EXCLUSION zone %s : aucun PixelFX" % e)
		ok(not PixelFxLoin.IMPACT.has(e) and not PixelFxLoin.PROJECTILE.has(e), "EXCLUSION %s : ni impact ni projectile PixelFX" % e)
	ok(not PixelFxLoin.STATUT.has("corruption") and PixelFxLoin.STATUT.has("gel") and not PixelFxLoin.ENCHANT.has("tenebres"), "statut corruption (ombre) et enchant ombre : non repris ; gel repris")
	for r in ["cristaux_corrompus", "flammes_obscures", "arcs_violets"]:
		ok(PixelFxMagie.reaction(r, loin, 2.0) == 0.0 and PixelFx.stats().actifs == 0, "EXCLUSION réaction %s (ombre)" % r)
	for r in ["vapeur", "decharge", "decharge_incendiaire"]:
		ok(PixelFxMagie.reaction(r, loin, 2.0) > 0.95 and PixelFx.stats().actifs > 0, "réaction %s : PixelFX joué" % r)
		PixelFx.tout_arreter()
	# passe 3 : PixelFX de près aussi (impact, réaction, main), jamais ombre / force / protection
	for e in ["feu", "glace", "electricite", "soin"]:
		PixelFxLoin.impact(e, proche, Vector3.UP, 1.0)
		ok(PixelFx.stats().actifs > 0, "impact %s à 2 m : PixelFX joué" % e)
		PixelFx.tout_arreter()
	for e in ["tenebres", "protection", "force"]:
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
	ok(PixelFx.stats().actifs == 0, "EXCLUSION décharge ténèbres")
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
