class_name Cassable
extends RigidBody3D
## CASSABLES PARTOUT (2026-11-23) : corps rigide GELÉ (FREEZE_MODE_STATIC : exactement un corps statique, coût nul) qui se RÉVEILLE
## quand la télékinésie le saisit (saisi_telekinesie) ou qu'un choc trop faible pour le briser le bouscule (recevoir_choc) ; regelé à
## l'arrêt. Brisé après avoir bougé : morceaux physiques de CasseObjets (sinon les éclats animés d'origine, à sa place).
## OBJET CASSABLE du décor (lot L5) : urne ou tonneau de la crypte et de la grotte. Un coup d'arme (mains.gd : groupe « cassables »,
## frapper()) ou un sort (briser_sort(), appelé par ProjectileSort et les jets de GestionMagie) le brise.
## Fabriqué par CrypteDecor.finir() à partir des triangles que l'objet a versés dans un tampon à part (lot « cass:<id> ») : même
## matière et mêmes couleurs que le décor, mais un maillage et un solide propres (le reste du décor est fusionné par cases de 8 m).
## Casse : le maillage entier est caché, ses triangles sont répartis en ÉCLATS (secteurs × 2 hauteurs ; jamais plus de 7 nœuds, aucun
## RigidBody) qui retombent à la main ; gerbe de gros pixels (GerbePixels), son, et parfois une bourse (scripts/butin.gd) tirée par
## ButinTables.tirer_pour(<id>) (graine stable). État : ButinTables.piller(<id>) → sauvegardé (clé « butin » de monde.gd) ; un objet déjà
## pillé se brise sans bruit au premier contrôle (le monde est bâti avant le chargement de la partie), ses éclats restent au sol.
## Origine du nœud = pied de l'objet (repère de la racine du décor).

## Calque propre (bit 7) : touché par la lame (TraceLame.MASQUE) et par les sorts (rayons sur tous les calques), mais franchissable par
## le joueur et les ennemis (masque 1) : comme avant le lot L5, urnes et tonneaux du décor ne bloquent pas le passage (parcours de test_crypte).
const CALQUE := 64
const GRAVITE := 9.0
const DUREE_VOL := 0.9
const PERIODE := 0.75        ## s entre deux contrôles de l'état « pillé » (une partie chargée arrive après la construction)

var ident := ""
var matiere_objet := ""      ## genre « objet » : matière du modèle (ObjetsVivants.MEUBLES)
var genre := "urne"
var casse := false
var haut := 0.55
var rayon := 0.24
var _mis: Array[MeshInstance3D] = []
var _forme: CollisionShape3D
var _eclats: Array = []      # [{n: MeshInstance3D, v: Vector3 (global), w: Vector3, repos: Vector3 (local), q: Basis}]
var _vol := -1.0
var _veille := 0.0

## Appelé par CrypteDecor.finir() : `tampons` = [{"nom": matériau, "v", "n", "u", "c"}] relatifs à l'origine du nœud.
## `donnees` (genre « objet », télékinésie partout) : [matière, masse kg, bloque le passage] d'un petit objet de composition (ObjetsVivants.MEUBLES).
func monter(id: String, genre_: String, ech: float, tampons: Array, materiaux: Dictionary, boite := Vector3.ZERO, donnees := []) -> void:
	ident = id
	genre = genre_
	name = "Cass_" + id.replace(":", "_")
	haut = (0.95 if genre == "tonneau" else 0.55) * ech
	rayon = (0.38 if genre == "tonneau" else 0.24) * ech
	if boite != Vector3.ZERO:      # caisse : boîte exacte, et elle BLOQUE le passage tant qu'elle est intacte (remplace le solide fixe du décor)
		haut = boite.y
		rayon = maxf(boite.x, boite.z) * 0.5
	for t: Dictionary in tampons:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = t["v"]
		arr[Mesh.ARRAY_NORMAL] = t["n"]
		arr[Mesh.ARRAY_TEX_UV] = t["u"]
		arr[Mesh.ARRAY_COLOR] = t["c"]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, materiaux[t["nom"]])      # (découpe en morceaux physiques après un déplacement : CasseObjets)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = materiaux[t["nom"]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_mis.append(mi)
	var bloquant := boite != Vector3.ZERO and (donnees.is_empty() or bool(donnees[2]))
	collision_layer = CALQUE | (1 if bloquant else 0)
	collision_mask = 0
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	can_sleep = true
	mass = (40.0 if genre == "tonneau" else (18.0 if genre == "caisse" else (4.0 if genre == "tabouret" else 6.0))) * clampf(ech * ech * ech, 0.4, 2.5)
	if not donnees.is_empty():
		matiere_objet = String(donnees[0])
		mass = float(donnees[1]) * clampf(ech * ech * ech, 0.4, 2.5)
	angular_damp = 2.5
	linear_damp = 0.3
	if CasseObjets.actif:
		add_to_group("telekinesable")
	var cs := CollisionShape3D.new()
	if boite != Vector3.ZERO:
		var bs := BoxShape3D.new()
		bs.size = boite
		cs.shape = bs
	else:
		var cyl := CylinderShape3D.new()
		cyl.radius = rayon
		cyl.height = haut
		cs.shape = cyl
	cs.position = Vector3(0, haut * 0.5, 0)
	add_child(cs)
	_forme = cs
	add_to_group("cassables")
	_veille = fposmod(float(ident.hash() % 1000) / 1000.0 * PERIODE, PERIODE)

