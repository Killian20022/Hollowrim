class_name GrotteJeu
extends RefCounted
## Gameplay d'une grotte du kit : transforme les POINTS D'ACCROCHE de Grotte.accroches (ennemis, coffres, ressources, interactions,
## mécanismes, lieux) en nœuds du monde, et gère leur état (sauvegarde par quetes.vus, mort du joueur, apparition progressive).
##
##  - coffres : interactifs « Ouvrir » (contenu {objet: n}) ; état quetes.vus["<pref>:<id>"] ; pièces au sac à l'ouverture (gerbe
##    BUTIN), objets dans la fenêtre de butin (FenetreButin ; laissés : ButinTables.restes, « Fouiller le coffre ») ; ouvert même après la mort.
##  - ressources : minerais, cristaux, champignons (ids d'Inventaire.OBJETS) ; état quetes.vus["<pref>:res_<id>"].
##  - interactions (récit) : journal, registre… : texte (clé de quetes.texte ou lignes), objet remis, événement de quête signalé.
##  - mécanismes : « mur_fragile » via Mecanisme.mur_fragile (cède au coup puissant ; état géré par Mecanisme, relu à la mort).
##  - lieux : événement (ex. « lieu:camp_hrafn ») signalé quand le joueur approche.
##  - ennemis : bandits (« sbire » habillé, tenue = indice de TENUES, corps Humain ; --persos-kit : PersoDefs), archers (option « archer » ; « poste » sur corniche), chef (« boss »),
##    patrouilles. Créés par petits groupes quand le joueur s'approche ; identifiants FIXES (ceux des données) ; ceux tués dans une partie
##    chargée (`acces.morts_charges`) ne reviennent pas.
##  - lumières : seules les plus proches sont allumées (au plus MAX_LUM, à moins de 26 m).
##  - ambiance (refonte matières) : ambiante sombre et neutre (les ombres tombent presque au noir, plus de « bleu plastique »),
##    brume noire (densité de Grotte.ambiance inchangée, vérifiée par test_grotte_acces) ; la couleur vient des lanternes orange et des accents froids (jour, lac, cristaux).
## Le préfixe des états est def["id"] ("grotte").

const BUTIN := preload("res://scripts/butin.gd")
const MAX_LUM := 9
const AMBIANTE := Color(0.26, 0.31, 0.40)   # passe 2 kit : gris à peine froid (plus le bleu saturé uniforme) ; le chaud vient des lanternes, le froid des cristaux et du jour
const AMBIANTE_E := 3.5
const BRUME_C := Color(0.14, 0.24, 0.42)   # v2 : brume bleu glacé (le fond s'éclaire, le premier plan reste sombre)
const BRUME_D := 0.022
const DIST_APPARITION := 46.0

## Tenues des bandits (corps Humain) : [tenue, étoffes, coiffure, teinte des cheveux, barbe] ; indice 4 = Hrafn, le chef (casque nasal ;
## mante de fourrure brune, plus sombre que celle des bandits : la fourrure « noir » de la version d’origine n’existe pas, Humain.creer échouait).
const C := Color.WHITE
const TENUES := [
	[{"tunique": C, "pantalon": C, "mante": C, "capuche": C, "sacoche": C, "bottes": C, "ceinture": C, "brassards": C, "gants": C},
		{"tunique": "cuir_a", "pantalon": "brun", "mante": "brun", "capuche": "brun", "sacoche": "cuir_b", "bottes": "cuir_b", "ceinture": "cuir_b", "brassards": "cuir_b", "gants": "cuir_b"}, "Hair_Buzzed", Color(0.3, 0.2, 0.12), true],
	[{"tunique": C, "pantalon": C, "mante": C, "epaulieres": C, "pteruges": C, "bottes": C, "ceinture": C, "brassards": C},
		{"tunique": "cuir_b", "pantalon": "gris", "mante": "gris", "epaulieres": "cuir_a", "pteruges": "cuir_a", "bottes": "cuir_b", "ceinture": "cuir_a", "brassards": "cuir_a"}, "Hair_SimpleParted", Color(0.5, 0.35, 0.2), true],
	[{"tunique": C, "pantalon": C, "cape_courte": C, "capuche": C, "sacoche": C, "bottes": C, "ceinture": C, "gants": C},
		{"tunique": "lin", "pantalon": "noir", "cape_courte": "brun", "capuche": "gris", "sacoche": "cuir_a", "bottes": "cuir_a", "ceinture": "cuir_b", "gants": "cuir_b"}, "Hair_Long", Color(0.2, 0.16, 0.12), false],
	[{"tunique": C, "pantalon": C, "mante": C, "carquois": C, "pteruges": C, "bottes": C, "ceinture": C, "brassards": C},
		{"tunique": "cuir_a", "pantalon": "brun", "mante": "blanc", "carquois": "cuir_b", "pteruges": "cuir_b", "bottes": "cuir_b", "ceinture": "cuir_b", "brassards": "cuir_b"}, "Hair_Buzzed", Color(0.55, 0.5, 0.45), true],
	[{"tunique": C, "pantalon": C, "mante": C, "epaulieres": C, "pteruges": C, "bottes": C, "ceinture": C, "brassards": C, "gants": C},
		{"tunique": "cuir_b", "pantalon": "noir", "mante": "brun", "epaulieres": "cuir_a", "pteruges": "cuir_b", "bottes": "cuir_b", "ceinture": "cuir_a", "brassards": "cuir_a", "gants": "cuir_b"}, "Hair_Long", Color(0.12, 0.1, 0.09), true],
]

