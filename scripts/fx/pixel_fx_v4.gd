class_name PixelFxV4
## PixelFX magie v4 (branche fx/magie_v4) : FOUDRE (zone de plusieurs éclairs, impact sur un corps qui le traverse le long du squelette)
## et TÉNÈBRES (impacts, zones, corruption, réactions, comètes d'ombre) avec la catégorie « shadow » du pack patch-gg/pixelfx (MIT).
## Le RAYON NOIR v5 reste celui du jeu (cœur aubergine + gaine violette) : seul un petit impact pixel est ajouté à son point d'arrivée.
## Interrupteur : tout dépend de PixelFxLoin.actif() ; `--sans-v4` ne coupe QUE ce fichier (comparaison avant / après).
## Sprites posés dans le monde : mode « monde » (caméra du monde, sans réveiller la couche fine de la magie).

const FLASH := preload("res://shaders/pixel_fx_flash.gdshader")
const COMETES := false   # « pluie de comètes d'ombre » sur la zone de ténèbres (voir docs/PIXELFX.md : verdict)

static var _etat := -1
static var _dernier := {}      # id de corps -> instant du dernier impact (anti-rafale)
static var _seuil_dernier := 256

## Anti-rafale (1 impact / RAFALE s par corps) : vrai si le corps vient d'être touché, sinon note l'instant. Les entrées échues ou de
## corps libérés sont purgées dès que le registre double (audit lot J, HR-101) : il ne grossit plus avec chaque ennemi foudroyé.
const RAFALE := 0.3
static func _en_rafale(id: int, t: float) -> bool:
	if t - float(_dernier.get(id, -10.0)) < RAFALE:
		return true
	_dernier[id] = t
	if _dernier.size() >= _seuil_dernier:
		for k: Variant in _dernier.keys():
			if t - float(_dernier[k]) >= RAFALE or not is_instance_id_valid(k):
				_dernier.erase(k)
		_seuil_dernier = Bornes.seuil_suivant(_dernier.size())
	return false
static var _arrivee_t := -10.0
static var _mat_flash: ShaderMaterial

static func actif() -> bool:
	if _etat < 0:
		_etat = 0 if OS.get_cmdline_user_args().has("--sans-v4") else 1
	return _etat == 1 and PixelFxLoin.actif()

static func _scene() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

# ---------------------------------------------------------------- FOUDRE : zone

## Zone d'électricité : 4 à 6 éclairs pixel qui tombent à des points au hasard du rayon, décalés dans le temps ; chacun avec son impact
## au sol (gerbe d'étincelles), son flash de lumière et son grondement. Les ennemis sous un éclair sont traversés (corps_foudre).
static func zone_foudre(centre: Vector3, rayon: float, duree: float) -> void:
	var n := clampi(4 + int(rayon * 0.5), 4, 6)
	var t0 := 0.05
	var gros := PixelFxLoin.boost(centre)
	for i in n:
		var a := randf() * TAU
		var r := sqrt(randf()) * rayon * 0.9
		var p := centre + Vector3(cos(a) * r, 0.04, sin(a) * r)
		var retard := t0 + i * clampf(duree * 0.75 / n, 0.16, 0.34) + randf() * 0.08
		PixelFx.jouer("foudre_coup", p, {"echelle": randf_range(0.85, 1.15) * minf(gros, 1.4), "retard": retard, "fondu_oeil": false,
			"reduit_proche": Vector3(1.0, 5.0, 0.5)})
		_coup_au_sol(p, retard + 0.33)

## Impact au sol d'un éclair (gerbe, lumière, grondement) à `delai` s : un seul minuteur par éclair.
static func _coup_au_sol(p: Vector3, delai: float) -> void:
	var arbre := _scene()
	if arbre == null:
		return
	arbre.create_timer(delai).timeout.connect(func() -> void:
		if not PixelFxLoin.actif():
			return
		PixelFx.jouer("foudre_etincelles", p, {"echelle": 1.1, "fondu_oeil": false, "reduit_proche": Vector3(1.0, 5.0, 0.5)})
		SonsMagie.coup_foudre(p)
		var g := GestionMagie.obtenir()
		if g != null:
			g.lumiere("foudre_zone%d" % (Time.get_ticks_msec() % 997), p + Vector3.UP * 1.5, Color(0.7, 0.72, 1.0), 6.5, 8.0, 9.0, 0.16)
		var c := corps_proche(p, 1.2)
		if c != null:
			corps_foudre(c, p + Vector3.UP * 1.0, 1.0))

# ---------------------------------------------------------------- FOUDRE : corps

