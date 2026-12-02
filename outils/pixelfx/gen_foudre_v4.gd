extends SceneTree
## Génère (procédural, original, sans ressource externe) les planches « foudre v4 » : arc qui longe un os (foudre_arc, +x = le long de l'os,
## pivot à l'origine) et gerbe d'étincelles au sol (foudre_etincelles). Palette foudre de la bible.
##   godot --headless --path . --script res://outils/pixelfx/gen_foudre_v4.gd
const HALO := Color("#2e2670")
const HALO2 := Color("#4a3aa0")
const CORPS := Color("#70b9ed")
const CORPS2 := Color("#4275b8")
const COEUR := Color("#dff2fc")

func _init() -> void:
	_arc()
	_etincelles()
	quit()

func _ligne(pts: Array, w: int, h: int) -> Dictionary:
	var d := {}
	for i in range(pts.size() - 1):
		var a: Vector2i = pts[i]
		var b: Vector2i = pts[i + 1]
		var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for k in range(n + 1):
			var p := Vector2i(roundi(lerpf(a.x, b.x, float(k) / maxf(n, 1))), roundi(lerpf(a.y, b.y, float(k) / maxf(n, 1))))
			if p.x >= 0 and p.y >= 0 and p.x < w and p.y < h:
				d[p] = true
	return d

func _zig(rng: RandomNumberGenerator, a: Vector2i, b: Vector2i, amp: float, pas: int) -> Array:
	var pts: Array = [a]
	var n := maxi(int(Vector2(b - a).length() / pas), 2)
	var dir := Vector2(b - a).normalized()
	var nor := Vector2(-dir.y, dir.x)
	for i in range(1, n):
		var p := Vector2(a) + Vector2(b - a) * (float(i) / n) + nor * rng.randf_range(-amp, amp)
		pts.append(Vector2i(roundi(p.x), roundi(p.y)))
	pts.append(b)
	return pts

func _arc() -> void:
	var W := 64
	var H := 28
	var N := 10
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var sheet := Image.create(W * N, H, false, Image.FORMAT_RGBA8)
	for f in N:
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		var o := Vector2i(2, H / 2)
		var fin := Vector2i(W - 3, H / 2 + rng.randi_range(-2, 2))
		var pts := _zig(rng, o, fin, 4.5, 5)
		var d := _ligne(pts, W, H)
		var br := {}
		for k in rng.randi_range(2, 3):   # branches courtes qui s'écartent
			var i := rng.randi_range(1, pts.size() - 3)
			var s: Vector2i = pts[i]
			var e := s + Vector2i(rng.randi_range(5, 12), rng.randi_range(-9, 9))
			var bb := _ligne(_zig(rng, s, e, 2.0, 4), W, H)
			for p in bb:
				br[p] = true
		var fade := f >= N - 3   # les dernières images s'éteignent (cuivre -> bleu sombre)
		var halo := HALO if fade else HALO2
		var corps := CORPS2 if fade else CORPS
		for src in [d, br]:
			for p: Vector2i in src:
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						var q := p + Vector2i(dx, dy)
						if q.x >= 0 and q.y >= 0 and q.x < W and q.y < H and absi(dx) + absi(dy) <= 1 and img.get_pixelv(q).a == 0.0:
							img.set_pixelv(q, halo)
		for p: Vector2i in br:
			img.set_pixelv(p, corps)
		for p: Vector2i in d:
			img.set_pixelv(p, corps)
			if not fade and (p.x + p.y) % 2 == 0:
				img.set_pixelv(p, COEUR)
		sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, 0))
	_ecrire("foudre_arc", sheet, W, H, N, Vector2(2, H / 2), 30, false)

func _etincelles() -> void:
	var W := 56
	var H := 48
	var N := 14
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var sheet := Image.create(W * N, H, false, Image.FORMAT_RGBA8)
	var gr := []
	for i in 22:
		gr.append({"v": Vector2(rng.randf_range(-22.0, 22.0), -rng.randf_range(20.0, 44.0)), "t": rng.randf_range(0.0, 0.2)})
	for f in N:
		var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
		for g in gr:
			var t: float = f / 30.0 - float(g.t)
			if t < 0.0:
				continue
			var p := Vector2(W * 0.5, H - 3) + Vector2(g.v.x * t * 2.0, g.v.y * t * 2.0 + 70.0 * t * t)
			var x := roundi(p.x)
			var y := roundi(p.y)
			if x < 1 or y < 0 or x >= W - 1 or y >= H:
				continue
			var vie := f / float(N)
			var c := COEUR if vie < 0.4 else (CORPS if vie < 0.7 else CORPS2)
			img.set_pixel(x, y, c)
			if vie < 0.5:
				img.set_pixel(x - 1, y, c)
				img.set_pixel(x, maxi(y - 1, 0), c)
				img.set_pixel(x - 1, maxi(y - 1, 0), c)
		# flash au sol les 3 premières images
		if f < 3:
			for dx in range(-6 + f * 2, 7 - f * 2):
				img.set_pixel(W / 2 + dx, H - 2, COEUR if absi(dx) < 3 else CORPS)
				img.set_pixel(W / 2 + dx, H - 3, CORPS2)
		sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, 0))
	_ecrire("foudre_etincelles", sheet, W, H, N, Vector2(W * 0.5, H - 2), 30, false)

func _ecrire(nom: String, sheet: Image, w: int, h: int, n: int, pivot: Vector2, fps: int, boucle: bool) -> void:
	var fr := []
	for i in n:
		fr.append({"filename": "%s %d" % [nom, i], "frame": {"x": i * w, "y": 0, "w": w, "h": h}, "rotated": false, "trimmed": false,
			"spriteSourceSize": {"x": 0, "y": 0, "w": w, "h": h}, "sourceSize": {"w": w, "h": h}, "duration": roundi(1000.0 / fps)})
	var j := {"frames": fr, "meta": {"app": "Hollowrim gen_foudre_v4", "version": "1", "image": nom + ".png", "format": "RGBA8888",
		"size": {"w": w * n, "h": h}, "scale": "1", "pixelfx": {"id": "maison/" + nom, "name": nom, "fps": fps, "loop": boucle, "frames": n,
		"frameSize": [w, h], "pivot": [pivot.x, pivot.y], "columns": n, "licence": "original Hollowrim"}}}
	sheet.save_png("res://assets/fx/pixelfx/%s.png" % nom)
	var f := FileAccess.open("res://assets/fx/pixelfx/%s.json" % nom, FileAccess.WRITE)
	f.store_string(JSON.stringify(j, " "))
	print("OK ", nom)
