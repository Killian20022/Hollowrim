extends SceneTree
## Lot J de l'audit technique (HR-053, HR-054, HR-055, HR-101, E-11 partiel) : chaque journal / registre qui grossissait sans fin est
## rempli bien au-delà de sa borne par une boucle d'évènements simulés ; on vérifie la taille max, que les entrées gardées sont les
## plus récentes / encore utiles, et qu'aucune erreur n'apparaît. Sans fenêtre :
##   godot --headless --script res://outils/test_journaux_bornes.gd -- --nouvelle
var echecs := 0
var _vivants_fx: Array = []

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _init() -> void:
	_lancer.call_deferred()

## Garde statique : plus aucun `journal.append(` direct dans les fichiers bornés (tout passe par l'anneau).
func _garde_source() -> void:
	var re := RegEx.create_from_string("(^|[^_A-Za-z0-9])journal\\.append\\(")
	for f in ["res://scripts/combat/elements.gd", "res://scripts/reseau/reseau_sol.gd", "res://scripts/reseau/reseau_projectiles.gd",
			"res://scripts/reseau/pvp_coop.gd", "res://scripts/magie/lanceur_sorts.gd", "res://scripts/magie/ragdoll_esprit.gd",
			"res://scripts/reseau/ragdoll_joueur.gd", "res://scripts/reseau/pvp_victime.gd"]:
		var src := FileAccess.get_file_as_string(f)
		ok(src != "" and re.search(src) == null, "%s : aucun journal.append direct (anneau obligatoire)" % f.get_file())

## Remplit un journal par son vrai point d'entrée `noter` (N = 3 × borne) et vérifie taille + ordre.
func _anneau(nom: String, journal_de: Callable, noter: Callable, maxi: int) -> void:
	(journal_de.call() as Array).clear()
	var n := maxi * 3 + 7
	for i in n:
		noter.call({"i": i})
	var j: Array = journal_de.call()
	ok(j.size() == maxi, "%s : %d évènements -> %d entrées (borne %d)" % [nom, n, j.size(), maxi])
	ok(not j.is_empty() and int(j[-1]["i"]) == n - 1 and int(j[0]["i"]) == n - maxi, "%s : garde les %d plus récentes, dans l'ordre" % [nom, maxi])
	j.clear()

func _palette() -> void:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.4, 0.3))
	var tex := ImageTexture.create_from_image(img)
	var base := Palette.nb_materiaux()
	var r_avant := Palette.rang()
	# apparitions / disparitions : 12 000 matériaux créés puis lâchés (PNJ libéré)
	for i in 12000:
		var _m := Palette.materiau(tex)
	ok(Palette._refs.size() <= maxi(8192, base * 2 + 4096), "Palette : 12 000 matériaux éphémères -> registre de %d entrées (borné)" % Palette._refs.size())
	ok(Palette.nb_materiaux() == base, "Palette : aucun matériau libéré gardé en vie (%d -> %d vivants)" % [base, Palette.nb_materiaux()])
	ok(Palette.rang() == r_avant + 12000, "Palette : rang croissant (%d inscriptions)" % (Palette.rang() - r_avant))
	# matériaux vivants : gardés, retrouvés par rang même après purge, et suivis par la bascule PS1
	var r_garde := Palette.rang()
	var gardes: Array = []
	for i in 50:
		gardes.append(Palette.materiau(tex))
	for i in 9000:
		var _m := Palette.materiau(tex)
	var depuis := Palette.materiaux_depuis(r_garde)
	ok(depuis.size() == 50 and depuis == gardes, "Palette : materiaux_depuis(rang) rend les 50 vivants dans l'ordre après purge (%d)" % depuis.size())
	Palette.regler_ps1(false)
	ok(gardes.all(func(m: ShaderMaterial) -> bool: return float(m.get_shader_parameter("grille")) == 0.0), "Palette : bascule PS1 appliquée aux vivants")
	Palette.regler_ps1(true)
	ok(gardes.all(func(m: ShaderMaterial) -> bool: return float(m.get_shader_parameter("grille")) > 0.0), "Palette : bascule PS1 rétablie")
	ok(Palette.nb_materiaux() == base + 50, "Palette : %d vivants = base + 50" % Palette.nb_materiaux())
	gardes.clear()

