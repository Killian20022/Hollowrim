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
	ok(PixelFx.stats().actifs == 3, "v4 impact ténèbres à 2 m : 2 flammes d'ombre + touffe de tentacules (sol)")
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
	# retour exe 10 v2 : par défaut AUCUNE aura PixelFX dans les mains (l'effet original fait main est gardé)
	ok(not PixelFxLoin.AURA_MAINS, "AURA_MAINS = false par défaut")
	PixelFxLoin.aura(main, "feu", 0.8)
	ok(PixelFx.stats().actifs == 0 and not PixelFxLoin.aura_remplace("feu"), "AURA_MAINS = false : feu tenu -> aucun sprite, l'effet original n'est pas remplacé")
	# le code de l'aura PixelFX reste testé, drapeau levé le temps des vérifications
	PixelFxLoin.AURA_MAINS = true
	PixelFxLoin.aura(main, "feu", 0.8)
	ok(PixelFx.stats().actifs == 1, "aura de main feu : 1 sprite")
	PixelFxLoin.aura(main, "feu", 0.0)
	ok(PixelFx.stats().actifs == 0, "aura de main éteinte : sprite rendu")
	for e in ["tenebres", "protection", "soin"]:
		PixelFxLoin.aura(main, e, 1.0)
		ok(PixelFx.stats().actifs == 0, "aura de main %s : aucun PixelFX" % e)
	# retour exe 10 : changer de sort / d'arme ÉTEINT l'aura (une école sans aura, ou "", ne doit plus être ignorée)
	for e in ["tenebres", "", "soin", "glace"]:
		PixelFxLoin.aura(main, "feu", 0.8)
		PixelFxLoin.aura(main, e, 1.0 if e != "" else 0.0)
		var attendu := 1 if e == "glace" else 0
		ok(PixelFx.stats().actifs == attendu and PixelFxLoin.auras_actives() == attendu, "aura feu puis « %s » : %d aura (attendu %d)" % [e, PixelFx.stats().actifs, attendu])
	PixelFxLoin.aura(main, "", 0.0)
	ok(PixelFx.stats().actifs == 0, "mains nues : aura rendue")
	ok(PixelFxLoin.aura_remplace("feu") and PixelFxLoin.aura_remplace("glace") and PixelFxLoin.aura_remplace("electricite") and not PixelFxLoin.aura_remplace("tenebres"), "aura PixelFX seule pour feu, glace, électricité (pas ténèbres)")
	PixelFxLoin.AURA_MAINS = false
	await _flammes_ombre()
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

## Retour exe 10 : flammes d'ombre du rayon noir. Elles bouclent (planche du pack) : vie bornée (<= 5 s), fondu sur la dernière
## seconde (opacité qui baisse, pas de coupure), et un balayage long n'en accumule pas (plafond).
func _flammes_ombre() -> void:
	PixelFx.tout_arreter()
	PixelFxV4._etat = 1
	PixelFxV4._arrivee_t = -10.0
	PixelFxV4.arrivee_rayon(Vector3(0, 0, -6), Vector3.UP)
	var f: PixelFx = PixelFxV4._flammes.back() if not PixelFxV4._flammes.is_empty() else null
	ok(f != null and PixelFxV4.flammes_ombre() == 1, "rayon noir : une flamme d'ombre à l'arrivée")
	var t := 0.0
	var alpha_35 := -1.0
	var alpha_42 := -1.0
	var vivante_39 := false
	var fin := -1.0
	while t < 6.5:
		await process_frame
		t += 1.0 / 60.0
		if f != null and f.en_cours():
			var a: float = (f.get_instance_shader_parameter("teinte") as Vector4).w
			if t >= 3.4 and alpha_35 < 0.0:
				alpha_35 = a
			if t >= 4.2 and alpha_42 < 0.0:
				alpha_42 = a
			if t >= 3.9:
				vivante_39 = true
		elif fin < 0.0:
			fin = t
	ok(vivante_39 and fin > 0.0 and fin <= 5.0, "flamme d'ombre : éteinte à %.2f s (<= 5 s), encore là à 3,9 s" % fin)
	ok(alpha_35 > 0.95 and alpha_42 > 0.05 and alpha_42 < 0.6, "fondu sur la dernière seconde : opacité %.2f à 3,4 s, %.2f à 4,2 s" % [alpha_35, alpha_42])
	# balayage long : 30 s de rayon tenu (une flamme / 0,4 s), le compte reste borné, et tout s'éteint 5 s après
	var pic := 0
	var nees := 0
	t = 0.0
	var k := 0
	while t < 30.0:
		if k % 24 == 0:   # cadence du jeu (1 / 0,4 s), en temps simulé : l'anti-rafale compte en temps réel
			PixelFxV4._arrivee_t = -10.0
			PixelFxV4.arrivee_rayon(Vector3(randf_range(-8, 8), 0, randf_range(-12, -4)), Vector3.UP)
			nees += 1
		k += 1
		await process_frame
		t += 1.0 / 60.0
		pic = maxi(pic, PixelFxV4.flammes_ombre())
	ok(nees >= 70 and pic >= 8, "balayage 30 s : %d flammes nées, jusqu'à %d à la fois" % [nees, pic])
	ok(pic <= PixelFxV4.FLAMME_MAX + 2, "balayage 30 s : au plus %d flammes à la fois (plafond %d)" % [pic, PixelFxV4.FLAMME_MAX])
	t = 0.0
	while t < 5.05:
		await process_frame
		t += 1.0 / 60.0
	ok(PixelFxV4.flammes_ombre() == 0 and PixelFx.stats().actifs == 0, "5 s après le balayage : plus aucune flamme (%d)" % PixelFxV4.flammes_ombre())

