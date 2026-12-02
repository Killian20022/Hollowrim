extends SceneTree
## fx/feux_v2 passe 3 : planches de LANGUES de feu de camp (assets/fx/pixelfx_feux/feu_langue_[abc].png + .json), dessinées en procédural
## dans le style de la planche feu_camp (PixelFX) : même palette (couleurs les plus fréquentes de feu_camp.png), même taille de pixel,
## contour rouge sombre, corps orange, cœur jaune-crème en traînées verticales, 8 images en boucle (24 i/s, termes en sin(2πt) : boucle exacte).
## godot --headless --script res://outils/gen_langues_feu.gd
const DOSSIER := "res://assets/fx/pixelfx_feux/"
const W := 20
const H := 38
const N := 8

var pal: Array[Color] = []

func _init() -> void:
	_palette()
	# [nom, hauteur (px), largeur de pied (px), courbure (px en haut, + = vers la droite), fourche (0 = une langue)]
	for d: Array in [["feu_langue_a", 32, 8.6, 3.0, 0.0], ["feu_langue_b", 30, 9.4, 1.0, 0.7], ["feu_langue_c", 26, 7.8, -2.6, 0.0]]:
		_planche(d[0], d[1], d[2], d[3], d[4])
	quit()

func _palette() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(DOSSIER + "feu_camp.png"))
	var h := {}
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.9:
				var k := c.to_html(false)
				h[k] = int(h.get(k, 0)) + 1
	var ks := h.keys()
	ks.sort_custom(func(a, b): return h[a] > h[b])
	var top: Array[Color] = []
	for k in ks.slice(0, 7):
		top.append(Color.html(k))
	top.sort_custom(func(a: Color, b: Color): return a.get_luminance() < b.get_luminance())
	pal = top
	print("PALETTE ", pal.map(func(c): return c.to_html(false)))

static func _hash(x: int, y: int, z: int) -> float:
	var n := (x * 374761393 + y * 668265263 + z * 2147483647) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float(n % 1000) / 1000.0

func _planche(nom: String, hp: int, w0: float, courbe: float, fourche: float) -> void:
	var img := Image.create(W * N, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx0 := W * 0.5 - 0.5
	for f in N:
		var t := float(f) / N
		var s1 := sin(TAU * t)
		var s2 := sin(TAU * (t * 2.0) + 1.3)
		var htip := hp * (1.0 + 0.08 * s1 + 0.05 * s2)
		for y in H:
			var yb := float(H - 1 - y)          # hauteur depuis le pied
			if yb > htip + 2.0:
				continue
			var u := yb / htip
			var cx := cx0 + courbe * pow(u, 1.6) + 1.6 * sin(TAU * t + u * 3.2) * pow(u, 1.3)
			var wd := w0 * pow(maxf(1.0 - u, 0.0), 0.75) * (1.0 + 0.12 * sin(TAU * t * 2.0 + u * 5.0))
			if u < 0.12:
				wd *= 0.85 + u * 1.25            # pied un peu resserré : posé sur la bûche
			for x in W:
				var dx := float(x) - cx
				var d := 99.0
				if fourche > 0.0 and u > 0.45:      # deux pointes au-dessus de mi-hauteur
					var ecart := 2.2 * (u - 0.45) / 0.55 * fourche
					d = minf(absf(dx - ecart), absf(dx + ecart)) / maxf(wd * 0.62, 0.5)
				else:
					d = absf(dx) / maxf(wd, 0.5)
				var bruit := _hash(x, int(yb / 2.0) + f * 7, f) * 0.35
				var e := d + bruit - 0.12
				if e > 1.0:
					continue
				var i := 1      # contour
				if e < 0.78: i = 2
				if e < 0.55: i = 3
				if e < 0.34 and u < 0.8: i = 4
				if e < 0.2 and u < 0.55: i = 5
				if e < 0.1 and u < 0.3 and int(yb + f) % 3 != 0: i = 6
				if u > 0.88 and i > 2: i -= 1
				img.set_pixel(f * W + x, y, pal[clampi(i, 0, pal.size() - 1)])
		# une étincelle détachée au-dessus de la pointe (2 images sur 8)
		if f % 4 == 1:
			var ex := int(cx0 + courbe + 1.5 * s1)
			var ey := H - 1 - int(htip) - 3
			if ey >= 0 and ex >= 0 and ex < W:
				img.set_pixel(f * W + ex, ey, pal[3])
	img.save_png(ProjectSettings.globalize_path(DOSSIER + nom + ".png"))
	var frames := []
	for f in N:
		frames.append({"filename": "%s %d" % [nom, f], "frame": {"x": f * W, "y": 0, "w": W, "h": H}, "rotated": false, "trimmed": false,
			"spriteSourceSize": {"x": 0, "y": 0, "w": W, "h": H}, "sourceSize": {"w": W, "h": H}, "duration": 42})
	var meta := {"app": "outils/gen_langues_feu.gd (style patch-gg/pixelfx)", "version": "1", "image": nom + ".png", "format": "RGBA8888",
		"size": {"w": W * N, "h": H}, "scale": "1", "frameTags": [{"name": nom, "from": 0, "to": N - 1, "direction": "forward"}],
		"pixelfx": {"id": "fire/" + nom, "name": "Langue de feu de camp", "fps": 24, "loop": true, "frames": N, "frameSize": [W, H],
			"pivot": [int(cx0), H - 1], "columns": N, "licence": "maison, palette de patch-gg/pixelfx (MIT)"}}
	var fa := FileAccess.open(DOSSIER + nom + ".json", FileAccess.WRITE)
	fa.store_string(JSON.stringify({"frames": frames, "meta": meta}, " "))
	fa.close()
	print("PLANCHE ", nom)