func _registres() -> void:
	# projectiles réseau : flèches / sorts suivis puis libérés sans « fin » réseau
	ReseauProjectiles.reinitialiser()
	var vivants: Array = []
	for i in 10:
		var n := Node.new()
		vivants.append(n)
		ReseauProjectiles._suivre("vivant_%d" % i, n)
	for i in 5000:
		var n := Node.new()
		ReseauProjectiles._suivre("x_%d" % i, n)
		n.free()
	ok(ReseauProjectiles._vivants.size() <= 512, "ReseauProjectiles._vivants : 5 000 projectiles libérés -> %d entrées" % ReseauProjectiles._vivants.size())
	ok(vivants.all(func(n: Node) -> bool: return ReseauProjectiles._vivants.values().has(n)), "ReseauProjectiles._vivants : les 10 projectiles vivants sont gardés")
	for n: Node in vivants:
		n.free()
	ReseauProjectiles.reinitialiser()
	# anti-rafale foudre : 20 000 impacts sur des corps différents, 10 ms d'écart
	PixelFxV4._dernier.clear()
	var t := 1000.0
	for i in 20000:
		var c := Node.new()   # vrais ids d'instance (un id inventé ferait lire hors de l'ObjectDB)
		PixelFxV4._en_rafale(c.get_instance_id(), t)
		if i % 2 == 0:
			c.free()           # la moitié des corps libérés, l'autre moitié vivants mais échus (> 0,3 s)
		else:
			_vivants_fx.append(c)
		t += 0.01
	ok(PixelFxV4._dernier.size() <= 512, "PixelFxV4._dernier : 20 000 corps foudroyés -> %d entrées" % PixelFxV4._dernier.size())
	var c7 := Node.new()
	var id7 := c7.get_instance_id()
	ok(not PixelFxV4._en_rafale(id7, t) and PixelFxV4._en_rafale(id7, t + 0.1) and not PixelFxV4._en_rafale(id7, t + 0.45), "PixelFxV4 : anti-rafale 0,3 s inchangé")
	c7.free()
	for c: Node in _vivants_fx:
		c.free()
	_vivants_fx.clear()
	PixelFxV4._dernier.clear()
	# os de foudre par squelette : 1 000 squelettes foudroyés puis libérés
	FoudreV2._os_cache.clear()
	for i in 1000:
		var c := Node3D.new()
		c.add_child(Skeleton3D.new())
		FoudreV2.os_corps(c)
		c.free()
	ok(FoudreV2._os_cache.size() <= 128, "FoudreV2._os_cache : 1 000 squelettes libérés -> %d entrées" % FoudreV2._os_cache.size())
	FoudreV2._os_cache.clear()
	# coups du lanceur (bonus épée après sort) : même purge par ids
	var d := {}
	var nds: Array = []
	for i in 300:
		var n := Node.new()
		d[n.get_instance_id()] = 1.0
		nds.append(n)
	var garde: Node = nds.pop_back()
	for n: Node in nds:
		n.free()
	Bornes.purger_ids(d)
	ok(d.size() == 1 and d.has(garde.get_instance_id()), "Bornes.purger_ids : 299 cibles libérées retirées, la vivante gardée")
	garde.free()
	# cache des formes de SurfaceCorps : formes toutes uniques (morceaux tranchés)
	var avant := SurfaceCorps._cache.duplicate()
	SurfaceCorps._cache.clear()
	var boite := BoxMesh.new()
	for i in 1500:
		SurfaceCorps._echantillons("forme_unique_%d" % i, boite)
	ok(SurfaceCorps._cache.size() == SurfaceCorps.CACHE_MAX and SurfaceCorps._cache.has("forme_unique_1499") and not SurfaceCorps._cache.has("forme_unique_0"),
		"SurfaceCorps._cache : 1 500 formes uniques -> %d (plafond %d, les plus anciennes oubliées)" % [SurfaceCorps._cache.size(), SurfaceCorps.CACHE_MAX])
	SurfaceCorps._cache = avant