## Entrée dans l'arbre (fil principal, même pour une crypte bâtie en fil de fond) : inscription au balayage commun.
func _ready() -> void:
	set_physics_process(_eveille)
	if opti_veille and not casse:
		set_process(_vol >= 0.0)      # plus de _process par pièce intacte : un seul balayage pour toutes (voir _sonder)
		if not _veilleurs.has(self):
			_veilleurs.append(self)
		if not _sondage_arme:
			_sondage_arme = true
			get_tree().create_timer(PERIODE).timeout.connect(_sonder.bind(get_tree()))

## Opti cpu_scripts (2026-11-20) : ~100 urnes/tonneaux/caisses intacts gardaient chacun un _process par image pour relire l'état
## « pillé » toutes les PERIODE s ; un seul balayage statique le fait pour tous (mêmes appels, même période ; une pièce gelée ou
## en pause n'est pas relue, comme avant). Le _process ne sert plus qu'à l'envol des éclats. `--sans-opti-cassables` : avant.
static var opti_veille := not ("--sans-opti-cassables" in OS.get_cmdline_user_args())
static var _veilleurs: Array = []
static var _sondage_arme := false

static func _sonder(arbre: SceneTree) -> void:
	var i := 0
	while i < _veilleurs.size():
		var c = _veilleurs[i]
		if not is_instance_valid(c) or c.casse:
			_veilleurs.remove_at(i)
			continue
		i += 1
		if c.is_inside_tree() and c.can_process() and ButinTables.est_pille(c.ident):
			c.casser(false, c.global_position + Vector3(0, c.haut, 0))
	if _veilleurs.is_empty() or not is_instance_valid(arbre):
		_sondage_arme = false
	else:
		arbre.create_timer(PERIODE).timeout.connect(_sonder.bind(arbre))

func est_casse() -> bool:
	return casse

## Coup d'arme (mains.gd, « cassable ») : cède toujours, léger ou puissant.
func frapper(_puissant: bool, origine: Vector3) -> bool:
	if casse or incassable():
		return false
	casser(true, origine)
	return true

## Cassables partout (contrat ImpactsLances) : choc d'un objet lancé (ou de cet objet contre le décor) ; énergie ½·m·v² contre le seuil
## de la matière (CasseObjets : urne = poterie, tonneau cerclé, caisse = bois). Vrai si l'objet est brisé.
func recevoir_choc(vitesse: Vector3, masse: float, point: Vector3) -> bool:
	if casse:
		return false
	var e := CasseObjets.energie(vitesse, masse)
	if e < CasseObjets.seuil(matiere()):
		if e > 15.0:
			CasseObjets.son_choc(self, matiere(), point, e)
		if e > 2.0 and CasseObjets.actif:      # bousculé : réveillé et poussé (quantité de mouvement partagée)
			reveiller()
			apply_impulse.call_deferred(vitesse * masse * 0.5, point - global_position)
		return false
	casser(true, point)
	return true

## Petit objet de composition en fer, tissu ou nourriture (genre « objet ») : rebondit au lieu de se briser.
func incassable() -> bool:
	return matiere_objet != "" and not CasseObjets.fragile(matiere_objet)

func matiere() -> String:
	if matiere_objet != "":
		return matiere_objet
	return {"tonneau": "tonneau", "caisse": "bois", "tabouret": "meuble_leger"}.get(genre, "poterie")

# ------------------------------------------------------------------------------------------------ télékinésie (cassables partout)

