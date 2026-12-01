extends SceneTree
## Profondeur « truquée » du décor lointain selon le moteur de rendu (docs/COMPAT_GPU.md) : un cube rouge à 8 m, un grand plan vert à 1000 m dont
## le shader écrit POSITION.z de plusieurs façons ; on lit le pixel du centre (le cube doit rester devant le plan). Fenêtre hors écran requise :
##   godot --rendering-driver <vulkan|opengl3> --path . --script res://outils/test_compat_profondeur.gd -- [--sortie=<dossier>]
## Imprime « PROFONDEUR variante : cube | plan | autre » (cube = bon).
const VARIANTES := {
	"reel": "",   # projection telle quelle (le plan est coupé par camera.far : rien n'est dessiné)
	"vulkan_0.02": "cp.z = cp.w * (0.02 / max(cp.w, 40.0));",
	"z_egal_w": "cp.z = cp.w;",
	"gl_2r-1": "cp.z = cp.w * (2.0 * (0.02 / max(cp.w, 40.0)) - 1.0);",
	"z_au_centre": "cp.z = 0.0;",
}
var _cam: Camera3D
var _plan: MeshInstance3D
var _noms: Array = VARIANTES.keys()
var _i := -1
var _n := 0

func _initialize() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 1)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = e
	root.add_child(we)
	_cam = Camera3D.new()
	_cam.far = 90.0
	_cam.near = 0.05
	root.add_child(_cam)
	_cam.current = true
	var cube := MeshInstance3D.new()
	cube.mesh = BoxMesh.new()
	cube.position = Vector3(0, 0, -8)
	cube.scale = Vector3(6, 6, 1)
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = vec3(1.0, 0.0, 0.0); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	cube.material_override = m
	root.add_child(cube)
	_plan = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4000, 4000)
	_plan.mesh = q
	_plan.position = Vector3(0, 0, -1000)
	_plan.extra_cull_margin = 16384.0
	root.add_child(_plan)
	print("PROFONDEUR moteur=%s pilote=%s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()])

func _process(_dt: float) -> bool:
	_n += 1
	if _n % 8 != 0:
		return false
	if _i >= 0:
		var img := root.get_texture().get_image()
		var c := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
		var quoi := "cube" if (c.r > 0.8 and c.g < 0.2) else ("plan" if (c.g > 0.8 and c.r < 0.2) else "autre %s" % str(c))
		print("PROFONDEUR %s : %s" % [_noms[_i], quoi])
	_i += 1
	if _i >= _noms.size():
		quit()
		return true
	var code := "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_opaque;\nvoid vertex() {\n vec4 cp = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));\n %s\n POSITION = cp;\n}\nvoid fragment() { ALBEDO = vec3(0.0, 1.0, 0.0); }" % VARIANTES[_noms[_i]]
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	_plan.material_override = m
	return false