## --persos-kit : tenue du chef en personnage de base unifié (les bandits ordinaires viennent alors de PersoDefs.bandit(k), k = indice « tenue » 0-3).
const HRAFN := {"corps": "homme", "tete": 2, "cheveux": 2, "barbe": 2, "couleur_cheveux": Color("#1c1612"), "peau": Color("#e6bfa5"), "tunique": "cuir", "sur": "noir",
	"pantalon": "noir", "cuir": "cuir_a", "fourrure": "blanc", "accessoires": ["epaulieres", "pteruges", "cape_courte", "gilet"], "casque": "casque_nasal"}

const RESSOURCES := {
	"minerai_fer": ["Filon de fer", "Extraire du minerai de fer"],
	"minerai_argent": ["Filon d’argent", "Extraire du minerai d’argent"],
	"cristal_givre": ["Cristaux de givre", "Détacher un cristal"],
	"champignon_lumineux": ["Champignons lumineux", "Cueillir des champignons"],
}

var acces: Node3D                       # GrotteAcces (monde, joueur, dialogue, quetes, hud, morts_charges)
var g: Grotte
var prefixe := "grotte"
var interactifs := {}                   # id -> nœud Interactif
var uniques := {}                       # L9 : objet -> ObjetUnique (pris = ButinTables « unique:<objet> »)
var couvercles := {}                    # L1 : id du coffre -> CoffreCouvercle (ouvert = quetes.vus["<pref>:<id>"])
var ennemis := {}                       # id -> CharacterBody3D (apparus)
var _file: Array = []                   # accroches d'ennemis pas encore apparues
var _lieux: Array = []
var _t := 0.0
var _cri_dit := false
var _defaite_dite := false
var _murs := {}
var salles: SalleActive                 # zones de la grotte : ennemis gelés hors de la zone du joueur et de ses voisines
var _tache_en := -1                     # fil de préparation des modèles d'ennemis

func installer(acces_: Node3D, g_: Grotte) -> void:
	acces = acces_
	g = g_
	prefixe = String(g.def.get("id", "grotte"))
	for a: Dictionary in g.accroches:
		match String(a["type"]):
			"coffre":
				_coffre(a)
			"ressource":
				_ressource(a)
			"interaction":
				_interaction(a)
			"meca":
				_meca(a)
			"lieu":
				_lieux.append(a)
			"ennemi":
				_file.append(a)
	_uniques()
	_porte()
	_etat()
	_lancer_prechauffe()
	salles = SalleActive.depuis_grotte(g, g, acces.joueur, acces.get_tree())
	salles.cacher_decor = false          # le décor de la grotte est un kit par cases de 10 m (pas par zone) : il reste géré par la portée de dessin
	ReseauLieux.poser_quetes(acces.quetes, [prefixe + ":"])      # coop : coffres / ressources « premier arrivé », état exporté pour rejoindre en cours
	ReseauLieux.sur_pris(_pris_ailleurs)
	ReseauLieux.sur_etat(_etat)

## Pics d'apparition (2026-10-27) : copies des modèles des prochains ennemis (à moins de DIST_APPARITION + 20 m) faites d'avance, au plus
## `max_n` par appel (une par image), rendues par EnnemisNordiques.creer à leur apparition.
func _preparer_ennemis(max_n: int) -> void:
	if _file.is_empty():
		return
	var pj: Vector3 = acces.joueur.global_position
	var faits := 0
	for a: Dictionary in _file:
		var id := String(a["id"])
		var e: Dictionary = a["d"]
		if e.has("ia") or acces.morts_charges.has(id) or ennemis.has(id) or EnnemisNordiques.est_prepare(id):
			continue
		var p: Vector3 = g.to_global(a["pos"])
		if Vector2(p.x - pj.x, p.z - pj.z).length() > DIST_APPARITION + 20.0 or absf(p.y - pj.y) > 16.0:
			continue
		var boss: String = e.get("boss", "")
		var opts := {"ident": id, "apparence": _apparence(e)}
		if boss != "":
			opts["boss"] = boss
		if e.get("archer", false):
			opts["archer"] = true
		if EnnemisNordiques.preparer(EnnemisNordiques.spec_depuis_options(String(e.get("type", "sbire")) if boss == "" else "sbire", opts)):
			faits += 1
			if faits >= max_n:
				return

## Modèles des ennemis de la grotte préparés dans un fil (une variante = un gabarit dupliqué à l'apparition).
func _lancer_prechauffe() -> void:
	if EnnemisNordiques.anciens():
		return
	_tache_en = EnnemisNordiques.lancer_prechauffe(specs_ennemis())

## Specs des ennemis de la grotte préparés d'avance ; aussi pour les tests (outils/test_gel_cache_persos.gd).
func specs_ennemis() -> Array:
	var specs: Array = []
	for a: Dictionary in _file:
		var e: Dictionary = a["d"]
		if e.has("ia"):
			# ennemi EnnemiBase : son modèle (TrollGivre, MageNordique) n'est pas un gabarit EnnemisNordiques ; préparé d'avance, script compris
			var ia := String(e["ia"])
			specs.append(EnnemisNordiques.spec_ia(ia, String(a["id"]), String(acces.monde.SCRIPTS_IA[ia])))
			continue
		var boss: String = e.get("boss", "")
		var opts := {"ident": a["id"], "apparence": _apparence(e)}
		if boss != "":
			opts["boss"] = boss
		if e.get("archer", false):
			opts["archer"] = true
		var sp := EnnemisNordiques.spec_depuis_options(String(e.get("type", "sbire")) if boss == "" else "sbire", opts)
		if not sp.is_empty():
			specs.append(sp)
	return specs

