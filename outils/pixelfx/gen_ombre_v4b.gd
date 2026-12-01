extends SceneTree
## Génère (procédural, original, sans ressource externe) les planches « ténèbres v4 passe 2 » :
##  - ombre_voile : voile d'ombre + volutes qui MONTENT d'un corps (statut de corruption), billboard bouclé, pivot aux pieds ;
##  - ombre_fissures : fissures d'ombre qui s'ouvrent dans le sol (vue de dessus, posées à plat par PixelFxPlat), pivot au centre.
## Palette « ombre claire » (liseré violet clair pour lire sur sol sombre comme sur neige).
##   godot --headless --path . --script res://outils/pixelfx/gen_ombre_v4b.gd
const C0 := Color("#1c0e38")
const C1 := Color("#3c1f6e")
const C2 := Color("#6a3ba8")
const C3 := Color("#8c5ed2")
const C4 := Color("#ab86f0")
const C5 := Color("#c8abff")
const C6 := Color("#e3d2ff")
const C7 := Color("#f7f0ff")

func _init() -> void:
	_voile()
	_fissures()
	quit()

func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)

func _ligne(pts: Array, w: int, h: int) -> Array:
	var res: Array = []
	for i in range(pts.size() - 1):
		var a: Vector2i = pts[i]
		var b: Vector2i = pts[i + 1]
		var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for k in range(n + 1):
			var p := Vector2i(roundi(lerpf(a.x, b.x, float(k) / maxf(n, 1))), roundi(lerpf(a.y, b.y, float(k) / maxf(n, 1))))
			if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h:
				res.append(p)
	return res

func _voile() -> void:
	var W := 60
	var H := 104
	var N := 40
	var cx := W / 2
	var pied := H - 6
	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	# 8 volutes : décalage horizontal, phase, amplitude, vitesse (nombre entier de tours par boucle), départ
	var vol: Array = []
	for i in 12:
		vol.append({"x": rng.randf_range(-13.0, 13.0), "ph": rng.randf() * TAU, "amp": rng.randf_range(3.0, 6.5), "dep": float(i) / 12.0 + rng.randf_range(-0.04, 0.04),
			"tours": 1 + (i % 2), "haut": rng.randf_range(0.7, 0.95)})
	var sheet := Image.create(W * N, H, false, Image.FORMAT_RGBA8)
	for f in N:
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		var u := float(f) / N
		# voile : colonne tramée (damier) qui ondule, bords en liseré clair, plus dense en bas
		for y in range(14, pied):
			var t := float(pied - y) / float(pied - 14)   # 0 en bas, 1 en haut
			var hw := lerpf(15.0, 8.0, t) + 2.5 * sin(TAU * (u * 2.0) + float(y) * 0.16)
			var dec := 2.5 * sin(TAU * u + float(y) * 0.1)
			var x0 := roundi(cx + dec - hw)
			var x1 := roundi(cx + dec + hw)
			for x in range(x0, x1 + 1):
				var bord := (x == x0 or x == x1) and ((y + f / 2) % 5 < 3)
				if bord:
					_put(img, x, y, C5 if t < 0.7 else C4)
				elif (x + 2 * y + f / 4) % 6 == 0 and t < 0.75 - 0.3 * absf(float(x - cx) / hw):
					_put(img, x, y, C3 if (x + y) % 3 == 0 else C2)
		# volutes : un fil qui monte en serpentant, tête claire, queue qui s'éteint
		for v in vol:
			var s := fposmod(u * float(v.tours) + float(v.dep), 1.0)   # 0 bas -> 1 haut ; boucle exacte car tours entiers
			var longueur := 18
			for k in range(longueur):
				var sk := s - float(k) * 0.011
				if sk < 0.0:
					continue
				var y := pied - 4 - roundi(sk * float(v.haut) * float(pied - 6))
				var x := cx + roundi(float(v.x) * (1.0 + 0.4 * sk) + float(v.amp) * sin(TAU * (sk * 1.6 + u * 0.0) + float(v.ph)))
				var fade := float(k) / float(longueur)
				var haut_fade := 1.0 - smoothstep(0.78, 1.0, sk / float(v.haut))
				if haut_fade < 0.15:
					continue
				var ep := 2 if fade < 0.55 else 1
				var c := C7 if k < 2 else (C5 if fade < 0.4 else (C3 if fade < 0.7 else C2))
				for dy in ep:
					for dx in ep:
						_put(img, x + dx, y + dy, c)
				if fade < 0.55:   # liseré sombre dessous : lisible sur neige
					_put(img, x - 1, y + 1, C1)
		# anneau d'ombre aux pieds (tirets qui tournent)
		for a in 28:
			var an := TAU * float(a) / 28.0 + u * TAU
			var px := cx + roundi(cos(an) * 17.0)
			var py := pied + 2 + roundi(sin(an) * 4.0)
			var c := C5 if (a % 3 != 0) else C2
			_put(img, px, py, c)
		sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, 0))
	_ecrire("ombre_voile", sheet, W, H, N, Vector2(cx, pied + 2), 24, true)