var deplace := false        ## a bougé depuis sa pose (la casse utilise alors les morceaux physiques)
var tenu := false
var _eveille := false
var _repos := 0.0
var _v_prec := Vector3.ZERO
var _entier: ArrayMesh

func masse_telekinesie() -> float:
	return mass

## Saisi par la télékinésie : devient un corps dynamique (masque du décor), ne se rendort pas tant qu'il est tenu.
func saisi_telekinesie(saisi: bool) -> void:
	if casse:
		return
	tenu = saisi
	if saisi:
		reveiller()

func reveiller() -> void:
	if casse or _eveille:
		return
	_eveille = true
	deplace = true
	_repos = 0.0
	collision_mask = 1 | CALQUE
	freeze = false
	sleeping = false
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_contact):
		body_entered.connect(_contact)
	set_physics_process(true)

func _physics_process(dt: float) -> void:
	if not _eveille:
		set_physics_process(false)
		return
	_v_prec = linear_velocity
	if tenu:
		return
	if linear_velocity.length() < 0.08 and angular_velocity.length() < 0.25:
		_repos += dt
	else:
		_repos = 0.0
	if _repos > 0.4 or global_position.y < -500.0:      # immobile : regelé là où il est (corps statique)
		_eveille = false
		contact_monitor = false
		collision_mask = 0
		freeze = true
		set_physics_process(false)

## Chute, choc contre le décor : brisé si l'énergie perdue dépasse le seuil de la matière.
func _contact(_autre: Node) -> void:
	if casse or tenu or not _eveille:
		return
	var dv := _v_prec - linear_velocity
	if dv.length() > 2.0 and CasseObjets.energie(dv, mass) >= CasseObjets.seuil(matiere()):
		casser.call_deferred(true, global_position)

## Tous les morceaux du modèle en un maillage (une surface par matériau), repère du nœud : découpe des morceaux physiques.
func _maillage_entier() -> ArrayMesh:
	if _entier != null:
		return _entier
	_entier = ArrayMesh.new()
	for mi in _mis:
		var m := mi.mesh
		if m == null or m.get_surface_count() == 0:
			continue
		_entier.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(0))
		_entier.surface_set_material(_entier.get_surface_count() - 1, mi.material_override)
	return _entier

## Sort (projectile ou jet) : `point` = impact.
func briser_sort(point: Vector3) -> void:
	if not casse and not incassable():
		casser(true, point)

## Sort de ZONE (explosion, nova, tempête… GestionMagie.zone) : brise tous les cassables dont le volume touche le disque de rayon `rayon`
## (distance horizontale du centre à l'objet, et hauteur à moins de `rayon` + hauteur de l'objet), comme un coup d'épée.
static func briser_zone(arbre: SceneTree, centre: Vector3, rayon: float) -> int:
	var n := 0
	for c in arbre.get_nodes_in_group("cassables"):
		if not (c is Cassable) or (c as Cassable).casse or (c as Cassable).incassable():
			continue
		var o := c as Cassable
		var d := Vector2(o.global_position.x - centre.x, o.global_position.z - centre.z).length() - o.rayon
		var dy := maxf(maxf(o.global_position.y - centre.y, centre.y - (o.global_position.y + o.haut)), 0.0)
		if d <= rayon and dy <= rayon:
			o.briser_sort(centre)
			n += 1
	return n

## Caisses posées SUR celle-ci (leur pied à la hauteur de son dessus, emprise qui se recouvre) : privées d'appui, elles se brisent aussi.
func _briser_dessus(avec_effets: bool) -> void:
	if genre != "caisse" or not is_inside_tree():
		return
	var dessus := global_position.y + haut
	for c in get_tree().get_nodes_in_group("cassables"):
		var o := c as Cassable
		if o == null or o == self or o.casse or o.genre != "caisse":
			continue
		if absf(o.global_position.y - dessus) > 0.2:
			continue
		if Vector2(o.global_position.x - global_position.x, o.global_position.z - global_position.z).length() > rayon + o.rayon:
			continue
		if avec_effets:      # elle perd son appui : un instant, puis elle tombe en morceaux
			var o_ref: WeakRef = weakref(o)      # références faibles (objet ou tablier libérés avant la minuterie : « Lambda capture … was freed »)
			var moi_ref: WeakRef = weakref(self)
			get_tree().create_timer(0.18).timeout.connect(func() -> void:
				var oo: Node = o_ref.get_ref()
				var moi: Node3D = moi_ref.get_ref()
				if oo != null and moi != null and not oo.casse:
					oo.casser(true, moi.global_position + Vector3(0, haut, 0)))
		else:
			o.casser(false, global_position + Vector3(0, haut, 0))