## Corps (ennemi / cible) le plus proche de `p` à moins de `d` m à l'horizontale (colonne du sol à 2,4 m).
static func corps_proche(p: Vector3, d: float) -> Node3D:
	var arbre := _scene()
	if arbre == null:
		return null
	var meilleur: Node3D = null
	var dm := d
	for grp in ["ennemis", "cibles_combat", "cibles_magie"]:
		for n in arbre.get_nodes_in_group(grp):
			if not (n is Node3D) or not (n as Node3D).is_visible_in_tree():
				continue
			var b := (n as Node3D).global_position
			if p.y - b.y < -0.4 or p.y - b.y > 2.4:
				continue
			var dh := Vector2(p.x - b.x, p.z - b.z).length()
			if dh < dm:
				dm = dh
				meilleur = n
	return meilleur

## Segments « os -> premier enfant » du squelette de `cible`, du plus haut au plus bas (monde) : [{a, b}] ; null si pas de squelette.
static func segments(cible: Node3D) -> Array:
	var sqs := cible.find_children("*", "Skeleton3D", true, false)
	if sqs.is_empty():
		return []
	var sq := sqs[0] as Skeleton3D
	var res: Array = []
	for i in sq.get_bone_count():
		var a := sq.global_transform * sq.get_bone_global_pose(i).origin
		for j in sq.get_bone_children(i):
			var b := sq.global_transform * sq.get_bone_global_pose(j).origin
			var l := a.distance_to(b)
			if l > 0.14 and l < 0.7:
				res.append({"a": a, "b": b, "l": l})
				break
	res.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x.a.y + x.b.y) > (y.a.y + y.b.y))
	return res

## Impact de foudre sur un corps : zap du pack au point touché, arcs qui le TRAVERSENT de haut en bas le long des os (un arc par os,
## décalés dans le temps), flash bref de la silhouette, étincelles au sol aux pieds. Rafales (chaîne, zone) : 1 fois / 0,3 s par corps.
static func corps_foudre(cible: Node3D, point: Vector3, force: float) -> void:
	if not is_instance_valid(cible):
		return
	if _en_rafale(cible.get_instance_id(), Time.get_ticks_msec() / 1000.0):
		return
	var gros := clampf(force, 0.6, 1.5)
	PixelFx.jouer("foudre_impact", point, {"echelle": 0.6 * gros, "fondu_oeil": false, "reduit_proche": Vector3(1.0, 4.0, 0.45)})
	var seg := segments(cible)
	var n := seg.size()
	if n > 0:
		# au plus 12 arcs : un os sur deux si le squelette est riche, du haut du crâne aux pieds
		var pas := maxi(1, int(ceil(n / 12.0)))
		var k := 0
		var i := 0
		while i < n:
			var s: Dictionary = seg[i]
			var dir: Vector3 = (s.b - s.a)
			var longueur := maxf(float(s.l), 0.2) * 1.15
			var o: Vector3 = s.a - dir.normalized() * 0.04
			PixelFx.jouer("foudre_arc", o, {"suit": cible, "decalage": o - cible.global_position, "axe": dir, "echelle": longueur / (0.016 * 58.0),
				"retard": 0.02 + float(k) * 0.03 + randf() * 0.015, "fondu_oeil": false, "reduit_proche": Vector3(1.0, 4.0, 0.5)})
			i += pas
			k += 1
	PixelFx.jouer("foudre_etincelles", cible.global_position + Vector3(0, 0.04, 0), {"echelle": 1.0, "retard": 0.12, "fondu_oeil": false})
	flash_corps(cible, 0.16)

## Flash bref (3 paliers, 0,16 s) de la silhouette : couche additive en material_overlay, rendue ensuite telle qu'elle était.
static func flash_corps(cible: Node3D, duree: float) -> void:
	if _mat_flash == null:
		_mat_flash = ShaderMaterial.new()
		_mat_flash.shader = FLASH
	var gain := PixelFxLoin.gain_lieu()
	var mis: Array = []
	for mi in cible.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == null or not m.is_visible_in_tree() or m.mesh == null or mis.size() >= 10:
			continue
		mis.append([m, m.material_overlay])
		m.material_overlay = _mat_flash
	if mis.is_empty():
		return
	var pal := [1.5, 0.9, 0.4]
	var arbre := _scene()
	_mat_flash.set_shader_parameter("force", float(pal[0]) * minf(gain, 1.6))
	for k in range(1, 3):
		arbre.create_timer(duree * k / 3.0).timeout.connect(func() -> void:
			_mat_flash.set_shader_parameter("force", float(pal[k]) * minf(gain, 1.6)))
	arbre.create_timer(duree).timeout.connect(func() -> void:
		for e in mis:
			if is_instance_valid(e[0]) and (e[0] as MeshInstance3D).material_overlay == _mat_flash:
				(e[0] as MeshInstance3D).material_overlay = e[1])