func _sauvegarde() -> void:
	ButinTables.reinitialiser()
	ButinTables.piller("lache:1_1")                    # sac lâché vidé : inutile
	ButinTables.piller("lache:2_2")                    # sac lâché encore plein : repose au chargement
	ButinTables.restes["lache:2_2"] = {"pain": 1}
	ButinTables.corps["lache:2_2"] = {"pos": [0, 0, 0], "nom": "Sac", "modele": {}}
	ButinTables.piller("coffre_halle_1")               # coffre ouvert : sa marque reste (pas de nouveau tirage)
	var e := ButinTables.exporter()
	var p: Array = e["pilles"]
	ok(not p.has("lache:1_1") and p.has("lache:2_2") and p.has("coffre_halle_1"), "sauvegarde : sac lâché vidé non exporté, sac plein et coffre gardés %s" % str(p))
	ButinTables.reinitialiser()
	ButinTables.importer(e)
	ok(ButinTables.est_pille("lache:2_2") and ButinTables.est_pille("coffre_halle_1") and ButinTables.a_reste("lache:2_2"), "sauvegarde : aller-retour exporter/importer cohérent")
	ButinTables.reinitialiser()

func _lancer() -> void:
	_garde_source()
	_anneau("Elements.journal", func() -> Array: return Elements.journal, Elements._noter, Elements.JOURNAL_MAX)
	_anneau("ReseauSol.journal", func() -> Array: return ReseauSol.journal, ReseauSol._noter, ReseauSol.JOURNAL_MAX)
	_anneau("ReseauProjectiles.journal", func() -> Array: return ReseauProjectiles.journal, ReseauProjectiles._noter, ReseauProjectiles.JOURNAL_MAX)
	_anneau("PvpCoop.journal", func() -> Array: return PvpCoop.journal, PvpCoop._noter, PvpCoop.JOURNAL_MAX)
	var ls := LanceurSorts.new()
	_anneau("LanceurSorts.journal", func() -> Array: return ls.journal, ls._noter, LanceurSorts.JOURNAL_MAX)
	var re := RagdollEsprit.new()
	_anneau("RagdollEsprit.journal", func() -> Array: return re.journal, re._journaliser, RagdollEsprit.JOURNAL_MAX)
	var rj := RagdollJoueur.new()
	_anneau("RagdollJoueur.journal", func() -> Array: return rj.journal, rj._noter, RagdollJoueur.JOURNAL_MAX)
	var pv := PvpVictime.new()
	_anneau("PvpVictime.journal", func() -> Array: return pv.journal, pv._noter, PvpVictime.JOURNAL_MAX)
	re.free()
	rj.free()
	pv.free()
	# mémoire : 200 000 réactions élémentaires simulées (≈ 8 h de combat magique intense) -> plateau
	Elements.journal.clear()
	for i in 2000:
		Elements._noter({"nom": "chauffe", "genre": "reaction", "cible": null, "position": Vector3.ZERO})
	var m0 := OS.get_static_memory_usage()
	for i in 200000:
		Elements._noter({"nom": "surcharge", "genre": "reaction", "cible": null, "position": Vector3(i, 0, 0)})
	var dm := OS.get_static_memory_usage() - m0
	ok(Elements.journal.size() == Elements.JOURNAL_MAX and dm < 1024 * 1024, "Elements : 200 000 réactions -> %d entrées, mémoire statique %+d Ko" % [Elements.journal.size(), dm / 1024])
	Elements.journal.clear()
	_palette()
	_registres()
	_sauvegarde()
	print("ECHECS : %d" % echecs if echecs > 0 else "TEST JOURNAUX BORNES : OK")
	quit(echecs)