func _process(dt: float) -> void:
	if _vol >= 0.0:
		_animer(dt)
	if casse:
		if _vol < 0.0:
			set_process(false)
		return
	_veille += dt
	if _veille >= PERIODE:
		_veille = 0.0
		if ButinTables.est_pille(ident):
			casser(false, global_position + Vector3(0, haut, 0))

func casser(avec_effets: bool, origine: Vector3) -> void:
	if casse:
		return
	casse = true
	remove_from_group("cassables")
	collision_layer = 0
	if _forme != null:
		_forme.set_deferred("disabled", true)
	var centre := global_position + global_transform.basis.y * haut * 0.5
	var v_corps := linear_velocity if not freeze else Vector3.ZERO
	_eveille = false
	set_physics_process(false)
	if not freeze:
		set_deferred("freeze", true)
	_briser_dessus(avec_effets)
	if deplace and avec_effets and is_inside_tree():      # déplacé (saisi, bousculé) : vrais morceaux physiques là où il est
		CasseObjets.eclater(get_parent() as Node3D, _maillage_entier(), global_transform, matiere(), mass, origine, v_corps, ident.hash())
	else:
		_eclater(avec_effets, centre, origine)
	for mi in _mis:
		mi.visible = false
	if not avec_effets:
		return
	var dir := centre - origine
	dir.y = 0.0
	dir = (dir.normalized() if dir.length() > 0.01 else Vector3.UP) * 0.6 + Vector3.UP
	var matiere := "bois" if genre in ["tonneau", "caisse", "tabouret"] else "pierre"
	GerbePixels.emettre(self, centre, dir.normalized(), matiere, CasseObjets.force_casse(matiere, 1.5))   # sobriété : 3 éclats
	if CasseObjets.POUSSIERE_CASSE_ACTIF:
		GerbePixels.emettre(self, global_position + Vector3(0, 0.1, 0), Vector3.UP, "poussiere", 0.9)
	PixelFxMonde.poussiere(global_position + Vector3(0, 0.05, 0), 0.9)
	Sons.jouer_a(self, ["impactWood_heavy_000"] if genre in ["tonneau", "caisse", "tabouret"] else ["impactPlate_medium_000", "impactPlate_medium_001"], centre, 2.0)
	# coop : le contenu va au premier arrivé (l'hôte arbitre) ; hors ligne : pillé et versé tout de suite, comme avant
	var moi_ref: WeakRef = weakref(self)      # coop : la réponse de l'hôte peut arriver après la libération du contenant
	ReseauLieux.reclamer(ident, func() -> void:
		ButinTables.piller(ident)
		var moi: Cassable = moi_ref.get_ref()
		if moi != null:
			moi._butin(centre), Callable(), "contenant")

