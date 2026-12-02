extends SceneTree
func _init() -> void:
	for n in ["rondins", "bout_rondin", "braises", "pierre_brute", "roche", "pierre_fine"]:
		var t: Texture2D = TexturesBati.tex(n)
		var img := t.get_image()
		if img.is_compressed(): img.decompress()
		img.clear_mipmaps()
		print(n, " ", img.get_size())
		img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_NEAREST)
		img.save_png("C:/Users/lopezk19/Jeux/rendus/tmp_tex_" + n + ".png")
	for n in ["pin_pied", "epicea_pied", "mort_pied"]:
		var t2: Texture2D = load("res://assets/ecorces/" + n + ".res")
		var i2 := t2.get_image()
		if i2.is_compressed(): i2.decompress()
		i2.clear_mipmaps()
		print(n, " ", i2.get_size())
		i2.resize(i2.get_width() * 4, i2.get_height() * 4, Image.INTERPOLATE_NEAREST)
		i2.save_png("C:/Users/lopezk19/Jeux/rendus/tmp_tex_" + n + ".png")
	quit()
