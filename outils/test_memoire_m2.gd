extends SceneTree
## Lot CORR M2 (NEW-M1 suite) : registres qui grossissaient sans borne dans la session de 8 h graine 7 (sonde --conteneurs).
## Test léger, sans monde (quelques secondes) :
##   godot --headless --path . --script res://outils/test_memoire_m2.gd [-- --n=200]
## Scénarios (tous joués ; verdict global « M2 VERDICT OK|ECHEC », code 0 / 1) :
##   feux : N lieux factices (un Node3D + une MeshInstance3D « ancienne flamme ») inscrits par PixelFxFeux.poser comme les torches des
##     intérieurs et de la crypte, puis libérés ; `PixelFxFeux._anciens` doit rester borné par les flammes VIVANTES (≤ +2).
##   surface : N maillages de formes toutes différentes (morceaux tranchés) passés par SurfaceCorps.preparer_un ; le cache
##     `SurfaceCorps._cache` ne dépasse pas CACHE_MAX (borne existante du lot J, vérifiée ici).

var _echecs := 0

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _verdict(ok: bool, texte: String) -> void:
	print("M2 %s %s" % ["OK    " if ok else "ECHEC ", texte])
	if not ok:
		_echecs += 1

func _images(n: int) -> void:
	for i in n:
		await process_frame

func _go() -> void:
	var n := int(_arg("n", "200"))
	await _feux(n)
	await _surface(SurfaceCorps.CACHE_MAX + 100)
	print("M2 VERDICT %s (%d échec(s))" % ["OK" if _echecs == 0 else "ECHEC", _echecs])
	quit(0 if _echecs == 0 else 1)

func _feux(n: int) -> void:
	await _images(2)
	var a0 := int(PixelFxFeux.stats()["anciens"])
	for k in n:
		var lieu := Node3D.new()
		lieu.name = "LieuFactice%d" % k
		var flamme := MeshInstance3D.new()
		flamme.mesh = QuadMesh.new()
		lieu.add_child(flamme)
		root.add_child(lieu)
		PixelFxFeux.poser(lieu, Vector3(0, 1, 0), 1.0, [flamme])
		await _images(2)         # le gestionnaire inscrit l'ancienne flamme (fil principal)
		lieu.queue_free()        # on quitte le lieu : son contenu est libéré
		await _images(1)
	await _images(3)
	var vivant := Node3D.new()   # un lieu de plus (les purges se font à l'arrivée de nouvelles flammes)
	var fl := MeshInstance3D.new()
	fl.mesh = QuadMesh.new()
	vivant.add_child(fl)
	root.add_child(vivant)
	PixelFxFeux.poser(vivant, Vector3.ZERO, 1.0, [fl])
	await _images(3)
	var a1 := int(PixelFxFeux.stats()["anciens"])
	_verdict(a1 - a0 <= 2, "feux : PixelFxFeux._anciens %d → %d après %d lieux bâtis puis libérés (≤ +2)" % [a0, a1, n])
	vivant.queue_free()
	await _images(2)

func _surface(n: int) -> void:
	var porteur := Node3D.new()
	root.add_child(porteur)
	var t0 := Time.get_ticks_msec()
	for k in n:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.3, 0.3, 0.3)
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.get_mesh_arrays())
		mi.mesh = am
		mi.name = "Morceau%d" % k      # nom dans la signature : forme unique (morceau tranché)
		porteur.add_child(mi)
		SurfaceCorps.preparer_un(mi)
		mi.free()
	var taille := (SurfaceCorps._cache as Dictionary).size()
	_verdict(taille <= SurfaceCorps.CACHE_MAX, "surface : SurfaceCorps._cache %d entrées après %d formes uniques (≤ CACHE_MAX %d ; %d ms)" % [taille, n, SurfaceCorps.CACHE_MAX, Time.get_ticks_msec() - t0])
	porteur.free()
