class_name ReperesAllies
extends Control
## REPÈRES DES ALLIÉS (multijoueur) : voir où sont nos alliés dans la vue 3D, de loin et à travers les murs.
## Un petit losange runique (police et palette du HUD) à la hauteur de la tête de chaque autre joueur, avec sa distance en mètres
## (et son nom ; le Label3D d'AvatarDistant est alors caché (layers = 0) pour ne pas doubler le nom). TAILLE CONSTANTE à l'écran (dessin 2D du
## HUD, aucune échelle par distance). Masqué par le relief ou un bâtiment (rayon caméra -> tête) : losange creux, atténué.
## Hors champ ou DERRIÈRE le joueur : le losange se colle au bord de l'écran avec une flèche vers l'allié.
## États : debout = or ; À TERRE = rouge qui clignote, jamais atténué par un mur (c'est lui qu'il faut relever) ; mort = gris.
## Aucun repère en solo (pas d'AvatarsCoop) ni pendant un menu / la mort du joueur. Option : Options > « Repères des alliés »
## (Jeu.option("jeu", "reperes_allies"), activée par défaut). Posé par hud.gd ; les avatars viennent du nœud « AvatarsCoop » frère du joueur.

const FOND := Color("#0b0f1a")
const OR := Color("#c9a867")   # or terni (pas d'or criard)
const PARCHEMIN := Color("#e8e0c8")
const ROUGE := Color("#e0453a")
const ROUGE_TEXTE := Color("#ff7b68")   # texte « À terre » : plus clair que le losange pour rester lisible sur fond de nuit
const GRIS := Color("#8a96ad")
const R := 8                       # demi-diagonale du losange (px logiques du HUD)
const MARGE := 22.0                # distance au bord (côtés) de l'écran des repères hors champ
const MARGE_HAUT := 26.0           # sous la boussole
const MARGE_BAS := 72.0            # au-dessus de la barre des raccourcis
const HAUT_DEBOUT := 2.35          # m au-dessus des pieds : repère au-dessus du nom flottant
const HAUT_ACCROUPI := 1.95
const HAUT_A_TERRE := 1.05
const HAUT_VISEE := 1.5            # m : le rayon d'occlusion vise le buste
const PERIODE_RAYON := 0.12        # s entre deux rayons d'occlusion (par allié, décalés)
const ALPHA_MASQUE := 0.75
const CLIGNOTE := 2.6              # Hz du clignotement « à terre »
const ALPHA_CLIGNOTE_BAS := 0.4    # alpha de la phase sombre du clignotement
## Captures / tests : vrai = le clignotement « à terre » reste en phase claire.
static var clignote_fixe := false

var joueur: Node
var hud: Control
var _police: Font
var _acces_t := 0.0
var _ac: Node
var _etiquettes_cachees := false
var _largeurs := {}                # texte -> largeur (px)
var _masque := {}                  # id -> [bool masqué, float alpha lissé, float prochain rayon]
var cout_us := 0                   # temps cumulé (µs) de _process + _draw : mesure de coût (bancs)
var cout_rayons_us := 0            # dont rayons d'occlusion (µs cumulés)
var n_rayons := 0
var dessines := 0                  # nombre de repères dessinés à la dernière image (tests)
var derniers: Array = []           # [{id, nom, dist, etat, hors_champ, masque, pos}] de la dernière image (tests, planches)

static func option_active() -> bool:
	return bool(Jeu.option("jeu", "reperes_allies"))

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_police = Palette.police()

func _process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var actif := _actif()
	if actif or not derniers.is_empty():
		queue_redraw()
	if not actif:
		derniers.clear()
		if _etiquettes_cachees:
			_etiquettes_cachees = false
			for a in avatars().values():
				if a.etiquette != null:
					a.etiquette.layers = 1
	cout_us += Time.get_ticks_usec() - t0

func _actif() -> bool:
	if joueur == null or not is_instance_valid(joueur) or not option_active() or joueur.get("mort") == true:
		return false
	if hud != null and is_instance_valid(hud) and hud.get("panneau_ouvert") == true:
		return false
	return not avatars().is_empty()

## Avatars distants (id -> AvatarDistant) ; {} en solo.
func avatars() -> Dictionary:
	var t := Time.get_ticks_msec() / 1000.0
	if (_ac == null or not is_instance_valid(_ac)) and t >= _acces_t:
		_acces_t = t + 0.5
		var p := joueur.get_parent() if joueur != null and joueur.is_inside_tree() else null
		_ac = p.get_node_or_null("AvatarsCoop") if p != null else null
	if _ac == null or not is_instance_valid(_ac):
		return {}
	return _ac.avatars

# ------------------------------------------------------------------------------------------------ géométrie (statique, testable)