## Modèles prêts ? (`attendre` : on bloque jusqu'à la fin du fil.)
func _ennemis_prets(attendre := false) -> bool:
	if _tache_en < 0:
		return true
	if attendre or WorkerThreadPool.is_task_completed(_tache_en):
		FilVerrou.attendre(_tache_en)
		_tache_en = -1
		return true
	return false

## Joueur hors de la grotte.
func surface(dt: float) -> void:
	if salles != null:
		salles.pas(dt, false)

func _vus() -> Dictionary:
	return acces.quetes.vus

## État acquis (partie chargée, mort du joueur) : coffres vidés, ressources prises, objets récits pris.
func _etat() -> void:
	var vus := _vus()
	for id: String in interactifs:
		var it: Node3D = interactifs[id]
		var cle: String = it.get_meta("cle_etat", "")
		if cle != "" and vus.has(cle):
			it.actif = it.get_meta("genre", "") == "coffre" and ButinTables.a_reste(cle)      # L3 : coffre ouvert, objets laissés
			if it.actif:
				it.verbe = "Fouiller le coffre"
	_porte_etat(vus.has(CLE_PORTE % prefixe))
	for o: String in uniques:          # L9 : objets uniques déjà pris
		(uniques[o] as ObjetUnique).actualiser()
	for id: String in couvercles:      # L1 : coffre déjà vidé (partie chargée) = ouvert ; refermé sinon (mort avant la bourse)
		var c: CoffreCouvercle = couvercles[id]
		if vus.has("%s:%s" % [prefixe, id]):
			c.ouvrir(true)
		elif c.ouvert:
			c.fermer()

func _interactif(pos: Vector3, nom: String, verbe: String, action: Callable, condition := Callable(), unique := true, rayon := 2.3) -> Node3D:
	var it := Node3D.new()
	it.set_script(preload("res://scripts/interactif.gd"))
	it.joueur = acces.joueur
	it.dialogue = acces.dialogue
	it.nom = nom
	it.verbe = verbe
	it.condition = condition
	it.action = action
	it.unique = unique
	it.rayon = rayon
	it.position = pos
	g.add_child(it)
	return it

func _inconnu(id: String) -> bool:
	return id != "pieces" and not Inventaire.connu(id)

# ------------------------------------------------------------------ coffres
func _coffre(a: Dictionary) -> void:
	var d: Dictionary = a["d"]
	var id: String = a["id"]
	var cle := "%s:%s" % [prefixe, id]
	var butin: Dictionary = {}
	# clé « table » (et « zone ») : tirage à graine fixe ajouté aux objets fixes (ButinTables, docs/BUTIN.md)
	var brut: Dictionary = ButinTables.resoudre(d.get("butin", {}), cle)
	for k: String in brut:
		if not _inconnu(k):
			butin[k] = brut[k]
	var lieu: Vector3 = a["lieu"]
	var it := _interactif(a["pos"], String(d.get("nom", "Coffre")), "Ouvrir le coffre", func() -> Array: return _ouvrir_coffre(id, butin, lieu),
		func() -> bool: return not _vus().has(cle) or ButinTables.a_reste(cle), false)      # L3 : objets laissés = à fouiller encore
	it.set_meta("cle_etat", cle)
	it.set_meta("genre", "coffre")
	interactifs[id] = it
	var c := CoffreCouvercle.creer(g.decor, a.get("couvercle", {}))
	if c != null:
		c.rarete = PixelFxPickups.rarete_max(butin)      # PixelFX pickups : éclat d'ouverture selon le contenu
		g.add_child(c)
		couvercles[id] = c

func _ouvrir_coffre(id: String, contenu: Dictionary, lieu: Vector3) -> Array:
	var cle := "%s:%s" % [prefixe, id]
	if ReseauLieux.reseau().est_en_ligne() and not _vus().has(cle):      # coop : « premier arrivé », l'hôte arbitre (l'invité attend sa réponse)
		ReseauLieux.reclamer(cle, func() -> void: _coffre_ouvert(id, contenu, lieu))
		return []
	return _coffre_ouvert(id, contenu, lieu)

## Un autre joueur a pris `cle` en premier (coffre, ressource) : marqué pris pour nous aussi, couvercle ouvert.
func _pris_ailleurs(cle: String, _type: String, _qui: int) -> void:
	for id: String in interactifs:
		var it: Node3D = interactifs[id]
		if it.get_meta("cle_etat", "") != cle:
			continue
		acces.quetes.signaler(cle)
		if it.get_meta("genre", "") == "coffre":
			it.actif = false
			if couvercles.has(id):
				(couvercles[id] as CoffreCouvercle).ouvrir()
		return