func _fissures() -> void:
	var W := 104
	var H := 104
	var N := 44
	var c0 := Vector2(W * 0.5, H * 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5521
	# 9 fissures : angle, longueur finale, chemin zigzag précalculé (points du centre vers l'extérieur)
	var fis: Array = []
	for i in 9:
		var a := TAU * float(i) / 9.0 + rng.randf_range(-0.25, 0.25)
		var L := rng.randf_range(24.0, 46.0)
		var pts: Array = [Vector2.ZERO]
		var cur := Vector2.ZERO
		var dir := Vector2(cos(a), sin(a))
		var pas := 4.0
		var n := int(L / pas)
		for k in n:
			dir = dir.rotated(rng.randf_range(-0.55, 0.55))
			cur += dir * pas
			pts.append(cur)
		var branches: Array = []
		for k in rng.randi_range(1, 2):
			var j := rng.randi_range(2, maxi(n - 2, 3))
			var bp: Vector2 = pts[mini(j, pts.size() - 1)]
			var bd := dir.rotated(rng.randf_range(-1.1, 1.1) + (0.9 if k == 0 else -0.9))
			var bpts: Array = [bp]
			for m in rng.randi_range(2, 4):
				bd = bd.rotated(rng.randf_range(-0.5, 0.5))
				bp += bd * 3.5
				bpts.append(bp)
			branches.append({"j": j, "pts": bpts})
		fis.append({"pts": pts, "br": branches, "dep": rng.randf_range(0.0, 0.18)})
	var sheet := Image.create(W * N, H, false, Image.FORMAT_RGBA8)
	for f in N:
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		var u := float(f) / N
		var ouvert := clampf(u / 0.30, 0.0, 1.0)
		var fond := 1.0 - smoothstep(0.72, 1.0, u)   # les dernières images : les fissures se referment (réduction)
		# disque d'ombre qui se creuse au centre (tramé, pas un aplat)
		var rd := 11.0 * ouvert * (0.4 + 0.6 * fond)
		for y in H:
			for x in W:
				var d := Vector2(x, y).distance_to(c0)
				if d < rd and (x + y) % 2 == 0:
					_put(img, x, y, C1)
				elif absf(d - rd) < 0.7 and rd > 3.0:
					_put(img, x, y, C5)
		for fi in fis:
			var g := clampf((ouvert - float(fi.dep)) / (1.0 - float(fi.dep)), 0.0, 1.0) * (0.35 + 0.65 * fond)
			var pts: Array = fi.pts
			var m := mini(pts.size(), 1 + int(g * float(pts.size() - 1) + 0.5))
			var seg: Array = []
			for k in m:
				var p: Vector2 = c0 + pts[k]
				seg.append(Vector2i(roundi(p.x), roundi(p.y)))
			var tr := _ligne(seg, W, H)
			var br_tr: Array = []
			for b in fi.br:
				if int(b.j) < m:
					var bp: Array = []
					for q: Vector2 in b.pts:
						bp.append(Vector2i(roundi(c0.x + q.x), roundi(c0.y + q.y)))
					br_tr.append_array(_ligne(bp, W, H))
			var tout := {}
			for p in tr:
				tout[p] = true
			for p in br_tr:
				tout[p] = true
			for p: Vector2i in tout.keys():
				tout[p + Vector2i(1, 0)] = true
			# liseré clair autour, fente sombre au milieu, lueur violette au cœur de la fente
			for p: Vector2i in tout:
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						var q := p + Vector2i(dx, dy)
						if not tout.has(q) and q.x >= 0 and q.y >= 0 and q.x < W and q.y < H and img.get_pixelv(q).a == 0.0:
							img.set_pixelv(q, C5 if fond > 0.5 else C3)
			var i := 0
			for p: Vector2i in tout:
				var c := C0
				if (p.x * 7 + p.y * 3 + f / 2) % 5 == 0:
					c = C3 if fond > 0.5 else C1
				img.set_pixelv(p, c)
				i += 1
		sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, 0))
	_ecrire("ombre_fissures", sheet, W, H, N, c0, 24, false)

func _ecrire(nom: String, sheet: Image, w: int, h: int, n: int, pivot: Vector2, fps: int, boucle: bool) -> void:
	var fr := []
	for i in n:
		fr.append({"filename": "%s %d" % [nom, i], "frame": {"x": i * w, "y": 0, "w": w, "h": h}, "rotated": false, "trimmed": false,
			"spriteSourceSize": {"x": 0, "y": 0, "w": w, "h": h}, "sourceSize": {"w": w, "h": h}, "duration": roundi(1000.0 / fps)})
	var j := {"frames": fr, "meta": {"app": "Hollowrim gen_ombre_v4b", "version": "1", "image": nom + ".png", "format": "RGBA8888",
		"size": {"w": w * n, "h": h}, "scale": "1", "pixelfx": {"id": "maison/" + nom, "name": nom, "fps": fps, "loop": boucle, "frames": n,
		"frameSize": [w, h], "pivot": [pivot.x, pivot.y], "columns": n, "licence": "original Hollowrim"}}}
	sheet.save_png("res://assets/fx/pixelfx/%s.png" % nom)
	var f := FileAccess.open("res://assets/fx/pixelfx/%s.json" % nom, FileAccess.WRITE)
	f.store_string(JSON.stringify(j, " "))
	print("OK ", nom)
