extends SceneTree
## Test sans fenêtre du tas de bûches maison des feux de camp (scripts/feu_buches.gd, fx/feux_buches) :
##   - coût : 800-4 000 triangles avec la couronne ; bouts coupés clairs, écorces, charbon et pierres tous présents ;
##   - lisibilité : le charbon ne couvre pas plus de 40 % de la surface des bûches (le reste = écorce + bouts clairs) ; lit + cendre présents ;
##   - foyer éteint : ne palpite pas (pas d'émission sur la cendre), la neige peut tenir ; allumé : pas de neige ;
##   - langues de flamme calées : chaque pied de langue est sur le dessus d'une bûche couchée (à moins de 4 cm de sa surface).
##   godot --headless --path . --script res://outils/test_feu_buches.gd -- --nouvelle
var echecs := 0

func _init() -> void:
	_lancer.call_deferred()

func ok(cond: bool, texte: String) -> void:
	print("  ok  " if cond else "  ÉCHEC ", texte)
	if not cond:
		echecs += 1

static func _aire(m: BatiGeo.Maillage) -> float:
	var a := 0.0
	for i in range(0, m.v.size(), 3):
		a += (m.v[i + 1] - m.v[i]).cross(m.v[i + 2] - m.v[i]).length() * 0.5
	return a

func _lancer() -> void:
	print("test_feu_buches")
	var tris := FeuBuches.nb_triangles(true)
	ok(tris >= 800 and tris <= 4000, "triangles du foyer complet : %d (800-4 000)" % tris)
	var m := FeuBuches.maillages(true, true, 7)
	var a_ecorce := 0.0
	for cle: String in m:
		if cle.begins_with("ecorce_"):
			a_ecorce += _aire(m[cle])
	var a_bout := _aire(m["bout"])
	var a_charbon := _aire(m["charbon"])
	ok(a_bout > 0.02, "bouts coupés clairs : %.3f m²" % a_bout)
	ok((m["pierre"] as BatiGeo.Maillage).v.size() > 0, "couronne de pierres présente")
	var part := a_charbon / (a_ecorce + a_bout + a_charbon)
	ok(part <= 0.40, "part du charbon sur les bûches : %d %% (≤ 40 %%)" % roundi(part * 100.0))
	ok((m["lit"] as BatiGeo.Maillage).v.size() > 0 and (m["cendre"] as BatiGeo.Maillage).v.size() > 0, "lit de braises et couronne de cendre présents")
	# foyers allumé / éteint dans l'arbre
	var allume := FeuBuches.noeud(true, true)
	var eteint := FeuBuches.noeud(false, true, 23)
	root.add_child(allume)
	root.add_child(eteint)
	await process_frame
	await process_frame
	ok(allume.is_processing(), "foyer allumé : les braises palpitent")
	ok(not eteint.is_processing(), "foyer éteint : pas de palpitation")
	var em_eteint := false
	var neige_allume := false
	for mi: MeshInstance3D in eteint.find_children("*", "MeshInstance3D", false, false):
		var e: Variant = (mi.material_override as ShaderMaterial).get_shader_parameter("emission")
		if e is Vector3 and (e as Vector3).length() > 0.01:
			em_eteint = true
	for mi: MeshInstance3D in allume.find_children("*", "MeshInstance3D", false, false):
		if float((mi.material_override as ShaderMaterial).get_shader_parameter("neige_tient")) > 0.0:
			neige_allume = true
	ok(not em_eteint, "foyer éteint : aucune émission")
	ok(not neige_allume, "foyer allumé : pas de neige sur le bois ni les pierres")
	# pieds des langues sur les bûches couchées
	var pieds := FeuBuches.pieds_langues()
	ok(pieds.size() == 3, "3 pieds de langues (une par bûche couchée)")
	for i in pieds.size():
		var b: Array = FeuBuches.ETOILE[i]
		var az := deg_to_rad(float(b[0]))
		var dep: Vector2 = b[1]
		var arr: Vector2 = b[2]
		var t := (dep.x - 0.30) / (dep.x - arr.x)
		var axe_y := lerpf(dep.y, arr.y, t)
		var r := float(b[3]) * lerpf(1.0, float(b[4]), t)
		var p: Vector3 = pieds[i]
		ok(absf(Vector2(p.x, p.z).length() - 0.30) < 0.02 and absf(atan2(p.z, p.x) - wrapf(az, -PI, PI)) < 0.05 and p.y > axe_y and p.y - (axe_y + r) < 0.04,
			"langue %d sur sa bûche (y %.2f, dessus %.2f)" % [i, p.y, axe_y + r])
	allume.free()
	eteint.free()
	print("RESULTAT test_feu_buches : ", "OK" if echecs == 0 else "%d ÉCHEC(S)" % echecs)
	quit(1 if echecs > 0 else 0)