func _coffre_ouvert(id: String, contenu: Dictionary, lieu: Vector3) -> Array:
	var cle := "%s:%s" % [prefixe, id]
	var n_or := 0
	if not _vus().has(cle):
		acces.quetes.signaler(cle)
		# L2 : les pièces vont au sac à l'ouverture, elles jaillissent du coffre et volent vers le joueur (scripts/butin.gd) ;
		# L3 : les objets restent dans le coffre (ButinTables.restes), fenêtre de butin
		n_or = int(contenu.get("pieces", 0))
		if n_or > 0:
			acces.joueur.inventaire.ajouter("pieces", n_or)
		var objets := {}
		for k: String in contenu:
			if k != "pieces" and int(contenu[k]) > 0:
				objets[k] = int(contenu[k])
		if not objets.is_empty():
			ButinTables.restes[cle] = objets
		var b := Node3D.new()
		b.set_script(BUTIN)
		b.joueur = acces.joueur
		b.hud = acces.hud
		b.contenu = {"pieces": n_or}
		b.deja_verse = true
		if couvercles.has(id):          # L1 : le couvercle bascule, une lueur chaude s'échappe
			var cv: CoffreCouvercle = couvercles[id]
			cv.rarete = PixelFxPickups.rarete_max(objets)      # PixelFX pickups : rareté du contenu RÉEL (tiré), calculée à l'ouverture
			cv.ouvrir()
			b.depart_global = (cv.get_parent() as Node3D).to_global(cv.lueur_pos)
		else:
			b.depart_global = g.to_global(lieu + Vector3(0, 0.45, 0))
		b.rarete_coffre = PixelFxPickups.rarete_max(objets)
		g.add_child(b)
		b.position = lieu
		Sons.jouer_a(g, ["doorOpen_1", "handleCoins"], g.to_global(lieu), -2.0)
	var it: Node3D = interactifs.get(id)
	FenetreButin.fouiller(g, cle, String(it.nom) if it != null else "Coffre", n_or, it, acces.joueur, acces.hud)
	return []

# ------------------------------------------------------------------ L9 : objets uniques exposés
## Clé « uniques » des zones (grotte_donnees.gd) : présentoir (module objets_donjon.dat, maillage à part : le décor de la grotte et ses
## tirages ne changent pas) + ObjetUnique posé dessus + interaction « Prendre » (prise sauvegardée dans ButinTables).
const EPEE_A_PLAT := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))      # glb : lame le long de +x du chevalet, sur la tranche (plat face au joueur)
const EPEE_ECHELLE := 1.45
## Chevalet plus clair (+1 ton de bois, fer moins noir) : il se confondait avec la roche sombre (copie des matières, le décor n'est pas touché).
func _eclaircir_presentoir(mp: MeshInstance3D) -> void:
	var am := mp.mesh as ArrayMesh
	for i in am.get_surface_count():
		var m := am.surface_get_material(i)
		if m is ShaderMaterial:
			var c := (m as ShaderMaterial).duplicate() as ShaderMaterial
			var t = c.get_shader_parameter("teinte")
			if t is Color:
				c.set_shader_parameter("teinte", Color(minf(t.r * 1.7, 2.0), minf(t.g * 1.65, 2.0), minf(t.b * 1.6, 2.0), t.a))
			am.surface_set_material(i, c)

## Petite lueur rouge ponctuelle sur le cristal de Croc-Rouge (courte portée, sans ombre ; comptée dans le budget de lumières de la grotte).
func _lueur_epee(pos_locale: Vector3, obj: String) -> void:
	var l := OmniLight3D.new()
	l.name = "Lueur_" + obj
	l.light_color = Color(1.0, 0.22, 0.16)
	l.light_energy = 0.7
	l.omni_range = 2.4
	l.shadow_enabled = false
	l.position = pos_locale
	g.add_child(l)
	g.decor.toutes.append(l)

func _uniques() -> void:
	for z: Dictionary in g.def.get("zones", []):
		for u: Dictionary in z.get("uniques", []):
			var br := String(z.get("branche", ""))
			var s := float(u["s"])
			var p: Vector3 = g.sol_en(br, s, float(u.get("lat", 0.0)))
			var xf := Transform3D(Basis(Vector3.UP, g.lacet_en(br, s) + float(u.get("lacet", 0.0))), p)
			var pres := String(u.get("presentoir", ""))
			if pres != "":
				var mp := g.decor.maillage_modele(pres)
				if mp != null:
					mp.transform = xf
					mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mp.visibility_range_end = ObjetUnique.PORTEE
					_eclaircir_presentoir(mp)
					g.add_child(mp)
					var sb := StaticBody3D.new()       # on ne traverse pas le chevalet
					var cs := CollisionShape3D.new()
					var bs := BoxShape3D.new()
					bs.size = Vector3(0.66, 0.92, 0.5)
					cs.shape = bs
					cs.position = Vector3(0, 0.46, 0)
					sb.add_child(cs)
					sb.transform = xf
					g.add_child(sb)
			var obj := String(u["objet"])
			# finition 2026-10-29 : à 2 m la lame n'était qu'un trait de 3-4 px -> épée agrandie x1,45 (règle « lisibilité » : petits objets x1,5)
			# et inclinée de 12° (pointe relevée, plat tourné vers un regard à hauteur d'yeux) ; la garde reste sur la fourche gauche.
			var base_epee := Basis(Vector3(0, 0, 1), deg_to_rad(12.0)) * EPEE_A_PLAT.scaled(Vector3.ONE * EPEE_ECHELLE)
			var n := ObjetUnique.creer(obj, xf * Transform3D(base_epee, Vector3(-0.52, 0.88, 0.0)), g.decor)
			if n == null:
				continue
			g.add_child(n)
			uniques[obj] = n
			if pres != "":
				_lueur_epee(xf * Vector3(0.1, 1.0, 0.18), obj)
			var it := _interactif(p + Vector3(0, 0.95, 0), ObjetUnique.nom_de(obj), ObjetUnique.verbe_de(obj),
				func() -> Array: return ObjetUnique.prendre(obj, acces.joueur.inventaire, acces.hud, n),
				func() -> bool: return not ObjetUnique.pris(obj), false, 1.9)
			interactifs["unique_" + obj] = it

