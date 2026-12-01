extends SceneTree
## Génère les planches PixelFX « monde v2 » (fx/pixelfx_monde, passe 2) : sprites PROCÉDURAUX en pixels francs, palettes du jeu, contrastés
## (lisibles sur la neige de jour comme sur l'eau sombre) : éclaboussures d'eau (pas, plouf, sortie), poussière / gravats de casse,
## poussière de pas de crypte et de mécanisme. Même format que les planches PixelFX (PNG + JSON Aseprite + meta.pixelfx).
##   godot --headless --path . --script res://outils/pixelfx/gen_monde_v2.gd     puis   godot --headless --path . --import
## Sprites 100 % originaux (aucune ressource externe). Dessin : y vers le haut en simulation, converti à l'écriture.

const DOSSIER := "res://assets/fx/pixelfx/"

# palettes (sRVB)
const EAU := [Color("#eaf6fc"), Color("#a7d3ee"), Color("#5a9fd0"), Color("#2d5f95"), Color("#1d4068")]
const POUSSIERE := [Color("#c9a874"), Color("#9c7e53"), Color("#6e5839"), Color("#3d3021")]
const PIERRE := [Color("#bab5ad"), Color("#8b8781"), Color("#605c58"), Color("#353230")]
const CRYPTE := [Color("#a39d92"), Color("#7a756c"), Color("#57534c"), Color("#34312d")]

var rng := RandomNumberGenerator.new()

func _init() -> void:
	_eau_pas()
	_eau_plouf()
	_eau_sortie()
	_nuage("casse_poussiere", POUSSIERE, 64, 56, 22, 9, 0.8, 11, 3.0)
	_nuage("casse_gravats", PIERRE, 72, 60, 22, 7, 0.7, 16, 4.0)
	_nuage("poussiere_crypte", CRYPTE, 36, 30, 16, 5, 0.5, 0, 0.0)
	_tombe("poussiere_tombe", CRYPTE, 28, 44, 24)
	print("GEN_MONDE_V2_OK")
	quit()

# ---------------------------------------------------------------- outils de dessin