## Projette `p` (monde) pour la caméra `cam` sur un écran logique de taille `taille` (`vers_local` : viewport -> repère du contrôle).
## Renvoie {pos: Vector2 (dans l'écran, collé au bord si hors champ), hors: bool, derriere: bool, dir: Vector2 (vers l'allié, sortant), angle: float (rad)}.
## Hors champ devant : direction écran = (x, -y) du point dans le repère de la caméra ; derrière : côté où il faut tourner, penché vers le bas, puis intersection avec le rectangle réduit de `marge`.
static func projeter(cam: Camera3D, p: Vector3, taille: Vector2, vers_local := Transform2D.IDENTITY, marge := MARGE) -> Dictionary:
	var l := cam.global_transform.affine_inverse() * p
	var derriere := l.z > 0.0
	var centre := taille * 0.5
	var zone := Rect2(Vector2(marge, MARGE_HAUT), taille - Vector2(2.0 * marge, MARGE_HAUT + MARGE_BAS))   # zone où un repère « plein champ » reste lisible
	if l.z < -0.05:   # (dans le plan de la caméra, unproject_position échoue : traité comme hors champ)
		var s := vers_local * cam.unproject_position(p)
		if zone.has_point(s):
			return {"pos": s, "hors": false, "derriere": false, "dir": (s - centre).normalized() if s != centre else Vector2.DOWN, "angle": (s - centre).angle()}
	var d := Vector2(l.x, -l.y)
	if derriere:   # derrière soi : du côté où il faut tourner, penché vers le bas ; pile derrière = bas de l'écran
		d = Vector2(l.x, absf(l.z) * 0.35)
	if d.length() < 0.001:
		d = Vector2.DOWN
	d = d.normalized()
	var tx := INF if absf(d.x) < 0.0001 else ((zone.end.x - centre.x) / d.x if d.x > 0.0 else (zone.position.x - centre.x) / d.x)
	var ty := INF if absf(d.y) < 0.0001 else ((zone.end.y - centre.y) / d.y if d.y > 0.0 else (zone.position.y - centre.y) / d.y)
	return {"pos": centre + d * minf(tx, ty), "hors": true, "derriere": derriere, "dir": d, "angle": d.angle()}

# ------------------------------------------------------------------------------------------------ occlusion

## Vrai si un décor (corps statique) s'interpose entre l'œil `de` et le point `vers`. Les corps mobiles (joueurs, ennemis, objets) ne masquent pas.
func _est_masque(de: Vector3, vers: Vector3) -> bool:
	if not joueur.is_inside_tree():
		return false
	var espace: PhysicsDirectSpaceState3D = joueur.get_world_3d().direct_space_state
	var exclus: Array[RID] = [(joueur as CollisionObject3D).get_rid()]
	for _i in 4:
		var q := PhysicsRayQueryParameters3D.create(de, vers, 1, exclus)
		var h := espace.intersect_ray(q)
		if h.is_empty():
			return false
		var c: Object = h["collider"]
		if c is StaticBody3D:
			return true
		exclus.append(h["rid"])   # mobile : ne masque pas, on retire et on relance
	return false

func _etat_masque(id: int, cam: Camera3D, cible: Vector3, dt_s: float) -> float:
	var m: Array = _masque.get(id, [false, 1.0, 0.0])
	var t := Time.get_ticks_msec() / 1000.0
	if t >= m[2]:
		var t_r := Time.get_ticks_usec()
		m[0] = _est_masque(cam.global_position, cible)
		cout_rayons_us += Time.get_ticks_usec() - t_r
		n_rayons += 1
		m[2] = t + PERIODE_RAYON * (1.0 + 0.1 * (id % 5))
	m[1] = move_toward(m[1], 0.0 if m[0] else 1.0, 6.0 * dt_s)
	_masque[id] = m
	return m[1]   # 1 = dégagé, 0 = masqué

# ------------------------------------------------------------------------------------------------ dessin

func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	dessines = 0
	derniers.clear()
	if _actif() and joueur.get("camera") is Camera3D and (joueur.camera as Camera3D).is_inside_tree():
		_dessiner(joueur.camera)
	cout_us += Time.get_ticks_usec() - t0