# ------------------------------------------------------------------ ressources
func _ressource(a: Dictionary) -> void:
	var d: Dictionary = a["d"]
	var id: String = a["id"]
	var genre: String = d["genre"]
	if _inconnu(genre):
		push_warning("grotte : objet inconnu %s" % genre)
		return
	var n: int = int(d.get("n", 1))
	var cle := "%s:res_%s" % [prefixe, id]
	var txt: Array = RESSOURCES.get(genre, [genre, "Prendre"])
	var it := _interactif(a["pos"], txt[0], txt[1], func() -> Array: return _prendre_ressource(id, genre, n, cle),
		func() -> bool: return not _vus().has(cle), true, 2.0)
	it.set_meta("cle_etat", cle)
	interactifs["res_" + id] = it

func _prendre_ressource(_id: String, genre: String, n: int, cle: String) -> Array:
	if ReseauLieux.reseau().est_en_ligne() and not _vus().has(cle):      # coop : premier arrivé
		ReseauLieux.reclamer(cle, func() -> void: _ressource_prise(genre, n, cle), Callable(), "ressource")
		return []
	return _ressource_prise(genre, n, cle)

func _ressource_prise(genre: String, n: int, cle: String) -> Array:
	acces.quetes.signaler(cle)
	acces.joueur.inventaire.ajouter(genre, n)
	acces.hud.avis("+ %d %s" % [n, acces.joueur.inventaire.nom(genre)])
	Sons.jouer(g, ["handleCoins", "handleCoins2"], -8.0)
	return []

# ------------------------------------------------------------------ interactions de récit
func _interaction(a: Dictionary) -> void:
	var d: Dictionary = a["d"]
	var id: String = a["id"]
	var cle := "%s:%s" % [prefixe, id]
	var it := _interactif(a["pos"], String(d["nom"]), String(d["verbe"]), func() -> Array: return _lire(d, cle),
		func() -> bool: return not _vus().has(cle), true)
	it.set_meta("cle_etat", cle)
	interactifs[id] = it

func _lire(d: Dictionary, cle: String) -> Array:
	acces.quetes.signaler(cle)
	var obj: String = d.get("objet", "")
	if obj != "" and not _inconnu(obj):
		acces.joueur.inventaire.ajouter(obj, 1)
		acces.hud.avis("+ 1 %s" % acces.joueur.inventaire.nom(obj))
	var evt: String = d.get("evt", "")
	if evt != "":
		acces.quetes.signaler(evt)
	var lignes: Array = []
	if d.has("texte_cle"):
		lignes = acces.quetes.texte(String(d["texte_cle"]))
	if lignes.is_empty():
		lignes = d.get("texte", [])
	return lignes

# ------------------------------------------------------------------ porte du goulet (levier)
const CLE_PORTE := "%s:levier_goulot"
const OUVERTURE := deg_to_rad(86.0)
var _battants: Array = []               # [{pivot, signe}] ; signe = sens de pivotement (vers l'intérieur du goulet)
var _corps_porte: StaticBody3D
var _manche: Node3D
var _porte_ouverte := false