func _feuille(nom: String, fw: int, fh: int, n: int, cols: int, pivot: Vector2, fps: float, dessin: Callable) -> void:
	var rows := ceili(float(n) / cols)
	var im := Image.create(fw * cols, fh * rows, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var frames := []
	for i in n:
		var cadre := Image.create(fw, fh, false, Image.FORMAT_RGBA8)
		cadre.fill(Color(0, 0, 0, 0))
		dessin.call(cadre, i)
		var cx := (i % cols) * fw
		var cy := (i / cols) * fh
		im.blit_rect(cadre, Rect2i(0, 0, fw, fh), Vector2i(cx, cy))
		frames.append({"filename": "%s %d" % [nom, i], "frame": {"x": cx, "y": cy, "w": fw, "h": fh}, "rotated": false, "trimmed": false,
			"spriteSourceSize": {"x": 0, "y": 0, "w": fw, "h": fh}, "sourceSize": {"w": fw, "h": fh}, "duration": int(round(1000.0 / fps))})
	im.save_png(ProjectSettings.globalize_path(DOSSIER + nom + ".png"))
	var j := {"frames": frames, "meta": {"app": "gen_monde_v2.gd", "version": "1", "image": nom + ".png", "format": "RGBA8888",
		"size": {"w": im.get_width(), "h": im.get_height()}, "scale": "1",
		"frameTags": [{"name": nom, "from": 0, "to": n - 1, "direction": "forward"}],
		"pixelfx": {"id": "monde/" + nom, "name": nom, "fps": fps, "loop": false, "frames": n, "frameSize": [fw, fh], "pivot": [pivot.x, pivot.y],
			"columns": cols, "licence": "original (procédural)"}}}
	var f := FileAccess.open(DOSSIER + nom + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(j, " "))
	f.close()

## Pose un point (x, y en repère « y vers le haut » depuis le pivot).
func _px(im: Image, piv: Vector2, x: float, y: float, c: Color) -> void:
	var ix := int(round(piv.x + x))
	var iy := int(round(piv.y - y))
	if ix >= 0 and iy >= 0 and ix < im.get_width() and iy < im.get_height():
		im.set_pixel(ix, iy, c)

func _carre(im: Image, piv: Vector2, x: float, y: float, t: int, c: Color, c_haut: Color) -> void:
	for dx in t:
		for dy in t:
			_px(im, piv, x + dx, y + dy, c_haut if dy == t - 1 and t > 1 else c)

func _ellipse(im: Image, piv: Vector2, cx: float, cy: float, rx: float, ry: float, c: Color, trou: float = 0.0, pas := 1.0) -> void:
	# anneau d'épaisseur ~1 pixel (trou = 0), points un sur `pas`
	var n := int(maxf(rx, 3.0) * 8.0)
	for k in n:
		if pas > 1.0 and k % int(pas) != 0:
			continue
		var a := TAU * k / n
		_px(im, piv, cx + cos(a) * rx, cy + sin(a) * ry, c)

# ---------------------------------------------------------------- eau

## Une goutte : carré (t px) + traînée d'un pixel derrière elle (mouvement), highlight en haut.
func _goutte(im: Image, piv: Vector2, x: float, y: float, vx: float, vy: float, t: int, c: Color) -> void:
	_carre(im, piv, x, y, t, c, EAU[0])
	var n := maxf(absf(vx), absf(vy))
	if n > 1.2:
		_px(im, piv, x - vx / n * (t + 0.5), y - vy / n * (t + 0.5), EAU[2] if c != EAU[3] else EAU[3])

## Un pas dans l'eau peu profonde : éclat de gouttes en arc (la surface n'est marquée que 5 images par un petit anneau).
func _eau_pas() -> void:
	rng.seed = 1101
	var fw := 34
	var fh := 28
	var piv := Vector2(17, 22)
	var gouttes := []
	for i in 14:
		var s := -1.0 if i % 2 == 0 else 1.0
		gouttes.append({"vx": s * rng.randf_range(0.5, 2.2), "vy": rng.randf_range(2.2, 4.0), "t": 2 if i < 9 else 1, "c": [EAU[1], EAU[2], EAU[2], EAU[3]][i % 4]})
	var dessin := func(im: Image, i: int) -> void:
		if i < 6:
			var rx := 3.0 + 9.0 * sqrt(float(i) / 5.0)
			_ellipse(im, piv, 0, 0, rx, rx * 0.36, EAU[1] if i < 3 else EAU[2], 0.0, 1.0 if i < 3 else 2.0)
		if i < 5:
			var h: int = [4, 7, 6, 4, 2][i]
			for y in h:
				_px(im, piv, -1, y, EAU[1]); _px(im, piv, 0, y, EAU[0]); _px(im, piv, 1, y, EAU[2])
				if y < h - 2:
					_px(im, piv, 2, y, EAU[3])
		for g in gouttes:
			var gx: float = g["vx"] * i
			var gy: float = g["vy"] * i - 0.5 * 0.34 * i * i
			if gy < 0.0 or i == 0:
				continue
			_goutte(im, piv, gx, gy, g["vx"], g["vy"] - 0.34 * i, g["t"], g["c"])
	_feuille("eau_pas", fw, fh, 14, 7, piv, 24.0, dessin)

## Chute dans l'eau (plouf) : colonne épaisse, couronne de grosses gouttes à traînée, anneau large qui s'éteint.
func _eau_plouf() -> void:
	rng.seed = 2202
	var fw := 72
	var fh := 64
	var piv := Vector2(36, 54)
	var gouttes := []
	for i in 26:
		var a := TAU * i / 26.0 + rng.randf_range(-0.15, 0.15)
		var v := rng.randf_range(1.2, 3.0)
		gouttes.append({"vx": cos(a) * v, "vy": rng.randf_range(3.4, 6.4) * (0.55 + 0.45 * absf(sin(a))), "t": 3 if i % 4 == 0 else 2, "c": [EAU[1], EAU[2], EAU[1], EAU[3]][i % 4]})
	var dessin := func(im: Image, i: int) -> void:
		var u := float(i) / 19.0
		if i >= 1 and u < 0.5:
			var rx := 6.0 + 20.0 * sqrt(u / 0.5)
			_ellipse(im, piv, 0, 0, rx, rx * 0.34, EAU[1] if u < 0.35 else EAU[2], 0.0, 1.0 if u < 0.35 else 2.0)
			_ellipse(im, piv, 0, -1, rx, rx * 0.34, EAU[3], 0.0, 2.0)
		if u < 0.4:
			for k in 80:
				var a := rng.randf() * TAU
				var rr := sqrt(rng.randf()) * 10.0 * (1.0 - u)
				_px(im, piv, cos(a) * rr, sin(a) * rr * 0.34, EAU[0] if rng.randf() < 0.6 else EAU[1])
		# colonne épaisse : monte vite, s'affine, s'effondre
		var h := 28.0 * sin(clampf(u * 2.0, 0.0, 1.0) * PI * 0.5 + 0.0) * (1.0 - clampf((u - 0.2) * 2.4, 0.0, 1.0))
		if h > 1.0:
			var w := int(round(lerpf(8.0, 3.0, clampf(u * 2.0, 0.0, 1.0))))
			for y in int(h):
				var ww := maxi(2, w - (2 if y > h * 0.75 else 0))
				for x in range(-ww / 2, ww - ww / 2):
					var c: Color = EAU[1]
					if x == -ww / 2: c = EAU[0]
					elif x >= ww - ww / 2 - 2: c = EAU[2] if y > 2 else EAU[3]
					_px(im, piv, x, y, c)
			_carre(im, piv, -2, h, 4, EAU[0], EAU[0])
		for g in gouttes:
			var gx: float = g["vx"] * i
			var gy: float = g["vy"] * i - 0.5 * 0.5 * i * i
			if gy < 0.0 or i == 0:
				continue
			_goutte(im, piv, gx, gy, g["vx"], g["vy"] - 0.5 * i, g["t"] + (1 if g["t"] >= 3 and i < 4 else 0), g["c"])
	_feuille("eau_plouf", fw, fh, 20, 5, piv, 24.0, dessin)

## Sortie de l'eau : gouttes qui retombent des jambes, petits anneaux à l'impact.
func _eau_sortie() -> void:
	rng.seed = 3303
	var fw := 26
	var fh := 30
	var piv := Vector2(13, 26)
	var gouttes := []
	for i in 7:
		gouttes.append({"x": rng.randf_range(-8.0, 8.0), "y0": rng.randf_range(8.0, 18.0), "d": rng.randi_range(0, 5), "v": rng.randf_range(1.2, 1.9)})
	var dessin := func(im: Image, i: int) -> void:
		for g in gouttes:
			var k: int = i - int(g["d"])
			if k < 0:
				continue
			var y: float = float(g["y0"]) - 0.5 * 0.35 * k * k - float(g["v"]) * k * 0.6
			var x: float = g["x"]
			if y > 0.0:
				_px(im, piv, x, y, EAU[1]); _px(im, piv, x, y + 1, EAU[0]); _px(im, piv, x, y - 1, EAU[2])
			elif y > -4.0 and k < 12:
				var ka := int(-y) + 1
				var rx := 1.0 + ka * 1.2
				_ellipse(im, piv, x, 0, rx, rx * 0.4, EAU[1], 0.0, 1.0)
	_feuille("eau_sortie", fw, fh, 14, 7, piv, 20.0, dessin)

# ---------------------------------------------------------------- poussière, gravats

## Nuage de poussière : `nb` boules aux bords francs (3 tons, ombre en bas à droite), dissolution par tramage, + `eclats` morceaux balistiques.
func _nuage(nom: String, pal: Array, fw: int, fh: int, n: int, nb: int, rise: float, eclats: int, gros: float) -> void:
	rng.seed = nom.hash()
	var piv := Vector2(fw * 0.5, fh - 5.0)
	var boules := []
	for i in nb:
		var a := rng.randf_range(-0.2, PI + 0.2)
		var d := rng.randf_range(0.2, 1.0)
		boules.append({"x": cos(a) * d * fw * 0.26, "y": rng.randf_range(2.0, 7.0) + sin(a) * d * 9.0, "r": rng.randf_range(0.5, 1.0) * fw * 0.13, "dx": cos(a) * rng.randf_range(0.18, 0.45), "grand": rng.randf_range(0.8, 1.6)})
	var morceaux := []
	for i in eclats:
		var a := rng.randf_range(0.15, PI - 0.15)
		var v := rng.randf_range(2.2, 4.8)
		morceaux.append({"vx": cos(a) * v * 0.7, "vy": sin(a) * v, "t": 2 if rng.randf() < 0.5 else 3})
	var graine := rng.randi()
	var dessin := func(im: Image, i: int) -> void:
		var u := float(i) / float(n - 1)
		var dis := clampf((u - 0.45) / 0.55, 0.0, 1.0)   # dissolution
		var rr := RandomNumberGenerator.new()
		for b in boules:
			var r: float = float(b["r"]) * (0.45 + 0.9 * sqrt(u)) * float(b["grand"]) * 0.8
			var cx: float = float(b["x"]) + float(b["dx"]) * i
			var cy: float = float(b["y"]) + rise * i * (1.0 - u * 0.5) + r * 0.3
			var ri := int(ceil(r))
			for dx in range(-ri, ri + 1):
				for dy in range(-ri, ri + 1):
					var d := sqrt(float(dx * dx + dy * dy))
					if d > r:
						continue
					rr.seed = int(graine) + int(cx + dx + 64) * 131 + int(cy + dy + 64) * 7919
					if rr.randf() < dis * dis * 1.1:
						continue
					# ton : clair en haut à gauche, sombre en bas à droite, bord ombré
					var l := (-dx * 0.55 + dy * 0.8) / maxf(r, 1.0)   # dy > 0 = vers le haut (repère y haut)
					var k := 1
					if l > 0.35: k = 0
					elif l < -0.45 or d > r - 0.9 and l < 0.0: k = 2
					if d > r - 0.9 and l < -0.2 and u < 0.7: k = 3
					_px(im, piv, cx + dx, cy + dy, pal[k])
		for m in morceaux:
			var gx: float = float(m["vx"]) * i
			var gy: float = float(m["vy"]) * i - 0.5 * 0.55 * i * i + 2.0
			if gy < 0.0 or i == 0 or u > 0.75:
				continue
			var t: int = m["t"]
			var tt := t if gros < 4.0 else t + 1
			_carre(im, piv, gx, gy, tt, pal[3] if tt > 2 else pal[2], pal[0])
	_feuille(nom, fw, fh, n, 6, piv, 24.0, dessin)

## Poussière qui TOMBE (herse qui se lève, plafond) : fils de grains qui descendent + petit nuage au sol.
func _tombe(nom: String, pal: Array, fw: int, fh: int, n: int) -> void:
	rng.seed = nom.hash()
	var piv := Vector2(fw * 0.5, fh - 4.0)
	var grains := []
	for i in 22:
		grains.append({"x": rng.randf_range(-fw * 0.4, fw * 0.4), "y0": rng.randf_range(fh * 0.4, fh - 6.0), "d": rng.randi_range(0, 9), "v": rng.randf_range(0.9, 1.6), "t": 2 if rng.randf() < 0.3 else 1})
	var dessin := func(im: Image, i: int) -> void:
		for g in grains:
			var k: int = i - int(g["d"])
			if k < 0:
				continue
			var y: float = float(g["y0"]) - float(g["v"]) * k
			if y <= 1.0:
				continue
			var t: int = g["t"]
			_carre(im, piv, float(g["x"]) + sin(k * 0.4) * 0.8, y, t, pal[1] if int(g["x"]) % 2 == 0 else pal[2], pal[0])
		var u := float(i) / float(n - 1)
		if u > 0.2 and u < 0.95:
			var r := 4.0 + 9.0 * sqrt(u - 0.2)
			for k in int(r * 5.0):
				var a := rng.randf_range(0.0, PI)
				var rr := sqrt(rng.randf()) * r
				if rng.randf() < clampf((u - 0.5) * 2.0, 0.0, 0.9):
					continue
				_px(im, piv, cos(a) * rr * 1.5, sin(a) * rr * 0.45 + 1.0, pal[1] if rng.randf() < 0.5 else pal[2])
	_feuille(nom, fw, fh, n, 6, piv, 24.0, dessin)