func _dessiner(cam: Camera3D) -> void:
	var vers_local := get_global_transform_with_canvas().affine_inverse()
	var dt_s := get_process_delta_time()
	var tps := Time.get_ticks_msec() / 1000.0
	var vivants := {}
	for id: int in avatars():
		var a = avatars()[id]
		var n: Node3D = a.noeud
		if n == null or not is_instance_valid(n) or n.global_position.y < -50.0:   # pas encore reçu d'instantané (caché sous le sol)
			continue
		vivants[id] = true
		if a.etiquette != null and a.etiquette.layers != 0:
			a.etiquette.layers = 0   # le repère écrit déjà le nom
		var fl := int(a.flags)
		var mort := (fl & AvatarDistant.F_MORT) != 0
		var a_terre := (fl & AvatarDistant.F_A_TERRE) != 0 and not mort
		var accroupi := (fl & AvatarDistant.F_ACCROUPI) != 0
		var haut := HAUT_A_TERRE if a_terre else (HAUT_ACCROUPI if accroupi else HAUT_DEBOUT)
		var p := n.global_position + Vector3.UP * haut
		var dist := cam.global_position.distance_to(n.global_position + Vector3.UP * 1.0)
		var degage := _etat_masque(id, cam, n.global_position + Vector3.UP * HAUT_VISEE, dt_s)
		var g := projeter(cam, p, size, vers_local)
		var etat := "terre" if a_terre else ("mort" if mort else "debout")
		var alpha := 1.0
		var hors: bool = g["hors"]
		if not hors:   # hors champ il n'y a pas de mur « devant » : seulement le losange du bord, plein
			alpha = lerpf(ALPHA_MASQUE, 1.0, degage)
			if a_terre:
				alpha = lerpf(0.8, 1.0, degage)
		var coul := ROUGE if a_terre else (GRIS if mort else OR)
		if a_terre:   # clignote : plein 65 % du temps, puis sombre
			alpha *= 1.0 if clignote_fixe or fmod(tps * CLIGNOTE, 1.0) < 0.65 else ALPHA_CLIGNOTE_BAS
		elif mort:
			alpha *= 0.55
		derniers.append({"id": id, "nom": a.nom, "dist": dist, "etat": etat, "hors_champ": hors, "derriere": g["derriere"],
			"masque": degage < 0.5, "pos": g["pos"], "alpha": alpha})
		dessines += 1
		_repere(g["pos"], hors, g["dir"], String(a.nom), dist, etat, coul, alpha, degage < 0.5 and not hors, bool(g["derriere"]))
	for id in _masque.keys():
		if not vivants.has(id):
			_masque.erase(id)
	_etiquettes_cachees = true

func _repere(pos: Vector2, hors: bool, dir: Vector2, nom: String, dist: float, etat: String, coul: Color, alpha: float, masque: bool, derriere := false) -> void:
	var c := Vector2(roundf(pos.x), roundf(pos.y))
	var h_txt := float(_police.get_height(Palette.TAILLE_POLICE))
	if not hors:
		c.y = _eviter_invite(c, h_txt)
	if hors and derriere:   # demi-tour : le repère est en bas, le symbole indique de quel côté se retourner
		_demi_tour(c + Vector2(signf(dir.x) * (R + 7) if absf(dir.x) > 0.05 else R + 7.0, -5.0), dir.x >= -0.05, coul, alpha)
	elif hors:   # flèche sortante, pointe vers l'allié
		_fleche(c + (dir * (R + 6)).round(), dir, coul, alpha)
	_losange(c, coul, alpha, masque)
	var distance := "%d m" % roundi(dist) if dist < 1000.0 else "%.1f km" % (dist / 1000.0)
	var bas := distance if etat == "debout" else ("À terre  " if etat == "terre" else "Tombé  ") + distance
	var a_txt := alpha * (0.7 if masque else 1.0)   # masqué par un mur : le texte s'efface aussi
	var y_bas := c.y + R + 3 + h_txt - 4
	if hors and dir.y > 0.5:   # collé en bas : les textes passent AU-DESSUS du losange
		y_bas = c.y - R - 4 - h_txt + 2
	_texte(Vector2(c.x, y_bas), bas, (ROUGE_TEXTE if etat == "terre" else coul.lightened(0.35)) if etat != "debout" else PARCHEMIN, a_txt)
	var y_haut := y_bas - h_txt - 1 if (hors and dir.y > 0.5) else c.y - R - 4
	_texte(Vector2(c.x, y_haut), nom, PARCHEMIN, a_txt)

## Zone de l'invite d'action (« E  Parler à X », dessinée par dialogue.gd sous le réticule) : le repère, texte compris, ne la recouvre pas.
## Renvoie la hauteur y à donner au repère (décalé vers le HAUT si son bloc chevauche l'invite), sinon celle d'origine.
func _eviter_invite(c: Vector2, h_txt: float) -> float:
	var m: Node = joueur.get_parent() if joueur != null and joueur.is_inside_tree() else null
	var d: Object = m.get("dialogue") if m != null else null
	var inv: Variant = d.get("_invite") if d != null else null
	if not (inv is Control) or not (inv as Control).visible:
		return c.y
	var cx := floorf(size.x * 0.5)
	var zone := Rect2(cx - 110.0, floorf(size.y * 0.5) + 12.0, 220.0, 32.0)
	var bloc := Rect2(c.x - 45.0, c.y - R - 4 - h_txt, 90.0, 2.0 * R + 8.0 + 2.0 * h_txt)
	if not bloc.intersects(zone):
		return c.y
	return zone.position.y - 2.0 - (R + 4.0 + h_txt)   # bas du bloc juste au-dessus de la zone