## Porte à deux battants du goulet du camp (méta `porte_goulot` posée par GrotteModules.rideau) : planches jointives, traverses de fer,
## collision tant qu'elle est fermée ; un levier cloué sur le poteau côté camp l'ouvre (état = quetes.vus, donc sauvegardé et partagé en coop).
func _porte() -> void:
	if not g.has_meta("porte_goulot"):
		return
	var m: Dictionary = g.get_meta("porte_goulot")
	var T: Vector3 = m["tang"]
	var dd: Vector3 = m["droite"]
	var bas: Vector3 = m["bas"]
	var lacet: float = m["lacet"]
	var haut: float = m["haut"]
	var base := Basis(Vector3.UP, lacet)
	var sx := signf(dd.dot(base.x))
	_corps_porte = StaticBody3D.new()
	_corps_porte.name = "PorteGoulot"
	g.add_child(_corps_porte)
	for pn: Array in m["mur"]:         # flancs et dessus de la cloison : pleins (jamais de passage à côté de la porte)
		var cm_ := CollisionShape3D.new()
		var bm := BoxShape3D.new()
		bm.size = Vector3(float(pn[2]), float(pn[3]), float(m["epaisseur"]))
		cm_.shape = bm
		cm_.position = bas + dd * float(pn[0]) + Vector3(0, float(pn[1]), 0)
		cm_.rotation.y = lacet
		_corps_porte.add_child(cm_)
	for sg: float in [-1.0, 1.0]:
		var lat_h: float = float(m["lat_d"] if sg > 0.0 else m["lat_g"])       # charnière sur le poteau ; le goulet est décentré (jonction)
		var lat_m := (float(m["lat_d"]) + float(m["lat_g"])) * 0.5
		var w := absf(lat_m - lat_h)
		var pivot := Node3D.new()
		pivot.position = bas + dd * lat_h
		pivot.rotation.y = lacet
		g.add_child(pivot)
		var long_ := w + 0.03                                  # léger recouvrement au milieu
		var n := 4
		var lp := long_ / float(n)
		for k in n:                                              # planches verticales jointives, hauteurs et épaisseurs un peu inégales
			var hh := haut - 0.03 * float((k * 7) % 3)
			var ep := 0.09 + 0.012 * float((k * 5) % 3)
			var x := -sg * sx * (lp * (float(k) + 0.5))
			g.decor.instance_boite(pivot, "bois", Vector3(lp - 0.012, hh, ep), Vector3(x, hh * 0.5 + 0.04, 0.0))
		for y: float in [0.42, haut - 0.42]:                     # traverses de fer rivetées, côté camp
			g.decor.instance_boite(pivot, "fer", Vector3(long_ - 0.1, 0.13, 0.03), Vector3(-sg * sx * long_ * 0.5, y, -0.065))
			for k in 4:
				g.decor.instance_boite(pivot, "fer", Vector3(0.05, 0.05, 0.03), Vector3(-sg * sx * (0.25 + long_ * 0.22 * float(k)), y, -0.085))
		g.decor.instance_boite(pivot, "fer", Vector3(0.14, 0.14, 0.04), Vector3(-sg * sx * (long_ - 0.22), haut * 0.5, -0.07))   # anneau de tirage (plaque)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(long_, haut + 0.1, 0.18)
		cs.shape = bs
		cs.position = bas + dd * lat_h + dd * (-sg) * long_ * 0.5 + Vector3(0, haut * 0.5, 0)
		cs.rotation.y = lacet
		_corps_porte.add_child(cs)
		_battants.append({"pivot": pivot, "signe": sg * sx, "cs": cs})
	# levier : plaque de fer clouée sur le poteau gauche, côté camp ; manche de bois dont la boule de fer fait le geste
	var lp_pos: Vector3 = m["levier"]
	var socle := Node3D.new()
	socle.position = lp_pos
	socle.rotation.y = lacet
	g.add_child(socle)
	g.decor.instance_boite(socle, "bois", Vector3(0.36, 0.66, 0.07), Vector3(0, 0, 0.0))      # support mural : planche clouée sur la cloison
	g.decor.instance_boite(socle, "fer", Vector3(0.22, 0.4, 0.05), Vector3(0, 0, -0.05))
	g.decor.instance_boite(socle, "fer", Vector3(0.3, 0.05, 0.03), Vector3(0, 0.27, -0.05))
	g.decor.instance_boite(socle, "fer", Vector3(0.3, 0.05, 0.03), Vector3(0, -0.27, -0.05))
	_manche = Node3D.new()
	_manche.position = Vector3(0, 0, -0.09)
	_manche.rotation.x = deg_to_rad(-35.0)
	socle.add_child(_manche)
	g.decor.instance_boite(_manche, "bois", Vector3(0.06, 0.5, 0.06), Vector3(0, 0.22, 0))
	g.decor.instance_boite(_manche, "fer", Vector3(0.12, 0.12, 0.12), Vector3(0, 0.5, 0))
	var lum := OmniLight3D.new()                              # lueur chaude : le levier et la porte se lisent depuis le camp
	lum.position = lp_pos - T * 0.9 + Vector3(0, 0.5, 0)
	lum.light_color = Color(1.0, 0.62, 0.3)
	lum.light_energy = 1.3
	lum.omni_range = 6.5
	lum.omni_attenuation = 1.6
	lum.shadow_enabled = false
	g.add_child(lum)
	var it := _interactif(lp_pos - T * 0.2, "Levier de la porte", "Tirer le levier",
		func() -> Array: return _tirer_levier(), func() -> bool: return not _porte_ouverte, false, 2.6)
	it.set_meta("cle_etat", CLE_PORTE % prefixe)
	interactifs["levier_goulot"] = it

func _tirer_levier() -> Array:
	acces.quetes.signaler(CLE_PORTE % prefixe)
	_porte_etat(true, true)
	return []

