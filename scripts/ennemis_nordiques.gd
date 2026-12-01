class_name EnnemisNordiques
## Ennemis humanoïdes = archétypes nordiques + VARIANTE légère (brief_pnj_nordiques.md). Aucun nouveau corps :
##   draugrs (épée / archer / patrouille)  -> DraugrNordique  (bouclier ou non, arme, état de décomposition, archer = arc en main)
##   boss Svanhild / jarl gelé             -> DraugrNordique  « boss » (couronne, givre, plus imposant ; l'échelle vient de draugr.gd)
##   bandits vivants                       -> GuerrierNordique (cuirs sombres dépareillés, cape brune, casque cabossé ou tête nue, hache / épée)
##   archers bandits                       -> ChasseresseNordique (variante sombre ; PoseArcher de l'archétype joue la visée / le tir)
##   Hrafn                                 -> GuerrierNordique chef bandit (casque nasal, mante de fourrure brune)
## Les archétypes ne sont pas modifiés : les variantes sont des retouches APRÈS création (matériaux clonés avec une teinte, arme
## remplacée par un BoneAttachment3D sur hand_r, couronne sur Head). `--pnj-anciens` (argument utilisateur) remet Humain.creer.
##
##   EnnemisNordiques.creer({"type", "archer", "boss", "ident", "apparence", "zombie"}) -> Node3D (null si --pnj-anciens)
## Contrat de Humain.creer conservé (Skeleton3D 65 os + AnimationPlayer « Animations »). Méta « armes_nordiques » : l'arme est déjà posée.

const PRISE := Transform3D(Basis(Vector3(-0.999251, -0.038334, -0.005288), Vector3(-0.014458, 0.24307, 0.969901), Vector3(-0.035895, 0.969252, -0.243442)), Vector3(-0.007936, 0.142938, 0.002241))
const FER := ["#1b1a1a", "#34302d", "#4f4741", "#6d6459"]
const ROUILLE := ["#2a1c14", "#3b2a1e", "#4f3a2a", "#5e5048"]
const BOIS := ["#2a1c10", "#3b2a18", "#4f3a22", "#5e4a30"]
const GIVRE := ["#5d7f98", "#8fb4cc", "#c4e0f0", "#eaf6ff"]
const OR_TERNE := ["#3a2c10", "#66501c", "#8e7330", "#b8993e"]

static var _clones := {}
static var _mat := {}
static var _anciens := -1
## Gabarits = CORPS des archétypes (DraugrNordique / GuerrierNordique / ChasseresseNordique avec leurs options de pièces : bouclier, casque, épée…),
## bâtis une fois hors de l'arbre. creer() en duplique un (≈ 4 ms) au lieu de refaire la chirurgie de maillage (300-450 ms), puis applique les
## retouches de la variante (teinte, arme, couronne…) sur la copie. Remplis par prechauffer() au chargement (fil d'exécution) ou à la demande.
static var _modeles := {}
static var _mx := Mutex.new()              # protège le dictionnaire
static var _bm := Mutex.new()              # un seul constructeur de corps à la fois (les archétypes ont des états statiques) ; pris par FilVerrou.verrouiller
## Pics d'apparition (2026-10-27) : la copie d'une variante coûtait encore 6-14 ms PAR ennemi au moment où il apparaît (2 par passage
## des zones : images de 35-85 ms en entrant dans la crypte). Les copies des prochains ennemis sont donc faites D'AVANCE, une par image
## (preparer, fil principal : les teintes clonées touchent Palette), puis rendues par creer() : ident -> [choix, Node3D hors arbre].
static var _prets := {}
## Ennemis à IA propre (mage nordique, troll de givre) : leur modèle est bâti par code à chaque fois (180-500 ms sur le fil principal à
## l'apparition) ; le fil de préchauffage le bâtit d'avance, par ident, et modele_ia() le rend tel quel (pas de copie) au 1er qui le demande.
static var _prets_ia := {}

static func anciens() -> bool:
	if _anciens < 0:
		_anciens = 1 if OS.get_cmdline_user_args().has("--pnj-anciens") else 0
	return _anciens == 1

static func vider() -> void:
	_clones.clear()
	_mat.clear()
	_mx.lock()
	for dico: Dictionary in [_prets, _prets_ia]:
		for k: String in dico:
			var n: Node = dico[k][1] if dico[k] is Array else dico[k]
			if is_instance_valid(n) and not n.is_inside_tree():
				n.free()
		dico.clear()
	for k: String in _modeles:
		if is_instance_valid(_modeles[k]):
			(_modeles[k] as Node).free()
	_modeles.clear()
	_mx.unlock()
	SqueletteGuerrier.vider()

## Apparence par défaut d'un draugr de type `type` (celle que draugr.gd passe à creer), surchargée par `apparence`.
static func apparence_defaut(type: String, apparence := {}) -> Dictionary:
	var app := {"corps": "homme", "draugr": true, "tenue": {"tunique": Color(0.42, 0.38, 0.34), "ceinture": Color(0.6, 0.6, 0.6), "brassards": Color(0.65, 0.62, 0.6), "haillons": Color.WHITE}}
	if type == "guerrier":
		# lot 4 : cotte de mailles rouillée, épaulières, jupe de lanières, cape en lambeaux
		app["tenue"]["mante"] = Color(0.5, 0.48, 0.45)
		app["tenue"]["bottes"] = Color(0.6, 0.6, 0.6)
		app["tenue"]["epaulieres"] = Color.WHITE
		app["tenue"]["pteruges"] = Color.WHITE
		app["tenue"]["cape_courte"] = Color.WHITE
		app["etoffes"] = {"tunique": "mailles_rouille", "brassards": "draugr"}
		app["casque"] = "casque_draugr"
	app.merge(apparence, true)
	return app

## Spec de creer() d'un ennemi créé par monde.creer_draugr(type, …, options) ; {} s'il ne passe pas par ce système (personnages kit).
## Squelettes : spec { "type", "archer", "ident", "variante" } (gabarits SqueletteGuerrier préconstruits par prechauffer).
static func spec_depuis_options(type: String, opts := {}) -> Dictionary:
	var apparence: Dictionary = opts.get("apparence", {})
	if type.begins_with("squelette"):
		return {"type": type, "archer": bool(opts.get("archer", false)), "ident": String(opts.get("ident", "")), "variante": String(opts.get("variante", "")), "teinte": String(opts.get("teinte_os", "")), "modele_ancien": bool(opts.get("modele_ancien", false))}
	if apparence.has("perso"):
		return {}
	var boss: String = opts.get("boss", "")
	var ident: String = opts.get("ident", boss)
	var sp := {"type": type, "archer": bool(opts.get("archer", false)), "boss": boss, "ident": ident, "apparence": apparence_defaut(type, apparence)}
	if bool(opts.get("modele_ancien", false)):
		sp["modele_ancien"] = true   # ancien corps malgré les modèles Tripo (ModelesTripo)
	if bool(opts.get("zombie", false)):
		sp["zombie"] = true   # draugr « zombie » (mains nues, clips Zombie_*) : même clé que draugr.gd._ready, la copie préparée sert
	return sp