# ---------------------------------------------------------------- TÉNÈBRES (passe 2 : les éléments du pack sont le cœur visible)

const TEN_STATUT := "ombre_voile"   # voile d'ombre + volutes qui montent du corps (outils/pixelfx/gen_ombre_v4b.gd)
const REDUIT_TEN := Vector3(1.0, 5.0, 0.4)

## Impact d'un sort de ténèbres (projectile, souffle) : gerbe de flammes d'ombre GRANDES et claires (liseré violet clair) + petite touffe de
## tentacules au pied ; les pics sombres du jeu sont réduits (voir PixelFxLoin.impact).
static func impact_tenebres(point: Vector3, normale: Vector3, force: float) -> void:
	var e := clampf(force, 0.6, 1.6)
	var b := minf(PixelFxLoin.boost(point), 1.5)
	var p := point + normale * 0.05 - Vector3(0, 0.45 * e, 0)   # le pied de la flamme sous le point touché : la gerbe l'enveloppe au lieu de poser une étagère
	_flamme_ombre(p, {"echelle": 1.5 * e * b, "reduit_proche": PixelFxLoin.REDUIT})
	_flamme_ombre(p + Vector3(0.55, 0.1, 0.2), {"echelle": 1.05 * e * b, "retard": 0.1, "reduit_proche": PixelFxLoin.REDUIT})   # écartée : deux flammes ne se superposent plus en tache
	if normale.y > 0.7:   # au sol : touffe de tentacules ; sur un corps elle poserait une « étagère » à hauteur de poitrine
		PixelFx.jouer("ombre_tentacules", point + normale * 0.05 + Vector3(0, 0.1 * e, 0), {"echelle": 0.6 * e * b, "retard": 0.05, "reduit_proche": PixelFxLoin.REDUIT})

## Arrivée du rayon noir v5 (touche un corps ou le décor) : petites flammes d'ombre, 1 fois / 0,4 s (le rayon, lui, reste celui du jeu).
static func arrivee_rayon(fin: Vector3, normale: Vector3) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if t - _arrivee_t < 0.4:
		return
	_arrivee_t = t
	_flamme_ombre(fin + normale * 0.06, {"echelle": 0.85, "reduit_proche": Vector3(1.0, 4.0, 0.4)})

## Flammes d'ombre laissées par les ténèbres (retour exe 10, 2026-12-02) : la planche du pack BOUCLE, elles restaient donc
## partout sur le passage du rayon noir (et occupaient le plafond de PixelFx). Gardées, mais éteintes : FLAMME_VIE s au total,
## fondu sur la dernière FLAMME_FONDU s ; au plus FLAMME_MAX à la fois (la plus ancienne s'efface plus tôt, en fondu court).
const FLAMME_VIE := 4.5
const FLAMME_FONDU := 1.0
const FLAMME_MAX := 10
const FLAMME_FONDU_COURT := 0.5
static var _flammes: Array[PixelFx] = []

static func _flamme_ombre(p: Vector3, opts: Dictionary) -> PixelFx:
	var vivantes: Array[PixelFx] = []
	for f in _flammes:
		if f != null and is_instance_valid(f) and f.en_cours() and f._p != null and f._p.nom == "ombre_flammes":
			vivantes.append(f)
	_flammes = vivantes
	# plafond : la plus ancienne encore pleine s'efface en fondu court (jamais de coupure sèche)
	var pleines := 0
	for f in _flammes:
		if f._duree - f._t > FLAMME_FONDU_COURT + 0.01:
			pleines += 1
	for f in _flammes:
		if pleines < FLAMME_MAX:
			break
		var reste := f._duree - f._t
		if reste > FLAMME_FONDU_COURT + 0.01:
			# raccourcie : le fondu repart du niveau courant (reste / FLAMME_FONDU) sur FLAMME_FONDU_COURT s
			f._fondu_fin = FLAMME_FONDU_COURT / minf(reste / FLAMME_FONDU, 1.0) if reste < FLAMME_FONDU else FLAMME_FONDU_COURT
			f.prolonger(FLAMME_FONDU_COURT)
			pleines -= 1
	var o := opts.duplicate()
	o["boucle"] = true
	o["duree"] = FLAMME_VIE
	o["fondu_fin"] = FLAMME_FONDU
	var n := PixelFx.jouer("ombre_flammes", p, o)
	if n != null:
		_flammes.append(n)
	return n

## Flammes d'ombre vivantes (tests).
static func flammes_ombre() -> int:
	var n := 0
	for f in _flammes:
		if f != null and is_instance_valid(f) and f.en_cours() and f._p != null and f._p.nom == "ombre_flammes":
			n += 1
	return n