## Ouvre / ferme la porte (instantané sauf `anime`) ; n'agit que si l'état change.
func _porte_etat(ouverte: bool, anime := false) -> void:
	if _battants.is_empty() or ouverte == _porte_ouverte:
		return
	_porte_ouverte = ouverte
	if interactifs.has("levier_goulot"):
		(interactifs["levier_goulot"] as Node3D).actif = not ouverte
	var a := OUVERTURE if ouverte else 0.0
	var lacet: float = (g.get_meta("porte_goulot") as Dictionary)["lacet"]
	var t := acces.create_tween().set_parallel(true) if anime else null
	for b: Dictionary in _battants:
		var cible := lacet + float(b["signe"]) * a
		if anime:
			t.tween_property(b["pivot"], "rotation:y", cible, 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_delay(0.45)
		else:
			(b["pivot"] as Node3D).rotation.y = cible
		(b["cs"] as CollisionShape3D).set_deferred("disabled", ouverte)
	var mt := -35.0 if not ouverte else 35.0
	if anime:
		t.tween_property(_manche, "rotation:x", deg_to_rad(mt), 0.35)
		Sons.jouer_a(acces, ["impactMetal_heavy_000", "doorOpen_1"], g.to_global(g.get_meta("porte_goulot")["levier"]), 2.0)
		Sons.jouer_a(acces, ["doorOpen_1", "impactPlate_medium_000"], g.to_global((g.get_meta("porte_goulot") as Dictionary)["bas"]), 1.0)
		acces.joueur.secousse = 0.2
	else:
		_manche.rotation.x = deg_to_rad(mt)

# ------------------------------------------------------------------ mécanismes
func _meca(a: Dictionary) -> void:
	var d: Dictionary = a["d"]
	match String(d["genre"]):
		"mur_fragile":
			var taille: Vector3 = d["taille"]
			var centre: Vector3 = (a["pos"] as Vector3) + Vector3(0, taille.y * 0.5, 0)
			if a.has("branche"):
				# v3 : le mur est recalé sur la galerie RÉELLE (rayons à 3 hauteurs) et ne s'enfonce que de 25 cm dans la roche, jamais plus
				# que la moitié de son épaisseur : posé à lat 0 et 4,6 m de large, il traversait le pilier et barrait la paroi du goulet voisin
				# (grand pan de glace et fissures noires dans la salle aux cristaux).
				var id_b: String = a["branche"]
				var sb: float = a["s"]
				var R := g.droite(id_b, sb)
				var c0 := g.sol_en(id_b, sb, 0.0)
				var bords := [0.0, 0.0]
				for k in 2:
					var sg := -1.0 if k == 0 else 1.0
					var loin := 0.0
					var marge := 0.25
					for y: float in [0.4, 1.5, minf(2.8, taille.y - 0.3)]:
						var h1 := g.rayon(c0 + Vector3(0, y, 0), R * sg, 12.0)
						if h1.is_empty():
							continue
						var p1: Vector3 = h1["p"]
						loin = maxf(loin, p1.distance_to(c0 + Vector3(0, y, 0)))
						var h2 := g.rayon(p1 + R * sg * 0.02, R * sg, 4.0)
						if not h2.is_empty():
							marge = minf(marge, 0.5 * (h2["p"] as Vector3).distance_to(p1))
					bords[k] = sg * (loin + marge)
				var lat_c: float = (float(bords[0]) + float(bords[1])) * 0.5
				taille = Vector3(minf(taille.x, float(bords[1]) - float(bords[0])), taille.y, taille.z)
				var p0 := g.sol_en(id_b, sb, lat_c)
				centre = p0 + Vector3(0, taille.y * 0.5, 0)
			var ident := "%s_%s" % [prefixe, a["id"]]
			var evt: String = d.get("evt", "")
			var ctx := {"materiau": g.decor.mat("c_roche_mur"), "fissures": true}      # le mur se fond dans la roche voisine (assombri : pas d'occlusion peinte)
			var m: Node3D = Mecanisme.mur_fragile(g, centre, taille, float(a["lacet"]), ident, func() -> void:
				if evt != "":
					acces.quetes.signaler(evt), ctx)
			_murs[a["id"]] = m

# ------------------------------------------------------------------ ennemis
func _apparence(e: Dictionary) -> Dictionary:
	if Personnage.kit_actif():
		var kk: int = maxi(int(e.get("tenue", 0)), 0)
		if kk >= 4:
			return {"perso": PersoDef.depuis(HRAFN)}
		return {"perso": PersoDefs.bandit(kk)}
	return apparence_humain(int(e.get("tenue", 0)), String(e.get("casque", "")))

## Apparence Humain d'un bandit (tenue 0-4) ; `casque` imposé par les données, sinon casque nasal pour Hrafn (4).
static func apparence_humain(tenue: int, casque := "") -> Dictionary:
	var k: int = clampi(tenue, 0, TENUES.size() - 1)
	var t: Array = TENUES[k]
	var app := {"corps": "homme", "draugr": false, "tenue": (t[0] as Dictionary).duplicate(), "etoffes": (t[1] as Dictionary).duplicate(), "cheveux": t[2],
		"teinte_cheveux": t[3], "barbe": t[4], "peau": Color(0.93, 0.78, 0.7)}
	if casque != "":
		app["casque"] = casque
	elif k == 4:
		app["casque"] = "casque_nasal"
	return app

func _creer_ennemi(a: Dictionary) -> void:
	var id: String = a["id"]
	var e: Dictionary = a["d"]
	var monde: Node3D = acces.monde
	var pos: Vector3 = g.to_global(a["pos"])
	var lacet: float = float(a["lacet"]) + g.global_rotation.y
	var ia: String = e.get("ia", "")
	if ia != "":            # ennemi à IA propre (EnnemiBase : troll de givre, mage nordique…) : monde.creer_ennemi, mêmes file, gel et sauvegarde
		var opts_ia := {"ident": id, "faction": Factions.de_donnees(e, "grotte")}
		opts_ia.merge(e.get("options", {}))
		var en: CharacterBody3D = monde.creer_ennemi(monde.script_ia(ia), pos, lacet, opts_ia)
		if monde._paisible():
			en.process_mode = Node.PROCESS_MODE_DISABLED
		ennemis[id] = en
		return
	var boss: String = e.get("boss", "")
	var opts := {"ident": id, "nom_affiche": e.get("nom", "Bandit"), "contourne": true, "apparence": _apparence(e),
		"faction": Factions.de_donnees(e, "grotte")}      # pillards de Hrafn (data/factions.json)
	if boss == "":
		opts["vie_imposee"] = ReglagesCombat.vie("bandit")
	else:
		opts["boss"] = boss
	if e.get("archer", false):
		opts["archer"] = true
		if e.has("sur"):
			opts["poste"] = true
	var pat: Array = a["patrouille"]
	if not pat.is_empty():
		var pts: Array = []
		for p: Vector3 in pat:
			pts.append(g.to_global(p) + Vector3(0, 0.05, 0))
		opts["patrouille"] = pts
	var type_e: String = String(e.get("type", "sbire")) if boss == "" else "sbire"
	if id == "bandit_4" and EnnemiTripo.gobelin_actif() and not ModelesTripo.ancien_impose(e):   # gobelin Tripo par défaut au guetteur de l'entrée ; bandit : --modeles-anciens=gobelin
		type_e = "gobelin"
		opts["nom_affiche"] = "Gobelin"
		opts.erase("vie_imposee")
	var dr: CharacterBody3D = monde.creer_draugr(type_e, pos, lacet, false, opts)
	if monde._paisible():
		dr.process_mode = Node.PROCESS_MODE_DISABLED
	ennemis[id] = dr
	if boss == "hrafn":
		dr.mort.connect(func(_i: String) -> void: _dire_defaite())

func _dire_defaite() -> void:
	if _defaite_dite:
		return
	_defaite_dite = true
	var l: Array = acces.quetes.texte("hrafn_defaite")
	if not l.is_empty():
		acces.dialogue.dire_au_passage("Hrafn", String(l[0]))

## Appelé toutes les 0,25 s quand le joueur est dans la grotte.
func tick(dt: float) -> void:
	_ambiance()
	if salles != null:
		salles.pas(dt, true)
	_t += dt
	if _t < 0.25:
		if _tache_en < 0:
			_preparer_ennemis(1)
		return
	_t = 0.0
	var pj: Vector3 = acces.joueur.global_position
	# lumières : les plus proches seulement
	var proches: Array = []
	for l: OmniLight3D in g.decor.toutes:
		var d := l.global_position.distance_to(pj)
		l.visible = false
		if d < 26.0:
			proches.append([d - float(l.get_meta("bonus", 0.0)), l])     # bonus : puits de jour, gardés dans le budget malgré la hauteur
	proches.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for i in mini(MAX_LUM, proches.size()):
		(proches[i][1] as OmniLight3D).visible = true
	# lieux
	for a: Dictionary in _lieux:
		var d: Dictionary = a["d"]
		var evt: String = d["evt"]
		if _vus().has(evt):
			continue
		var p: Vector3 = g.to_global(a["pos"])
		if Vector2(p.x - pj.x, p.z - pj.z).length() < float(d.get("rayon", 5.0)) and absf(p.y - pj.y) < 4.0:
			acces.quetes.signaler(evt)
	# apparition des ennemis proches (2 au plus par passage)
	var n := 0
	var i := 0
	while i < _file.size() and n < 2:
		var a: Dictionary = _file[i]
		var p: Vector3 = g.to_global(a["pos"])
		if Vector2(p.x - pj.x, p.z - pj.z).length() < DIST_APPARITION and absf(p.y - pj.y) < 12.0:
			if not _ennemis_prets():
				break              # modèles en préparation (fil) : jamais de construction d'ennemi pendant le jeu, on réessaie dans 0,25 s
			# pics d'apparition : un ennemi dont la copie n'est pas prête (ou à IA propre) coûte 6-15 ms : seul dans son passage
			var leger: bool = EnnemisNordiques.est_prepare(String(a["id"])) or acces.morts_charges.has(a["id"]) or ennemis.has(a["id"])
			if not leger:
				if n > 0:
					break
				n = 1
			_file.remove_at(i)
			if not acces.morts_charges.has(a["id"]) and not ennemis.has(a["id"]):
				_creer_ennemi(a)
				if salles != null:
					salles.rafraichir(true)
			n += 1
		else:
			i += 1
	# cri de Hrafn
	if not _cri_dit and ennemis.has("hrafn") and is_instance_valid(ennemis["hrafn"]):
		if ennemis["hrafn"].get("_cri_fait") == true:
			_cri_dit = true
			var l: Array = acces.quetes.texte("hrafn_cri")
			if not l.is_empty():
				acces.dialogue.dire_au_passage("Hrafn", String(l[0]))

## Réglages d'environnement de la refonte : réappliqués dès que l'entrée dans la grotte (monde._sous_terre puis Grotte.ambiance)
## les a remis aux valeurs d'origine.
func _ambiance() -> void:
	var monde: Node = acces.monde
	if monde == null or not ("_env" in monde):
		return
	var env: Environment = monde.get("_env")
	if env == null or env.ambient_light_color == AMBIANTE:
		return
	env.ambient_light_color = AMBIANTE
	env.ambient_light_energy = AMBIANTE_E
	env.fog_light_color = BRUME_C
	env.fog_density = BRUME_D
	BrumePortee.appliquer(env, 8.0, 1.6)   # brume pleine à la portée de dessin (30 m) : la coupure ne se voit plus

## Mort du joueur sous terre : ennemis retirés (ceux tués dans le fichier le restent) ; coffres ouverts : restent ouverts (lots L2-L3).
func reinitialiser(sauves: Array) -> void:
	acces.morts_charges = sauves.duplicate()
	var monde: Node3D = acces.monde
	for id: String in ennemis:
		if is_instance_valid(ennemis[id]):
			ennemis[id].queue_free()
		monde.draugrs.erase(id)
		monde.morts_purges.erase(id)      # audit lot D : tué depuis la sauvegarde et déjà libéré : revient quand même
	ennemis.clear()
	_file.clear()
	for a: Dictionary in g.accroches:
		if String(a["type"]) == "ennemi":
			_file.append(a)
	_cri_dit = false
	_defaite_dite = false
	for b in g.get_children():
		if b.has_meta("coffre"):
			var id: String = b.get_meta("coffre")
			b.queue_free()
			acces.quetes.vus.erase("%s:%s" % [prefixe, id])
			if interactifs.has(id):
				(interactifs[id] as Node3D).actif = true
	_etat()
	Mecanisme.restaurer_tout(g)