## Symbole « demi-tour » (arche + pointe de flèche vers le bas), côté `droite` ou gauche : l'allié est derrière soi.
func _demi_tour(c: Vector2, droite: bool, coul: Color, alpha: float) -> void:
	var pts: Array[Vector2i] = []
	for x in range(2, 7):
		pts.append(Vector2i(x, 0))
	for y in range(1, 6):
		pts.append(Vector2i(0 if y > 1 else 1, y))
	pts.append_array([Vector2i(7, 1), Vector2i(8, 2), Vector2i(8, 3), Vector2i(8, 4)])
	pts.append_array([Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 5), Vector2i(10, 5), Vector2i(7, 6), Vector2i(8, 6), Vector2i(9, 6), Vector2i(8, 7)])
	var mx := 1.0 if droite else -1.0
	var o := Vector2(c.x - 5.0 * mx - (0.0 if droite else 1.0), c.y - 3.0)
	for passe in 2:
		var g := 1 if passe == 0 else 0
		var col := Color(FOND, alpha * 0.9) if passe == 0 else Color(coul.lightened(0.2), alpha)
		for q in pts:
			draw_rect(Rect2(o.x + q.x * mx - g, o.y + q.y - g, 1 + 2 * g, 1 + 2 * g), col)

## Largeur d'un texte (mise en cache : la distance ne change que d'un mètre à la fois).
func _largeur(s: String) -> float:
	if not _largeurs.has(s):
		if _largeurs.size() > 400:
			_largeurs.clear()
		_largeurs[s] = _police.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.TAILLE_POLICE).x
	return _largeurs[s]

func _texte(milieu: Vector2, s: String, coul: Color, alpha: float) -> void:
	var l := _largeur(s)
	var x := clampf(roundf(milieu.x - l * 0.5), 2.0, size.x - l - 2.0)
	var o := Vector2(x, roundf(milieu.y))
	draw_string_outline(_police, o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.TAILLE_POLICE, 2, Color(FOND, alpha))
	draw_string(_police, o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.TAILLE_POLICE, Color(coul, alpha))

## Losange runique : liseré sombre de 1 px (lisible sur la neige), anneau de la couleur de l'état, fond sombre, rune Algiz claire au centre ;
## masqué par un mur : fond quasi transparent, rune de la couleur de l'état (creux).
func _losange(c: Vector2, coul: Color, alpha: float, creux: bool) -> void:
	_rangees(c, R + 1, Color(FOND, alpha * 0.95))
	_rangees(c, R, Color(coul, alpha))
	var rune := Color(PARCHEMIN, alpha)
	if creux:
		_rangees(c, R - 2, Color(FOND, alpha * 0.8))
		rune = Color(coul, alpha)
	else:
		_rangees(c, R - 2, Color(coul.darkened(0.6), alpha))
	var x := c.x
	var y := c.y
	for k in 5:   # hampe de la rune
		draw_rect(Rect2(x, y - 1 + k, 1, 1), rune)
	for pt in [Vector2(-1, -2), Vector2(-2, -3), Vector2(1, -2), Vector2(2, -3), Vector2(0, -2)]:   # les deux branches (Algiz)
		draw_rect(Rect2(x + pt.x, y + pt.y, 1, 1), rune)

## Losange plein de demi-diagonale r centré sur le pixel c : un seul polygone aux sommets entiers (arêtes à 45°, escalier de pixels net).
func _rangees(c: Vector2, r: int, coul: Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(c.x + 0.5, c.y - r), Vector2(c.x + r + 1.0, c.y + 0.5),
		Vector2(c.x + 0.5, c.y + r + 1.0), Vector2(c.x - r, c.y + 0.5)]), coul)

## Pointe de flèche en petits carrés 2x2 (pixel art, tournée vers `dir`) : liseré sombre puis couleur de l'état.
func _fleche(c: Vector2, dir: Vector2, coul: Color, alpha: float) -> void:
	var n := Vector2(-dir.y, dir.x)
	for passe in 2:
		var g := 1.0 if passe == 0 else 0.0   # passe 0 : liseré (plus large d'un pixel)
		var col := Color(FOND, alpha * 0.85) if passe == 0 else Color(coul, alpha)
		for i in 4:
			var avance := 4.0 - i * 2.0
			for j in range(-i, i + 1):
				var q := (c + dir * avance + n * (j * 1.5)).round()
				draw_rect(Rect2(q.x - 1 - g, q.y - 1 - g, 2 + 2 * g, 2 + 2 * g), col)