# ======================================================================================================== aiguillage
static func creer(spec := {}) -> Node3D:
	if anciens():
		return null
	var ch := _choix(spec)
	var id := String(spec.get("ident", ""))
	if id != "" and _prets.has(id):
		var pr: Array = _prets[id]
		_prets.erase(id)
		if pr[0] == ch and is_instance_valid(pr[1]):
			return pr[1]
		if is_instance_valid(pr[1]):
			(pr[1] as Node).free()
	return _fabriquer(ch)

## Copie de la variante de `spec` faite d'avance (fil principal, hors arbre), rendue par creer() à l'apparition de cet ident.
## Renvoie vrai si une copie a été faite (faux : déjà prête, pas d'ident, ou --pnj-anciens).
static func preparer(spec: Dictionary) -> bool:
	var id := String(spec.get("ident", ""))
	if id == "" or anciens() or _prets.has(id) or String(spec.get("type", "")).begins_with("squelette"):
		return false
	var ch := _choix(spec)
	_prets[id] = [ch, _fabriquer(ch)]
	return true

static func est_prepare(ident: String) -> bool:
	return _prets.has(ident)

static func _fabriquer(ch: Dictionary) -> Node3D:
	var n: Node3D
	match String(ch["t"]):
		"hrafn":
			n = _hrafn(ch)
		"boss":
			n = _boss_draugr(ch)
		"barcher":
			n = _bandit_archer(ch)
		"bandit":
			n = _bandit(ch)
		_:
			n = _draugr(ch)
	n.set_meta("armes_nordiques", true)
	n.set_meta("variante", String(n.get_meta("variante", "")))
	return n

## Nombre de gabarits prêts (tests, mesures).
static func nb_gabarits() -> int:
	_mx.lock()
	var r := _modeles.size()
	_mx.unlock()
	return r

## Précalcul : bâtit (sans les ajouter à l'arbre) les corps de toutes les specs données. À lancer dans un fil d'exécution, au chargement.
## Les corps déjà prêts ne sont pas refaits.
static func prechauffer(specs: Array) -> void:
	for spec: Dictionary in specs:
		if spec.has("ia"):
			_preparer_ia(String(spec["ia"]), String(spec.get("ident", "")))
	if anciens():
		return
	for spec: Dictionary in specs:
		if spec.has("ia"):
			continue
		if String(spec.get("type", "")).begins_with("squelette"):
			SqueletteGuerrier.prechauffer()     # les 3 variantes (épée, arc, hache) : les squelettes appelés en combat aussi
			continue
		var d := _def_corps(_choix(spec))
		_gabarit(String(d[0]), d[1])

## Version pour WorkerThreadPool.add_task (fil d'exécution de chargement) : sérialisée par FilVerrou comme les autres fils qui bâtissent des maillages.
static func prechauffer_fil(specs: Array) -> void:
	DiagCharge.etape("Ennemis : préparation de %d modèles (fil d'exécution) commence" % specs.size())
	FilVerrou.prendre()
	var t0 := Time.get_ticks_msec()
	prechauffer(specs)
	FilVerrou.rendre()
	print("Ennemis : %d modèles préparés en %d ms (fil d'exécution)" % [nb_gabarits(), Time.get_ticks_msec() - t0])
	DiagCharge.etape("Ennemis : %d modèles préparés" % nb_gabarits())

## Lance la préparation dans un fil d'exécution ; renvoie l'identifiant de la tâche, ou -1 s'il n'y a rien à lancer. Sans fenêtre (--headless : tests),
## le serveur de rendu factice ne supporte pas deux fils qui créent des maillages en même temps (le monde se bâtit sur le fil principal pendant ce
## temps) : pas de précalcul, les gabarits se bâtissent à la demande (et restent en cache).
static func lancer_prechauffe(specs: Array) -> int:
	# scripts des ennemis à IA (compilation GDScript : ~240 ms au 1er load sur le fil principal) chargés en tâche de fond par le ResourceLoader
	for spec: Dictionary in specs:
		var chemin := String(spec.get("script", ""))
		if chemin != "" and not ResourceLoader.has_cached(chemin):
			ResourceLoader.load_threaded_request(chemin)
	if specs.is_empty() or DisplayServer.get_name() == "headless":
		return -1
	if PiloteGraphique.repli_enregistre() >= 1:
		return -1   # mode sûr après un plantage (docs/COMPAT_GPU.md § 3) : aucun fil de travail ne bâtit les ennemis, gabarits faits à la demande sur le fil principal
	if anciens() and specs.all(func(sp: Dictionary) -> bool: return not sp.has("ia")):
		return -1
	return WorkerThreadPool.add_task(prechauffer_fil.bind(specs))

## Spec d'un ennemi à IA propre pour lancer_prechauffe : modèle bâti dans le fil, script chargé en tâche de fond.
static func spec_ia(nom: String, ident: String, chemin_script: String) -> Dictionary:
	return {"ia": nom, "ident": ident, "script": chemin_script}

## Modèle d'un ennemi à IA propre (`nom` : "mage_nordique", "troll_givre") : celui bâti d'avance pour `ident` s'il existe, sinon bâti ici.
static func modele_ia(nom: String, ident: String) -> Node3D:
	_mx.lock()
	var pr: Variant = _prets_ia.get(ident)
	_prets_ia.erase(ident)
	_mx.unlock()
	if pr is Array and String(pr[0]) == nom and is_instance_valid(pr[1]):
		return pr[1]
	if pr is Array and is_instance_valid(pr[1]):
		(pr[1] as Node).free()
	return _fabriquer_ia(nom)

static func _fabriquer_ia(nom: String) -> Node3D:
	match nom:
		"mage_nordique":
			return MageNordique.creer({})
		"troll_givre":
			return TrollGivre.creer({})
	if BeteQuat.ESPECES.has(nom):         # bêtes et faune Quaternius (scripts/bete_quat.gd)
		return PersosQuat.creer(BeteQuat.modele_pq(nom))
	return null