## Zone de ténèbres : le sol se FISSURE d'ombre (à plat), des tentacules et des mains jaillissent des fissures (un grand tentacule au centre),
## des volutes montent entre eux. Les pics du jeu sont réduits (GestionMagie.zone) : ce sont ces éléments qu'on voit, à bonne taille.
static func zone_tenebres(centre: Vector3, rayon: float, duree: float) -> void:
	var b := minf(PixelFxLoin.boost(centre), 1.4)
	var c := centre + Vector3(0, 0.04, 0)
	var d := clampf(duree, 1.2, 3.0)
	var g := clampf(rayon * 0.5, 0.95, 1.7) * b
	PixelFxPlat.jouer("ombre_fissures", centre + Vector3(0, 0.07, 0), {"echelle": clampf(rayon * 2.0 / (92.0 * 0.035), 0.8, 2.6), "ecrasement": 1.0, "vitesse": 1.83 / d})
	var n := clampi(int(rayon * 0.9) + 2, 4, 5)
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / n + randf_range(-0.2, 0.2)
		var r := rayon * randf_range(0.62, 0.85)
		var q := c + Vector3(cos(a) * r, 0, sin(a) * r)
		var ge := g * randf_range(0.85, 1.05)
		PixelFx.jouer("ombre_tentacules" if i % 2 == 1 else "ombre_mains", q + Vector3(0, 0.16 * ge, 0), {"echelle": ge, "retard": 0.22 + i * 0.13, "reduit_proche": REDUIT_TEN})
	for i in 3:   # volutes qui montent entre les tentacules (boucle, sur la durée de la zone)
		var a := a0 + TAU * (float(i) + 0.5) / 3.0
		var r := rayon * 0.4
		PixelFx.jouer("ombre_voile", c + Vector3(cos(a) * r, 0, sin(a) * r), {"echelle": clampf(rayon * 0.4, 0.8, 1.3) * b, "boucle": true, "duree": d * 0.9,
			"retard": 0.3 + i * 0.2, "reduit_proche": REDUIT_TEN, "fondu_oeil": false})
	if COMETES:
		var m := clampi(3 + int(rayon * 0.6), 3, 5)
		for i in m:
			var a := randf() * TAU
			var r := sqrt(randf()) * rayon * 0.8
			PixelFx.jouer("comete_ombre", c + Vector3(cos(a) * r, 0, sin(a) * r), {"echelle": clampf(rayon * 0.3, 0.5, 1.0) * b, "retard": 0.1 + i * 0.28 + randf() * 0.1, "reduit_proche": REDUIT_TEN})

## Réactions d'ombre : cristaux_corrompus (tentacules), flammes_obscures (flammes d'ombre), arcs_violets (volutes d'âmes qui montent).
## Renvoie vrai si prise en charge (l'effet du jeu reste dessiné, PixelFX s'y ajoute).
static func reaction(nom: String, point: Vector3, rayon: float) -> bool:
	var b := minf(PixelFxLoin.boost(point), 1.4)
	var red := REDUIT_TEN
	var p := point + Vector3(0, 0.05, 0)
	var e := clampf(rayon * 0.8, 1.0, 2.0) * b
	match nom:
		"cristaux_corrompus":
			PixelFxPlat.jouer("ombre_fissures", point + Vector3(0, 0.07, 0), {"echelle": clampf(rayon * 1.6 / 3.2, 0.7, 1.8), "ecrasement": 1.0})
			PixelFx.jouer("ombre_tentacules", p + Vector3(0, 0.16 * e, 0), {"echelle": e, "reduit_proche": red, "retard": 0.1})
			PixelFx.jouer("ombre_mains", p + Vector3(0.9, 0.13 * e, -0.5), {"echelle": e * 0.8, "retard": 0.3, "reduit_proche": red})
		"flammes_obscures":
			PixelFx.jouer("ombre_flammes", p, {"echelle": e * 1.6, "reduit_proche": red, "boucle": true, "duree": 1.8})
			PixelFx.jouer("ombre_flammes", p + Vector3(0.7, 0, 0.3), {"echelle": e * 1.2, "reduit_proche": red, "retard": 0.15, "boucle": true, "duree": 1.5})
			PixelFx.jouer("ombre_flammes", p + Vector3(-0.6, 0, -0.4), {"echelle": e, "reduit_proche": red, "retard": 0.3, "boucle": true, "duree": 1.3})
		"arcs_violets":
			PixelFx.jouer("ombre_voile", p, {"echelle": e * 0.9, "reduit_proche": red, "boucle": true, "duree": 1.8, "fondu_oeil": false})
			PixelFx.jouer("ombre_voile", p + Vector3(0.8, 0, 0.2), {"echelle": e * 0.7, "reduit_proche": red, "boucle": true, "duree": 1.5, "retard": 0.25, "fondu_oeil": false})
		_:
			return false
	return true