## Éclats : les triangles de chaque surface sont rangés par secteur (angle autour de l'axe) et par moitié (haut / bas).
func _eclater(avec_effets: bool, centre: Vector3, origine: Vector3) -> void:
	var secteurs := 3
	var morceaux := {}     # clé (secteur, étage) -> {surface (matériau) -> {v, n, u, c}}
	for mi in _mis:
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uu: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var cc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for q in range(0, v.size(), 3):
			var c := (v[q] + v[q + 1] + v[q + 2]) / 3.0
			var s := clampi(int((atan2(c.z, c.x) + PI) / TAU * secteurs), 0, secteurs - 1)
			var e := 1 if c.y > haut * 0.5 else 0
			var cle := s * 2 + e
			if not morceaux.has(cle):
				morceaux[cle] = {}
			var par_mat: Dictionary = morceaux[cle]
			if not par_mat.has(mi):
				par_mat[mi] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray()]
			var b: Array = par_mat[mi]      # tableaux compactés : modifiés en place (pas de copie par le transtypage)
			for k in 3:
				b[0].append(v[q + k])
				b[1].append(nn[q + k])
				b[2].append(uu[q + k])
				b[3].append(cc[q + k])
	var rng := RandomNumberGenerator.new()
	rng.seed = ident.hash()
	var cles: Array = morceaux.keys()
	cles.sort()
	var hors := centre - origine
	hors.y = 0.0
	hors = hors.normalized() if hors.length() > 0.01 else Vector3.ZERO
	for cle in cles:
		var par_mat: Dictionary = morceaux[cle]
		# centre du morceau (moyenne de ses sommets) : le nœud d'éclat y est posé, les sommets recentrés
		var somme := Vector3.ZERO
		var nb := 0
		for mi in par_mat:
			for p: Vector3 in par_mat[mi][0]:
				somme += p
				nb += 1
		if nb == 0:
			continue
		var cen := somme / float(nb)
		var m := ArrayMesh.new()
		var mats: Array[Material] = []
		for mi in par_mat:
			var b: Array = par_mat[mi]
			var vv: PackedVector3Array = b[0]
			for k in vv.size():
				vv[k] -= cen
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = vv
			arr[Mesh.ARRAY_NORMAL] = b[1]
			arr[Mesh.ARRAY_TEX_UV] = b[2]
			arr[Mesh.ARRAY_COLOR] = b[3]
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mats.append((mi as MeshInstance3D).material_override)
		var ec := MeshInstance3D.new()
		ec.mesh = m
		for k in mats.size():
			ec.set_surface_override_material(k, mats[k])
		ec.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ec)
		ec.position = cen
		var taille := m.get_aabb().size
		var repos_y := minf(taille.x, minf(taille.y, taille.z)) * 0.4
		var dehors := Vector3(cen.x, 0.0, cen.z)
		dehors = dehors.normalized() if dehors.length() > 0.01 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		var rep := Vector3(cen.x, repos_y, cen.z) + dehors * rng.randf_range(0.12, 0.3)
		var q := Basis.from_euler(Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2)))
		var e := {"n": ec, "repos": rep, "q": q, "q0": Basis(),
			"v": (global_transform.basis * (dehors * rng.randf_range(1.2, 2.6) + Vector3.UP * rng.randf_range(1.6, 3.2))) + hors * 0.8,
			"w": Vector3(rng.randf_range(-6, 6), rng.randf_range(-6, 6), rng.randf_range(-6, 6))}
		_eclats.append(e)
		if not avec_effets:
			ec.position = rep
			ec.basis = q
	if avec_effets:
		_vol = 0.0
		set_process(true)      # envol des éclats (_animer)
	else:
		_vol = -1.0

func _animer(dt: float) -> void:
	_vol += dt
	var fin := _vol >= DUREE_VOL
	for e: Dictionary in _eclats:
		var ec: MeshInstance3D = e["n"]
		if fin:
			ec.position = e["repos"]
			ec.basis = e["q"]
			continue
		var vit: Vector3 = e["v"]
		vit.y -= GRAVITE * dt
		e["v"] = vit
		var p := ec.position + (global_transform.basis.inverse() * vit) * dt
		var plancher: float = (e["repos"] as Vector3).y
		if p.y < plancher:      # sol : l'éclat s'arrête là où il est tombé (plat, à plat sur le pied de l'objet)
			p.y = plancher
			vit = Vector3.ZERO
			e["v"] = vit
		ec.position = p
		var w: Vector3 = e["w"]
		if vit != Vector3.ZERO:
			ec.rotate_object_local(w.normalized(), w.length() * dt)
		else:
			ec.basis = ec.basis.orthonormalized().slerp(e["q"], minf(dt * 12.0, 1.0))
	if fin:
		_vol = -1.0

## Parfois une petite bourse (table « urne » / « tonneau » de data/butin/contenants.json) ; la liste est tirée à graine fixe.
func _butin(_centre: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.get("joueur") == null:      # (tests : la scène est ajoutée à la racine sans devenir la scène courante)
		scene = null
		for n in get_tree().root.get_children():
			if n.get("joueur") != null and n.get("hud") != null:
				scene = n
				break
	if scene == null:
		return
	var joueur: Variant = scene.get("joueur")
	var hud: Variant = scene.get("hud")
	if joueur == null or hud == null:
		return
	var zone := ident.get_slice(":", 0)
	if ButinTables.table_pour(genre, zone) == "":
		return      # (tabouret : rien dedans)
	var liste := ButinTables.tirer_pour(ident, ButinTables.table_pour(genre, zone), zone)
	var contenu := ButinTables.contenu(liste)
	if contenu.is_empty():
		return
	var b := Node3D.new()
	b.set_script(preload("res://scripts/butin.gd"))
	b.joueur = joueur
	b.hud = hud
	b.contenu = contenu
	get_parent().add_child(b)
	b.global_position = global_position + Vector3(0, 0.25, 0)