## Dans le fil de préchauffage (sous _bm : les fabriques ont des caches statiques, comme les archétypes).
static func _preparer_ia(nom: String, ident: String) -> void:
	if ident == "":
		return
	_mx.lock()
	var deja := _prets_ia.has(ident)
	_mx.unlock()
	if deja:
		return
	FilVerrou.verrouiller(_bm)
	var n := _fabriquer_ia(nom)
	_bm.unlock()
	if n == null:
		return
	_mx.lock()
	_prets_ia[ident] = [nom, n]
	_mx.unlock()

## Tirages aléatoires (graine = ident) d'une spec -> description complète de la variante (clé du gabarit). Même ordre de tirages qu'avant.
static func _choix(spec: Dictionary) -> Dictionary:
	var boss: String = spec.get("boss", "")
	var app: Dictionary = spec.get("apparence", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = String(spec.get("ident", "")).hash()
	var bandit: bool = app.has("tenue") and not bool(app.get("draugr", true))
	if boss == "hrafn":
		return {"t": "hrafn"}
	elif boss == "svanhild" or boss == "jarl":
		var db := {"t": "boss", "boss": boss}
		if ModelesTripo.ancien_impose(spec):
			db["ancien"] = true      # jarl gelé : ancien corps DraugrNordique malgré le draugr Tripo (docs/ARMURES_TRIPO.md)
		return db
	elif bandit and spec.get("archer", false):
		var homme := rng.randf() < 0.5                      # environ la moitié des archers bandits sont des hommes (corps homme de l'archétype)
		return {"t": "barcher", "homme": homme, "s": rng.randi() % 3}
	elif bandit:
		var casque := rng.randf() < 0.45 or String(app.get("casque", "")) != ""
		var arme: String = ["hache", "epee", "hache", "masse"][rng.randi() % 4]
		var bouclier: String = ["", "", "dos"][rng.randi() % 3]
		# vraie arme du catalogue (data/armes/armes_ennemis.json) : tirage à graine propre, il ne décale aucun des tirages ci-dessus ; casqué = costaud
		var arme_id := ArmesEnnemis.tirer("bandit_costaud" if casque else "bandit", String(spec.get("ident", "")))
		return {"t": "bandit", "casque": casque, "arme": arme, "arme_id": arme_id, "bouclier": bouclier, "tenue": rng.randi() % TENUES_BANDIT.size()}
	var archer := bool(spec.get("archer", false))
	var type := String(spec.get("type", "sbire"))
	var etat := rng.randi() % 4
	var arme_d := "epee"
	var bouclier_d := "bras"
	if type == "sbire":
		bouclier_d = "" if rng.randf() < 0.7 else "dos"
		arme_d = ["epee", "hache", "epee"][rng.randi() % 3] as String
	elif rng.randf() < 0.3:
		arme_d = "hache"
	if archer:
		bouclier_d = ""
		arme_d = "arc"
	if bool(spec.get("zombie", false)):
		# draugr « zombie » (draugr.gd, option zombie) : mains nues, sans bouclier ; tirages ci-dessus inchangés (les autres variantes aussi)
		bouclier_d = ""
		arme_d = "mains"
	# environ 1 draugr sur 3 sans casque (crâne et cheveux funéraires visibles)
	var sans_casque := rng.randf() < 0.34
	# C10 : lueur des orbites Givre / Sang / Braise (tirage ajouté après les autres : armes, casques, états inchangés)
	var r_l := rng.randf()
	var lueur := "givre" if r_l < 0.5 else ("sang" if r_l < 0.75 else "braise")
	var d := {"t": "draugr", "etat": etat, "arme": arme_d, "bouclier": bouclier_d, "sans_casque": sans_casque, "lueur": lueur}
	if arme_d == "epee" or arme_d == "hache":
		# vieille arme usée du catalogue (corps Tripo) : « guerrier » = draugr ancien (armes plus lourdes) ; tirage à graine propre
		var profil_d := "draugr_ancien" if type == "guerrier" else "draugr"
		d["profil"] = profil_d
		d["arme_id"] = ArmesEnnemis.tirer(profil_d, String(spec.get("ident", "")))
	if ModelesTripo.ancien_impose(spec):
		d["ancien"] = true      # « "modele_ancien": true » : ancien corps DraugrNordique malgré les modèles Tripo (factions, docs/MODELES_TRIPO.md)
	return d

## Corps (clé, fabrique) d'une variante.
static func _def_corps(ch: Dictionary) -> Array:
	match String(ch["t"]):
		"hrafn":
			return ["hrafn", func() -> Node3D: return GuerrierNordique.creer({"casque": true, "bouclier": "dos", "epee": true})]
		"boss":
			var b := String(ch["boss"])
			if _boss_tripo(ch):
				return ["boss_" + b + "_tripo", func() -> Node3D: return EnnemiTripo.creer("draugr", ArmesEnnemis.tirer("jarl", b), "jarl")]      # hache de Kolbeinn
			return ["boss_" + b, func() -> Node3D: return DraugrNordique.creer({"bouclier": "bras" if b == "jarl" else "", "epee": true, "corps": "femme" if b == "svanhild" else "homme"})]
		"barcher":
			var h: bool = ch["homme"]
			var id_a := "bandit_archer_h" if h else "bandit_archere"     # pnj/realisme_v1 : visage, étoffes usées (RealismePnj)
			return ["archere_%s%s" % [h, "_r1" if RealismePnj.concerne(id_a) else ""], func() -> Node3D:
				var n := ChasseresseNordique.creer({"corps": "homme"} if h else {})
				RealismePnj.appliquer(n, id_a)
				return n]
		"bandit":
			var c: bool = ch["casque"]
			var bo: String = ch["bouclier"]
			return ["bandit_%s_%s%s" % [c, bo, "_r1" if RealismePnj.concerne("bandit") else ""], func() -> Node3D:
				var n := GuerrierNordique.creer({"casque": c, "bouclier": bo, "epee": false})
				RealismePnj.appliquer(n, "bandit")     # pnj/realisme_v1 : visage, étoffes usées et crottées (RealismePnj)
				return n]
	# Modèles Tripo par défaut (ModelesTripo) : corps générés (arme du jeu incluse) à la place du corps DraugrNordique ; le zombie (mains nues,
	# clips Zombie_*) et les draugrs « modele_ancien » gardent l'ancien corps ; tous : --modeles-anciens[=ennemis].
	if EnnemiTripo.actif() and not bool(ch.get("ancien", false)) and String(ch["arme"]) != "mains":
		var arme_t: String = ch["arme"]
		var id_t := "archer" if arme_t == "arc" else "draugr"
		var arme_c: String = ch.get("arme_id", arme_t)      # arme du catalogue (sinon l'ancienne « epee » / « hache » / « arc »)
		var profil_t: String = ch.get("profil", "")
		return ["tripo_%s_%s" % [id_t, arme_c], func() -> Node3D: return EnnemiTripo.creer(id_t, arme_c, profil_t)]
	var bd: String = ch["bouclier"]
	var ep: bool = ch["arme"] == "epee"
	var ca: bool = not ch["sans_casque"]
	return ["draugr_%s_%s_%s" % [bd, ep, ca], func() -> Node3D: return DraugrNordique.creer({"bouclier": bd, "epee": ep, "casque": ca})]

## Gabarit de corps `cle` (bâti par `fab` s'il n'existe pas encore).
static func _gabarit(cle: String, fab: Callable) -> Node3D:
	_mx.lock()
	var g: Node3D = _modeles.get(cle)
	_mx.unlock()
	if g != null:
		return g
	FilVerrou.verrouiller(_bm)      # fil principal : vide la file du serveur de rendu en attendant (le fil des ennemis peut tenir _bm)
	_mx.lock()
	g = _modeles.get(cle)
	_mx.unlock()
	if g == null:
		g = fab.call()
		_resoudre_accroches(g)
		_mx.lock()
		_modeles[cle] = g
		_mx.unlock()
	_bm.unlock()
	return g

## Gabarit bâti hors de l'arbre : un BoneAttachment3D dont `bone_name` a été posé avant d'être mis sous le Skeleton3D garde bone_idx = -1 ;
## duplicate() recopie ce -1 et Godot avertit « Bone index -1 out of range » à chaque copie (_corps). On résout l'index une fois ici.
static func _resoudre_accroches(g: Node) -> void:
	for ba: BoneAttachment3D in g.find_children("*", "BoneAttachment3D", true, false):
		var sk := ba.get_parent() as Skeleton3D
		if sk != null and ba.bone_idx < 0 and ba.bone_name != "":
			var i := sk.find_bone(ba.bone_name)
			if i >= 0:
				ba.bone_idx = i

## Copie du corps de la variante `ch` (neuve, hors de l'arbre).
static func _corps(ch: Dictionary) -> Node3D:
	var d := _def_corps(ch)
	var gab := _gabarit(String(d[0]), d[1])
	var n := gab.duplicate() as Node3D
	_relier(gab, n)
	return n

## Ce que duplicate() ne recopie pas : les variables de script du PoseArcher (archers bandits) et le signal qui échange les arcs.
static func _relier(gab: Node3D, copie: Node3D) -> void:
	var sg := _sq(gab)
	var sc := _sq(copie)
	if sg == null or sc == null:
		return
	# Aplomb de l'arme des corps Tripo (arme_aplomb_tripo.gd) : ses variables de script ne sont pas copiées par duplicate() -> sans
	# ce relais la copie gardait la lame du clip (« en broche » / de travers au repos et en marche).
	var ag := sg.get_node_or_null("Arme/Aplomb")
	var ac := sc.get_node_or_null("Arme/Aplomb")
	if ag != null and ac != null:
		for v: String in ["base", "centre", "ech", "grip", "incl", "os", "torsion", "cible", "limite"]:
			ac.set(v, ag.get(v))
		ac.set("sq", sc)
		ac.set("arme", (sc.get_node("Arme") as Node).get_child(0))
		ac.set("ap", copie.get_node("Animations"))
	var mg := sg.get_node_or_null("PoseArcher")
	var mc := sc.get_node_or_null("PoseArcher")
	if mg == null or mc == null:
		return
	var ap := copie.get_node("Animations") as AnimationPlayer
	mc.ap = ap
	mc.os_ = mg.os_
	mc.bande = mg.bande
	mc.relache = mg.relache
	mc.origines = mg.origines
	mc.mi_porte = sc.get_node_or_null("arc_porte")
	mc.mi_vise = sc.get_node_or_null("arc_vise")
	mc.mi_relache = sc.get_node_or_null("arc_relache")
	# Callable lié à l'objet (et non lambda qui le capture) : se déconnecte seul quand la copie est libérée
	# (la lambda recevait « Lambda capture at index 0 was freed » si l'animation changeait pendant la libération).
	ap.current_animation_changed.connect(Callable(mc, "visibilites").bind(0.0))

static func _sq(n: Node3D) -> Skeleton3D:
	return n.find_child("Skeleton3D", true, false) as Skeleton3D

# ======================================================================================================== squelettes
## Squelette nordique (draugr.gd, types « squelette* ») : copie d'un gabarit SqueletteGuerrier. Arme : imposée (« variante »), arc pour
## les archers, sinon tirée de l'identifiant (graine fixe : même squelette à chaque partie) — 1 sur 3 en sbire à la hache, crâne nu.
## Indépendant de --pnj-anciens (les squelettes n'ont pas d'ancien corps).
static func squelette(spec := {}) -> Node3D:
	if EnnemiTripo.actif() and not ModelesTripo.ancien_impose(spec):      # Tripo par défaut : squelette généré (mains nues, ou arc) ; ancien SqueletteGuerrier : --modeles-anciens[=ennemis] ou « modele_ancien »
		var arme_t := arme_squelette(spec)
		# le guerrier tient une vraie arme du catalogue (épée rouillée, gourdin, hachette : tirage à graine stable) ; l'archer garde l'arc
		var arme_c := ""
		if arme_t != "arc":
			var v := String(spec.get("variante", ""))
			arme_c = ArmesEnnemis.tirer("squelette", String(spec.get("ident", ""))) if not ["epee", "hache"].has(v) else ("epee_soldat" if v == "epee" else "hachette")
		var poings := arme_t != "arc" and arme_c == ""
		var t := EnnemiTripo.creer("squelette", "arc" if arme_t == "arc" else arme_c, "squelette")
		t.set_meta("squelette_poings", poings)
		t.set_meta("variante", "squelette_" + ("poings" if poings else (arme_c if arme_c != "" else arme_t)))
		t.set_meta("teinte", "ivoire")
		return t
	return SqueletteGuerrier.modele(arme_squelette(spec), teinte_squelette(spec))

## Variante de teinte d'un squelette (C10) : imposée (spec « teinte » : givre, sang, braise, ivoire), sinon tirée de l'identifiant
## (graine propre, indépendante du tirage de l'arme : même squelette, même teinte à chaque partie). Parts : SqueletteGuerrier.PARTS_TEINTES.
static func teinte_squelette(spec: Dictionary) -> String:
	var t := String(spec.get("teinte", ""))
	if t == "ivoire" or SqueletteGuerrier.TEINTES.has(t):
		return t
	var id := String(spec.get("ident", ""))
	if id == "":
		return "ivoire"
	var rng := RandomNumberGenerator.new()
	rng.seed = (id + "|teinte").hash()
	var x := rng.randf()
	for p: Array in SqueletteGuerrier.PARTS_TEINTES:
		if x < float(p[1]):
			return String(p[0])
		x -= float(p[1])
	return "ivoire"

static func arme_squelette(spec: Dictionary) -> String:
	var v := String(spec.get("variante", ""))
	if SqueletteGuerrier.PIECES.has(v):
		return v
	if bool(spec.get("archer", false)) or String(spec.get("type", "")) == "squelette_archer":
		return "arc"
	var rng := RandomNumberGenerator.new()
	rng.seed = String(spec.get("ident", "")).hash()
	return "hache" if rng.randf() < 0.34 else "epee"

# ======================================================================================================== draugrs
## Draugr ordinaire : décomposition (teinte), bouclier ou non, arme (épée / hache / arc).
static func _draugr(ch: Dictionary) -> Node3D:
	var etat: int = ch["etat"]
	var arme: String = ch["arme"]
	var bouclier: String = ch["bouclier"]
	var sans_casque: bool = ch["sans_casque"]
	var n := _corps(ch)
	var sq := _sq(n)
	if n.has_meta("tripo_ennemi"):      # corps Tripo : couleurs, arme et yeux sont déjà ceux du modèle
		n.set_meta("variante", "draugr_tripo_%s" % String(ch.get("arme_id", arme)))
		n.set_meta("teinte", "givre")
		return n
	var teintes: Array[Color] = [Color(1, 1, 1), Color(0.86, 1.02, 0.9), Color(0.72, 0.7, 0.68), Color(0.88, 0.98, 1.12)]
	var lueur := String(ch.get("lueur", "givre"))
	_teinter_tout(n, teintes[etat], LUEURS_DRAUGR.get(lueur, Vector3(-1, -1, -1)))
	if arme == "hache" or arme == "masse":
		_poser_arme(sq, arme)
	elif arme == "arc":
		_arc(sq)
	n.set_meta("variante", "draugr_%s_%s_%s%s" % [["os_sec", "moisi", "cendre", "gele"][etat], arme, bouclier, "_nu" if sans_casque else ""])
	n.set_meta("teinte", lueur)
	return n

## Boss sur un corps Tripo (seulement le jarl gelé : Svanhild est une femme, le draugr Tripo un homme) : modèles Tripo actifs (groupe
## « ennemis ») et pas de « modele_ancien ».
static func _boss_tripo(ch: Dictionary) -> bool:
	return String(ch.get("boss", "")) == "jarl" and EnnemiTripo.actif() and not bool(ch.get("ancien", false))

## Couronne du jarl gelé sur le heaume du draugr Tripo (repère du squelette au repos, mesuré sur tripo_draugr_rig.glb : coupe du heaume
## à y = 1,75 -> x ±0,08, z -0,143 .. 0,093) : bandeau elliptique qui épouse le heaume + fleurons pointus. Les « cornes » en boîtes et
## la cape-planche de DraugrNordique juraient sur le modèle Tripo (planche carrée, panneau raide sorti du dos) : écartées ; le dos
## fourré du modèle Tripo fait office de manteau.
const COURONNE_TRIPO := {"cen": Vector3(0.0, 1.745, -0.025), "rx": 0.098, "rz": 0.138, "haut": 0.04, "ep": 0.014, "seg": 16, "fleurons": 8, "pointe": 0.075}

static func _couronne_tripo(sq: Skeleton3D) -> void:
	var c: Dictionary = COURONNE_TRIPO
	var cen: Vector3 = c["cen"]
	var n: int = c["seg"]
	var h: float = c["haut"]
	var ep: float = c["ep"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pt := func(a: float, d: float, y: float) -> Vector3:
		return cen + Vector3(sin(a) * (float(c["rx"]) + d), y, cos(a) * (float(c["rz"]) + d))
	var sommet_uv := func(q: Vector3) -> void:      # UV cylindriques (le métal de la palette s'enroule autour du bandeau)
		var d := q - cen
		st.set_uv(Vector2(atan2(d.x, d.z) / TAU * 3.0, d.y * 10.0))
		st.add_vertex(q)
	var quad := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
		for q: Vector3 in [p0, p1, p2, p0, p2, p3]:
			sommet_uv.call(q)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		quad.call(pt.call(a0, ep, 0.0), pt.call(a1, ep, 0.0), pt.call(a1, ep, h), pt.call(a0, ep, h))          # face extérieure
		quad.call(pt.call(a1, 0.0, 0.0), pt.call(a0, 0.0, 0.0), pt.call(a0, 0.0, h), pt.call(a1, 0.0, h))      # face intérieure
		quad.call(pt.call(a0, 0.0, h), pt.call(a0, ep, h), pt.call(a1, ep, h), pt.call(a1, 0.0, h))            # dessus
		quad.call(pt.call(a1, 0.0, 0.0), pt.call(a1, ep, 0.0), pt.call(a0, ep, 0.0), pt.call(a0, 0.0, 0.0))    # dessous
	var nf: int = c["fleurons"]
	for k in nf:
		var a := TAU * k / nf
		var l := 0.028
		var pa := a - l / float(c["rx"])
		var pb := a + l / float(c["rx"])
		var haut: float = float(c["pointe"]) * (1.0 if k % 2 == 0 else 0.62)
		var sommet: Vector3 = pt.call(a, ep * 0.5, h + haut)
		var b0: Vector3 = pt.call(pa, ep, h)
		var b1: Vector3 = pt.call(pb, ep, h)
		var i0: Vector3 = pt.call(pa, 0.0, h)
		var i1: Vector3 = pt.call(pb, 0.0, h)
		for tri: Array in [[b0, b1, sommet], [i1, i0, sommet], [i0, b0, sommet], [b1, i1, sommet]]:
			for q: Vector3 in tri:
				sommet_uv.call(q)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	mesh.surface_set_material(0, _materiau("couronne_jarl_tripo", ["#1d1a14", "#373020", "#544a2e", "#76693f"], Color(0.03, 0.025, 0.01)))
	var acc := BoneAttachment3D.new()
	acc.name = "Couronne"
	acc.bone_name = "Head"
	sq.add_child(acc)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = sq.get_bone_global_rest(sq.find_bone("Head")).affine_inverse()
	acc.add_child(mi)

## Chefs draugrs : couronne, givre, plus imposants (l'échelle ×1,1 est posée par draugr.gd / _regler_boss).
static func _boss_draugr(ch: Dictionary) -> Node3D:
	# Svanhild est une reine : corps femme ; le jarl gelé reste un homme
	var boss := String(ch["boss"])
	var n := _corps(ch)
	var sq := _sq(n)
	if _boss_tripo(ch):
		# jarl gelé sur le corps du draugr Tripo (armure générée, épée du jeu au poing) : givre bleuté, couronne à cornes posée sur le
		# heaume Tripo (plus bas et plus large que le crâne de DraugrNordique), cape royale décollée du dos fourré
		_teinter_tout(n, Color(0.9, 0.98, 1.12))
		_couronne_tripo(sq)
		n.set_meta("variante", "boss_%s_tripo" % boss)
		return n
	if boss == "svanhild":
		_teinter_tout(n, Color(0.82, 1.0, 1.28))
		_couronne(sq, "givre")
		_cape_royale(sq, Color(0.5, 0.66, 0.95))
	else:
		_teinter_tout(n, Color(0.92, 0.98, 1.1))
		_couronne(sq, "cornes")
		_cape_royale(sq, Color(0.55, 0.15, 0.15))
	n.set_meta("variante", "boss_" + boss)
	return n

# ======================================================================================================== bandits
const TENUES_BANDIT := [
	{"tun": Color(0.62, 0.5, 0.4), "pan": Color(0.75, 0.62, 0.5), "bot": Color(0.7, 0.62, 0.55), "cape": Color(0.4, 0.33, 0.3), "ch": Color(0.55, 0.42, 0.3)},
	{"tun": Color(0.5, 0.52, 0.5), "pan": Color(0.6, 0.55, 0.62), "bot": Color(0.6, 0.55, 0.5), "cape": Color(0.36, 0.36, 0.4), "ch": Color(0.8, 0.62, 0.4)},
	{"tun": Color(0.7, 0.58, 0.42), "pan": Color(0.5, 0.48, 0.5), "bot": Color(0.55, 0.45, 0.38), "cape": Color(0.42, 0.3, 0.26), "ch": Color(0.35, 0.3, 0.26)},
	{"tun": Color(0.45, 0.4, 0.38), "pan": Color(0.62, 0.52, 0.42), "bot": Color(0.5, 0.46, 0.44), "cape": Color(0.28, 0.27, 0.29), "ch": Color(0.7, 0.66, 0.6)},
]

static func _bandit(ch: Dictionary) -> Node3D:
	var casque: bool = ch["casque"]
	var arme: String = ch["arme"]
	var n := _corps(ch)
	var sq := _sq(n)
	var t: Dictionary = TENUES_BANDIT[int(ch["tenue"])]
	_teinter_piece(sq, "tunique", t["tun"])
	_teinter_piece(sq, "pantalon", t["pan"])
	_teinter_piece(sq, "bottes", t["bot"])
	_teinter_piece(sq, "brassards", Color(0.7, 0.62, 0.55))
	_teinter_piece(sq, "mante", Color(0.8, 0.7, 0.6))
	_teinter_piece(sq, "Hair_Long", t["ch"])
	_teinter_piece(sq, "Hair_Beard", t["ch"])
	_teinter_acc(sq, Color(0.74, 0.68, 0.62), t["cape"])
	var arme_id: String = ch.get("arme_id", "")
	var poing := EnnemiTripo.poing_mesure(sq, "bandit")      # poing MESURÉ sur la main du bandit (centre + ligne des articulations)
	var tenue: Node3D = ArmesEnnemis.poser(sq, poing["centre"], "bandit", arme_id, "bandit_costaud" if casque else "bandit", poing["axe"]) if arme_id != "" else null
	if tenue != null:
		(sq.get_node("Arme/Aplomb") as Node).set("ap", n.get_node("Animations"))
		n.set_meta("arme_id", arme_id)
		n.set_meta("arme_profil", "bandit_costaud" if casque else "bandit")
	else:
		_poser_arme(sq, arme)
	n.set_meta("variante", "bandit_%s_%s" % [arme_id if tenue != null else arme, "casque" if casque else "tete_nue"])
	return n

static func _bandit_archer(ch: Dictionary) -> Node3D:
	var homme: bool = ch["homme"]
	var n := _corps(ch)
	var sq := _sq(n)
	var s: int = ch["s"]
	var f: Color = [Color(1.5, 0.85, 0.12), Color(1.1, 0.8, 0.12), Color(1.7, 0.9, 0.12)][s]   # le jaque de la chasseresse tire sur le bleu : on le ramène au brun sombre
	_teinter_piece(sq, "tunique", f)
	_teinter_piece(sq, "pantalon", f * Color(0.9, 0.9, 0.95))
	_teinter_piece(sq, "bottes", Color(0.7, 0.62, 0.55))
	_teinter_piece(sq, "brassards", Color(0.7, 0.62, 0.55))
	_teinter_piece(sq, "mante", Color(0.8, 0.7, 0.6))
	_teinter_piece(sq, "Hair_Long", [Color(0.4, 0.34, 0.3), Color(0.7, 0.5, 0.36), Color(0.28, 0.24, 0.22)][s])
	_teinter_acc(sq, Color(1.0, 0.62, 0.1), Color(1.1, 0.62, 0.1))
	n.set_meta("variante", "archer_bandit_%d" % s)
	n.set_meta("archer_homme", homme)
	return n

## Hrafn : chef bandit — GuerrierNordique casqué, mante de fourrure brune sombre, cape brune, lame à l'épée de l'archétype.
static func _hrafn(ch: Dictionary) -> Node3D:
	var n := _corps(ch)
	var sq := _sq(n)
	_teinter_piece(sq, "tunique", Color(0.55, 0.46, 0.38))
	_teinter_piece(sq, "pantalon", Color(0.55, 0.52, 0.52))
	_teinter_piece(sq, "bottes", Color(0.62, 0.55, 0.5))
	_teinter_piece(sq, "mante", Color(0.7, 0.55, 0.42))
	_teinter_piece(sq, "Hair_Long", Color(0.3, 0.27, 0.25))
	_teinter_piece(sq, "Hair_Beard", Color(0.3, 0.27, 0.25))
	_teinter_acc(sq, Color(0.8, 0.74, 0.68), Color(1.45, 0.85, 0.2))
	n.set_meta("variante", "hrafn")
	return n

# ======================================================================================================== teintes
## Clone partagé d'un matériau avec une teinte multipliée (même matériau + même teinte = même clone).
## C10 : lueur des orbites des draugrs par variante (givre = celle de DraugrNordique ; sang, braise = celles des squelettes).
const LUEURS_DRAUGR := {"sang": Vector3(8.0, 1.0, 0.6), "braise": Vector3(8.5, 3.6, 0.5)}

## `lueur` (x < 0 = inchangée) : émission du fond des orbites (shader ps1_draugr, sommets d'alpha < 1 : les yeux seulement).
static func _cloner(m: ShaderMaterial, f: Color, lueur := Vector3(-1, -1, -1)) -> ShaderMaterial:
	var k := "%d|%s|%s" % [m.get_instance_id(), f.to_html(), lueur]
	if _clones.has(k):
		return _clones[k]
	var c := m.duplicate() as ShaderMaterial
	var te: Variant = m.get_shader_parameter("teinte")
	c.set_shader_parameter("teinte", (te if te is Color else Color.WHITE) * f)
	if lueur.x >= 0.0 and m.get_shader_parameter("lueur") != null:
		c.set_shader_parameter("lueur", lueur)
	Palette.suivre(c)
	Palette._appliquer(c, Palette._ps1_actif)
	_clones[k] = c
	return c

static func _teinter(mi: MeshInstance3D, f: Color, seulement := "", lueur := Vector3(-1, -1, -1)) -> void:
	if mi == null or mi.mesh == null:
		return
	if mi.material_override is ShaderMaterial:
		mi.material_override = _cloner(mi.material_override, f, lueur)
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.get_surface_override_material(s)
		if m == null:
			m = mi.mesh.surface_get_material(s)
		if m is ShaderMaterial:
			var dec: bool = (m as ShaderMaterial).get_shader_parameter("decoupe") == true
			if seulement == "op" and dec or seulement == "dec" and not dec:
				continue
			mi.set_surface_override_material(s, _cloner(m, f, lueur))

static func _teinter_piece(sq: Skeleton3D, nom: String, f: Color) -> void:
	_teinter(sq.get_node_or_null(nom) as MeshInstance3D, f)

static func _teinter_acc(sq: Skeleton3D, op: Color, dec: Color) -> void:
	var mi := sq.get_node_or_null("accessoires") as MeshInstance3D
	_teinter(mi, op, "op")
	_teinter(mi, dec, "dec")

## Toutes les pièces visibles du corps (draugr : décomposition / givre).
static func _teinter_tout(n: Node3D, f: Color, lueur := Vector3(-1, -1, -1)) -> void:
	for mi: MeshInstance3D in _sq(n).find_children("*", "MeshInstance3D", false, false):
		if mi.visible:
			_teinter(mi, f, "", lueur)

# ======================================================================================================== armes
static func _boite(st: SurfaceTool, c: Vector3, h: Vector3, rot := Basis.IDENTITY) -> void:
	for a in 3:
		for sgn: float in [-1.0, 1.0]:
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(a + 1) % 3] = 1.0
			v[(a + 2) % 3] = 1.0
			var n := Vector3.ZERO
			n[a] = sgn
			var hu: float = h[(a + 1) % 3]
			var hv: float = h[(a + 2) % 3]
			var p := [c + rot * (n * h[a] - u * hu - v * hv), c + rot * (n * h[a] + u * hu - v * hv), c + rot * (n * h[a] + u * hu + v * hv), c + rot * (n * h[a] - u * hu + v * hv)]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			var ordre := [0, 1, 2, 0, 2, 3] if sgn > 0.0 else [0, 2, 1, 0, 3, 2]
			st.set_normal(rot * n)
			for i: int in ordre:
				st.set_uv(uvs[i])
				st.add_vertex(p[i])

## Coin de fer (tête de hache) : dos épais en x=0, tranchant fin en x=lg ; le tranchant (demi-hauteur h_tr) est plus long que le dos (h_dos).
static func _coin(st: SurfaceTool, o: Vector3, lg: float, h_dos: float, h_tr: float, ep: float) -> void:
	var P := [o + Vector3(0, -h_dos, -ep), o + Vector3(0, -h_dos, ep), o + Vector3(0, h_dos, ep), o + Vector3(0, h_dos, -ep),
		o + Vector3(lg, -h_tr, 0), o + Vector3(lg, h_tr, 0)]
	var T := [[0, 3, 2], [0, 2, 1], [0, 4, 5], [0, 5, 3], [1, 2, 5], [1, 5, 4], [0, 1, 4], [3, 5, 2]]
	var c := o + Vector3(lg * 0.4, 0, 0)
	for t: Array in T:
		var a: Vector3 = P[t[0]]
		var b: Vector3 = P[t[1]]
		var d: Vector3 = P[t[2]]
		var n := (b - a).cross(d - a).normalized()
		if n.dot((a + b + d) / 3.0 - c) < 0.0:
			var tmp := b
			b = d
			d = tmp
			n = -n
		st.set_normal(n)
		st.set_uv(Vector2(0, 0))
		st.add_vertex(a)
		st.set_uv(Vector2(1, 0))
		st.add_vertex(b)
		st.set_uv(Vector2(1, 1))
		st.add_vertex(d)

static func _materiau(cle: String, pal: Array, em := Color.BLACK) -> ShaderMaterial:
	if not _mat.has(cle):
		var m := Palette.materiau(Palette.tex(cle, pal, 4, 0.7), Vector2(1, 3), Color.WHITE, true)
		m.set_shader_parameter("tex_neige", m.get_shader_parameter("tex_base"))
		if em != Color.BLACK:
			m.set_shader_parameter("emission", em)
		_mat[cle] = m
	return _mat[cle]

## Maillage d'arme : repère de l'épée du joueur (poignée à l'origine, pointe vers +Y).
static func _arme_mesh(nom: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var bois := SurfaceTool.new()
	bois.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fer := SurfaceTool.new()
	fer.begin(Mesh.PRIMITIVE_TRIANGLES)
	match nom:
		"hache":
			_boite(bois, Vector3(0, 0.34, 0), Vector3(0.016, 0.40, 0.016))
			_boite(fer, Vector3(0, 0.755, 0), Vector3(0.012, 0.02, 0.012))      # pointe de manche
			_coin(fer, Vector3(0.012, 0.68, 0), 0.15, 0.07, 0.15, 0.022)         # tranchant biseauté, plus long que le dos
			_boite(fer, Vector3(-0.02, 0.68, 0), Vector3(0.022, 0.04, 0.02))     # talon
		"masse":
			_boite(bois, Vector3(0, 0.30, 0), Vector3(0.016, 0.34, 0.016))
			for k in 4:
				var r := Basis(Vector3.UP, k * PI / 4.0)
				_boite(fer, Vector3(0, 0.67, 0), Vector3(0.012, 0.075, 0.045), r)
			_boite(fer, Vector3(0, 0.75, 0), Vector3(0.012, 0.03, 0.012))
		"epee_courte":
			_boite(bois, Vector3(0, 0.05, 0), Vector3(0.017, 0.07, 0.017))
			_boite(fer, Vector3(0, 0.125, 0), Vector3(0.07, 0.015, 0.016))
			_boite(fer, Vector3(0, 0.45, 0), Vector3(0.025, 0.31, 0.005))
	for st: SurfaceTool in [bois, fer]:
		st.generate_tangents()
		st.commit(mesh)
	mesh.surface_set_material(0, _materiau("arme_bois", BOIS))
	mesh.surface_set_material(1, _materiau("arme_fer", ROUILLE if nom != "epee_courte" else FER))
	return mesh

static func _poser_arme(sq: Skeleton3D, nom: String) -> void:
	var acc := BoneAttachment3D.new()
	acc.name = "Arme"
	acc.bone_name = "hand_r"
	sq.add_child(acc)
	if nom == "epee":
		var src: Node3D = (load("res://assets/modeles/joueur/epee_nordique.glb") as PackedScene).instantiate()
		src.transform = PRISE
		acc.add_child(src)
		var rouille := _materiau("arme_rouille", ROUILLE)
		for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = rouille
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _arme_mesh(nom)
	mi.transform = PRISE
	acc.add_child(mi)

## Arc en main (draugr archer) : le maillage « arc » du squelette-guerrier, même rig, repris sur le squelette humain.
static func _arc(sq: Skeleton3D) -> void:
	var copie := SqueletteGuerrier.arc()
	sq.add_child(copie)
	copie.skeleton = NodePath("..")
	var bois := _materiau("arc_bois", BOIS)
	for s in copie.mesh.get_surface_count():
		copie.set_surface_override_material(s, bois)

# ======================================================================================================== boss
## Couronne posée sur le casque (os Head) : givre = pointes fines et hautes ; cornes = diadème + deux cornes.
static func _couronne(sq: Skeleton3D, genre: String) -> void:
	var tete := sq.get_bone_global_rest(sq.find_bone("Head"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cen := Vector3(0.0, 1.835, -0.012)
	if genre == "givre":
		for i in 9:
			var a := TAU * i / 9.0
			var p := cen + Vector3(sin(a), 0.0, cos(a)) * 0.108
			var h := 0.15 if i % 2 == 0 else 0.095
			_boite(st, p + Vector3(0, h * 0.5, 0), Vector3(0.013, h * 0.5, 0.013), Basis(Vector3.UP, a))
		_boite(st, cen + Vector3(0, 0.01, 0), Vector3(0.112, 0.014, 0.112))
	else:
		for s: float in [-1.0, 1.0]:
			_boite(st, cen + Vector3(s * 0.15, 0.06, 0), Vector3(0.018, 0.075, 0.018), Basis(Vector3.BACK, s * -0.4))
			_boite(st, cen + Vector3(s * 0.21, 0.15, 0), Vector3(0.015, 0.07, 0.015), Basis(Vector3.BACK, s * -0.9))
		_boite(st, cen + Vector3(0, 0.01, 0), Vector3(0.115, 0.016, 0.115))
	st.generate_tangents()
	var mesh := st.commit()
	mesh.surface_set_material(0, _materiau("couronne_" + genre, GIVRE if genre == "givre" else OR_TERNE, Color(0.25, 0.45, 0.6) if genre == "givre" else Color(0.08, 0.06, 0.02)))
	var acc := BoneAttachment3D.new()
	acc.name = "Couronne"
	acc.bone_name = "Head"
	sq.add_child(acc)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = tete.affine_inverse()
	acc.add_child(mi)

## Cape royale pourrie : un rideau d'étoffe fendu dans le dos (suit spine_03), pas de ressort (draugr = lambeaux raides).
static func _cape_royale(sq: Skeleton3D, couleur: Color) -> void:
	var rest := sq.get_bone_global_rest(sq.find_bone("spine_03"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# panneaux étagés (haut -> bas) légèrement déchirés, dans le dos (z < 0)
	var hauts := [1.50, 1.12, 0.72, 0.36]
	var larg := [0.20, 0.23, 0.21, 0.17]
	for i in 3:
		var y0: float = hauts[i]
		var y1: float = hauts[i + 1]
		_boite(st, Vector3(0, (y0 + y1) * 0.5, -0.17 - 0.015 * i), Vector3(larg[i], (y0 - y1) * 0.5, 0.008))
	st.generate_tangents()
	var mesh := st.commit()
	var cle := "cape_royale_" + couleur.to_html()
	if not _mat.has(cle):
		var m := Palette.materiau(Palette.tex(cle, ["#0e1018", "#1a1d29", "#262b3c", "#363c52"], 4, 0.8), Vector2(1, 3), couleur, true)
		m.set_shader_parameter("tex_neige", m.get_shader_parameter("tex_base"))
		_mat[cle] = m
	mesh.surface_set_material(0, _mat[cle])
	var acc := BoneAttachment3D.new()
	acc.name = "CapeRoyale"
	acc.bone_name = "spine_03"
	sq.add_child(acc)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = rest.affine_inverse()
	acc.add_child(mi)

## Position de la main qui tient l'arc (départ de la flèche), en repère monde ; Vector3.INF si le squelette n'a pas la main.
static func main_de_tir(modele: Node3D) -> Vector3:
	var sq := _sq(modele) if modele else null
	if sq == null:
		return Vector3.INF
	var i := sq.find_bone("hand_l")
	if i < 0:
		return Vector3.INF
	return sq.global_transform * sq.get_bone_global_pose(i).origin
