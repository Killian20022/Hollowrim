extends SceneTree
## Combien d'instances 3D consomment un emplacement « instance uniform » ? (docs/COMPAT_GPU.md : en OpenGL le tampon est limité à 4096 vec4,
## chaque instance en réserve 16 : ~256 instances seulement.) Compte, après le chargement du monde, les GeometryInstance3D dont le matériau
## (surface, remplacement ou surcouche) a un shader avec `instance uniform`, par shader.
##   godot --headless --path . --script res://outils/audit_instances_uniformes.gd -- --nouvelle --paisible
const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node
var n := 0
var gl := false   ## --gl : compte comme le rendu OpenGL (branche `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY` des shaders)

## Lignes « instance uniform » effectives du code d'un shader (en OpenGL : branche Compatibility des #if, sinon branche #else).
func lignes_instance(code: String) -> PackedStringArray:
	var r: PackedStringArray = []
	var etat := 0   # 0 hors #if, 1 branche Compatibility, 2 branche #else
	for l in code.split("\n"):
		if l.begins_with("#if CURRENT_RENDERER == RENDERER_COMPATIBILITY"):
			etat = 1
		elif l.begins_with("#else") and etat == 1:
			etat = 2
		elif l.begins_with("#endif") and etat != 0:
			etat = 0
		elif l.begins_with("instance uniform") and not (gl and etat == 2) and not (not gl and etat == 1):
			r.append(l)
	return r

func _initialize() -> void:
	gl = OS.get_cmdline_user_args().has("--gl")
	m = SCENE.instantiate()
	root.add_child(m)

func _process(_dt: float) -> bool:
	n += 1
	if n < 120 or (not m.get("pret") and n < 3000):
		return false
	var par_shader := {}
	var total := 0
	var multimesh := 0
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		var mats: Array = []
		if gi.material_override != null:
			mats.append(gi.material_override)
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
			var mesh := (gi as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var mt := (gi as MeshInstance3D).get_active_material(s)
				if mt != null:
					mats.append(mt)
		if gi.material_overlay != null:
			mats.append(gi.material_overlay)
		var compte := false
		for mt in mats:
			if mt is ShaderMaterial and (mt as ShaderMaterial).shader != null and not lignes_instance((mt as ShaderMaterial).shader.code).is_empty():
				var sh := (mt as ShaderMaterial).shader
				var p := sh.resource_path.get_file()
				if p == "" or p.ends_with(".res"):   # shader embarqué ou binaire : on le reconnaît à son code
					var uns: PackedStringArray = []
					for l in lignes_instance(sh.code):
						uns.append(l.get_slice(" ", 3).get_slice("=", 0).get_slice(":", 0).strip_edges().trim_suffix(";"))
					p = "%s [%s]" % [p, ",".join(uns)]
				par_shader[p] = int(par_shader.get(p, 0)) + 1
				compte = true
		if compte:
			total += 1
		if gi is MultiMeshInstance3D:
			multimesh += 1
	print("INSTANCES uniformes : %d instances (hors MultiMesh : %d MultiMeshInstance3D), monde prêt=%s" % [total, multimesh, str(m.get("pret"))])
	var cles := par_shader.keys()
	cles.sort_custom(func(a, b): return par_shader[a] > par_shader[b])
	for c in cles:
		print("  %5d  %s" % [par_shader[c], c])
	quit()
	return true
