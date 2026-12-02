extends SceneTree
func _init() -> void:
	print("TRIS ", FeuBuches.nb_triangles(true), " ", FeuBuches.nb_triangles(false))
	var f := FeuBuches.noeud(true, true)
	for c in f.get_children():
		print(c.name, " ", (c as MeshInstance3D).mesh.get_faces().size() / 3)
	f.free()
	quit()
