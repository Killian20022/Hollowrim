extends RefCounted
## LOT T (audit technique 2026-12-03) : briques communes des outils de campagne de la phase 4 (session_longue_solo.gd,
## audit_memoire_cycles.gd, stress_charge.gd). Aucune dépendance du jeu n'est modifiée : tout est lu (Performance, groupes, arbre).
## Pas de class_name (pas besoin de --import) : `const LT := preload("res://outils/lot_t_commun.gd")`.
##
## - CompteurErreurs (Logger, Godot >= 4.5) : compte DANS le processus les SCRIPT ERROR, ERROR (moteur), WARNING, erreurs de shader,
##   avec les derniers messages et l'action du bot en cours (étiquette) au moment de l'erreur.
## - construire_monde() : charge scenes/foret_test.tscn comme l'écran de chargement du jeu (Jeu.chargement_etale = vrai, arbre en pause) :
##   `monde.pret` n'arrive qu'APRÈS les travaux de fond (crypte, grotte, ennemis, intérieurs, villageois différés) — corrige le biais 1
##   du banc (brouillons/D_banc_reference.md : mesures prises pendant la construction de la grotte et des ennemis).
## - releve() : une ligne de grandeurs (Performance + compteurs du monde) ; csv_entete()/csv_ligne().
## - pente() : régression linéaire (pente par minute) pour les critères.

const SCENE_MONDE := "res://scenes/foret_test.tscn"
const BUTIN := preload("res://scripts/butin.gd")

## Compteur d'erreurs branché sur le journal du moteur. Appelé depuis N'IMPORTE QUEL fil : tout passe sous verrou, jamais de print ici.
class CompteurErreurs extends Logger:
	var verrou := Mutex.new()
	var script_err := 0
	var moteur_err := 0
	var avert := 0
	var shader_err := 0
	var derniers: Array = []          # [ms, type, texte, étiquette]
	var premiers: Array = []          # les 20 premiers messages distincts (pour le rapport)
	var _vus := {}
	var etiquette := ""               # action du bot en cours (posée par l'outil)
	# sous-chaînes ignorées (bruit connu, documenté) ; par défaut : l'addon EOS, .gitignore donc absent des worktrees (voir erreurs_moteur_connues.txt)
	var ignorer: Array[String] = ["epic-online-services-godot"]

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String, _editeur: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		var txt := "%s (%s:%d %s)" % [raison if raison != "" else code, fichier.get_file(), ligne, fonction]
		for s in ignorer:
			if txt.contains(s):
				return
		verrou.lock()
		match type:
			ERROR_TYPE_SCRIPT: script_err += 1
			ERROR_TYPE_WARNING: avert += 1
			ERROR_TYPE_SHADER: shader_err += 1
			_: moteur_err += 1
		var nom: String = ["ERROR", "WARNING", "SCRIPT", "SHADER"][clampi(type, 0, 3)]
		derniers.append([Time.get_ticks_msec(), nom, txt, etiquette])
		if derniers.size() > 40:
			derniers.pop_front()
		var cle := nom + txt
		if not _vus.has(cle):
			_vus[cle] = 0
			if premiers.size() < 30:
				premiers.append([nom, txt, etiquette])
		_vus[cle] += 1
		verrou.unlock()

	func _log_message(_message: String, _erreur: bool) -> void:
		pass

	func total() -> int:
		return script_err + moteur_err + shader_err

	func resume() -> String:
		verrou.lock()
		var s := "SCRIPT %d  ERROR %d  SHADER %d  WARNING %d" % [script_err, moteur_err, shader_err, avert]
		verrou.unlock()
		return s

	## Les messages distincts les plus fréquents (texte, nombre, étiquette de la 1re occurrence).
	func distincts(n := 15) -> Array:
		verrou.lock()
		var l: Array = []
		for k in _vus:
			l.append([_vus[k], k])
		verrou.unlock()
		l.sort_custom(func(a, b): return a[0] > b[0])
		return l.slice(0, n)

## Lecture d'un argument utilisateur « --nom=valeur » (« --nom » seul = "1").
static func arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + nom:
			return "1"
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

static func images(arbre: SceneTree, n: int) -> void:
	for k in n:
		await arbre.process_frame

## Achève (coup de 99999, vrai chemin de la mort) les ennemis vivants du registre `m.draugrs` dont l'identifiant commence par
## `prefixe` ; `images_n` images d'attente toutes les `tous_les` morts. Renvoie le nombre de tués.
## Lot E1 (audit 2026-12-04) : le registre CHANGE pendant les attentes (lot D : un ennemi libéré — plafond de ragdolls de Butin,
## cadavre retiré — en sort ; la faune retire ses entrées) : l'identifiant d'une liste prise avant n'y est plus forcément.
## Avant : `m.draugrs[id]` → SCRIPT ERROR « Invalid access to property or key 'lt_v127_2' » (session_longue_solo.gd:421, 8 h 521dc198).
static func achever_ennemis(arbre: SceneTree, m: Node, j: Node3D, prefixe: String, images_n := 2, tous_les := 1) -> int:
	var tues := 0
	for id in m.draugrs.keys():
		var e = m.draugrs.get(id)     # null : sorti du registre pendant une attente précédente (libéré), plus rien à achever
		if String(id).begins_with(prefixe) and is_instance_valid(e) and e.has_method("vivant") and e.vivant() and e.has_method("recevoir_coup"):
			e.recevoir_coup(99999.0, j.global_position, true, {})
			tues += 1
			if tues % tous_les == 0:
				await images(arbre, images_n)
	return tues

static func secondes(arbre: SceneTree, s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(s * 1000.0):
		await arbre.process_frame

## `s` secondes de TEMPS PHYSIQUE (ticks de physique) : sur une machine chargée la physique prend du retard sur l'horloge
## (pas par image plafonnés), et les durées de vie du jeu (_t += dt dans _physics_process) suivent ce temps-là.
static func secondes_physiques(arbre: SceneTree, s: float) -> void:
	var n := int(ceil(s * Engine.physics_ticks_per_second))
	for i in n:
		await arbre.physics_frame

## Construit le monde comme l'écran de chargement du jeu ; renvoie le monde (ou null après `delai_s`).
## Attend ensuite les fils de fond qui pourraient rester (grotte_acces.fonds_prets, tertre._donjon_pret, village.prets).
static func construire_monde(arbre: SceneTree, delai_s := 420.0) -> Node3D:
	var t0 := Time.get_ticks_msec()
	Jeu.chargement_etale = true
	arbre.paused = true
	var m: Node3D = (load(SCENE_MONDE) as PackedScene).instantiate()
	arbre.root.add_child(m)
	arbre.current_scene = m
	while not m.pret and Time.get_ticks_msec() - t0 < delai_s * 1000.0:
		await arbre.process_frame
	arbre.paused = false
	Jeu.chargement_etale = false
	if not m.pret:
		print("LT ECHEC monde non prêt après %.0f s" % delai_s)
		return null
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < delai_s * 1000.0:
		var ok := true
		if m.tertre != null and not m.tertre._donjon_pret():
			ok = false
		if m.grotte_acces != null and m.grotte_acces.has_method("fonds_prets") and not m.grotte_acces.fonds_prets():
			ok = false
		if m.get("village") != null and m.village.get("prets") != true:
			ok = false
		if ok:
			break
		await arbre.process_frame
	print("LT monde prêt en %.1f s (fonds finis +%.1f s)" % [(t1 - t0) / 1000.0, (Time.get_ticks_msec() - t1) / 1000.0])
	return m

## Nombre de nœuds de l'arbre par catégorie (un seul parcours ; ~20 k nœuds : quelques ms, à n'appeler qu'aux relevés).
static func compter_arbre(racine: Node) -> Dictionary:
	var c := {"projectiles": 0, "particules": 0, "sons3d": 0, "lumieres": 0, "rigides": 0, "os_physiques": 0, "decals": 0}
	var pile: Array[Node] = [racine]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is GPUParticles3D or n is CPUParticles3D:
			c["particules"] += 1
		elif n is AudioStreamPlayer3D:
			c["sons3d"] += 1
		elif n is OmniLight3D or n is SpotLight3D:
			c["lumieres"] += 1
		elif n is RigidBody3D:
			c["rigides"] += 1
		elif n is PhysicalBone3D:
			c["os_physiques"] += 1
		elif n is Decal:
			c["decals"] += 1
		var sc: Script = n.get_script()
		if sc != null:
			var f := sc.resource_path.get_file()
			if f == "projectile.gd" or f == "projectile_sort.gd":
				c["projectiles"] += 1
		for e in n.get_children():
			pile.append(e)
	return c

## Ennemis vivants / morts encore en scène (registre monde.draugrs).
static func ennemis(m: Node, prefixe := "") -> Vector2i:   # prefixe "lt_" = seulement ceux créés par l'outil
	var viv := 0
	var morts := 0
	for id in m.draugrs:
		if prefixe != "" and not String(id).begins_with(prefixe):
			continue
		var e = m.draugrs[id]
		if not is_instance_valid(e) or not (e is Node) or (e as Node).is_queued_for_deletion():
			continue
		if e.has_method("vivant") and e.vivant():
			viv += 1
		else:
			morts += 1
	return Vector2i(viv, morts)

# Orphelins : le jeu en garde HORS de l'arbre par conception (≈ 450 au repos après chargement : pools, paresseux, gabarits).
# Le critère est donc l'absence de HAUSSE par rapport à une référence prise après stabilisation : n ≤ réf + max(5, 1 %).
static func orphelins_ok(n: int, ref: int) -> bool:
	return n <= ref + maxi(5, ref / 100)

const COLONNES := ["t_s", "fps", "process_ms", "physique_ms", "dt_max_ms", "images_250ms", "objets", "noeuds", "orphelins", "ressources",
	"mem_statique_mo", "mem_statique_max_mo", "video_mo", "texture_mo", "appels", "primitives", "physique_actifs",
	"ennemis_vivants", "ennemis_morts", "registre_draugrs", "cadavres_suivis", "corps_butin", "projectiles", "armes_plantees", "flaques",
	"particules", "sons3d", "lumieres", "rigides", "os_physiques", "decals", "objets_vivants", "materiaux_palette",
	"err_script", "err_moteur", "err_shader", "avertissements", "time_scale", "pause", "en_dialogue", "mort", "lieu", "action"]

static func csv_entete() -> String:
	return ",".join(COLONNES)

## Relevé complet. `extra` complète/écrase (fps moyen de la minute, dt max, lieu, action…).
static func releve(arbre: SceneTree, m: Node, err: CompteurErreurs, extra := {}) -> Dictionary:
	var P := Performance
	var r := {}
	r["fps"] = P.get_monitor(P.TIME_FPS)
	r["process_ms"] = P.get_monitor(P.TIME_PROCESS) * 1000.0
	r["physique_ms"] = P.get_monitor(P.TIME_PHYSICS_PROCESS) * 1000.0
	r["objets"] = int(P.get_monitor(P.OBJECT_COUNT))
	r["noeuds"] = int(P.get_monitor(P.OBJECT_NODE_COUNT))
	r["orphelins"] = int(P.get_monitor(P.OBJECT_ORPHAN_NODE_COUNT))
	r["ressources"] = int(P.get_monitor(P.OBJECT_RESOURCE_COUNT))
	r["mem_statique_mo"] = P.get_monitor(P.MEMORY_STATIC) / 1048576.0          # 0 dans un exe « release » (constat D-3)
	r["mem_statique_max_mo"] = P.get_monitor(P.MEMORY_STATIC_MAX) / 1048576.0
	r["video_mo"] = P.get_monitor(P.RENDER_VIDEO_MEM_USED) / 1048576.0          # 0 en --headless
	r["texture_mo"] = P.get_monitor(P.RENDER_TEXTURE_MEM_USED) / 1048576.0
	r["appels"] = int(P.get_monitor(P.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	r["primitives"] = int(P.get_monitor(P.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	r["physique_actifs"] = int(P.get_monitor(P.PHYSICS_3D_ACTIVE_OBJECTS))
	if m != null and is_instance_valid(m):
		var en := ennemis(m)
		r["ennemis_vivants"] = en.x
		r["ennemis_morts"] = en.y
		r["registre_draugrs"] = (m.draugrs as Dictionary).size()
		r["cadavres_suivis"] = BUTIN.nb_cadavres_suivis()
		r["corps_butin"] = arbre.get_nodes_in_group("corps_butin").size()
		r["armes_plantees"] = arbre.get_nodes_in_group("armes_plantees").size()
		r["flaques"] = arbre.get_nodes_in_group("flaques").size()
		r["objets_vivants"] = arbre.get_nodes_in_group("objets_vivants").size()
		r["materiaux_palette"] = Palette.nb_materiaux()      # lot D : Palette.materiaux remplacé par un registre faible (lot J, journaux bornés)
		r.merge(compter_arbre(arbre.root), true)
		var j = m.get("joueur")
		if j != null and is_instance_valid(j):
			r["en_dialogue"] = int(bool(j.en_dialogue))
			r["mort"] = int(bool(j.mort))
	if err != null:
		err.verrou.lock()
		r["err_script"] = err.script_err
		r["err_moteur"] = err.moteur_err
		r["err_shader"] = err.shader_err
		r["avertissements"] = err.avert
		err.verrou.unlock()
	r["time_scale"] = Engine.time_scale
	r["pause"] = int(arbre.paused)
	r.merge(extra, true)
	return r

static func csv_ligne(r: Dictionary) -> String:
	var l := PackedStringArray()
	for c in COLONNES:
		var v = r.get(c, "")
		if v is float:
			l.append("%.2f" % v)
		else:
			l.append(str(v).replace(",", ";"))
	return ",".join(l)

## Pente (unités par minute) de la régression linéaire de ys sur ts (secondes).
static func pente(ts: Array, ys: Array) -> float:
	var n := mini(ts.size(), ys.size())
	if n < 2:
		return 0.0
	var mx := 0.0
	var my := 0.0
	for i in n:
		mx += float(ts[i])
		my += float(ys[i])
	mx /= n
	my /= n
	var num := 0.0
	var den := 0.0
	for i in n:
		num += (float(ts[i]) - mx) * (float(ys[i]) - my)
		den += (float(ts[i]) - mx) * (float(ts[i]) - mx)
	return 0.0 if den == 0.0 else num / den * 60.0

## Écrit le PID du processus (le lanceur .sh relève la RAM du processus Windows avec tasklist : MEMORY_STATIC = 0 dans un exe release).
static func ecrire_pid(chemin: String) -> void:
	if chemin == "":
		return
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f != null:
		f.store_line(str(OS.get_process_id()))
		f.close()

# ------------------------------------------------------------------------------------------------ inventaire (lot E4)
## Clé d'inventaire d'un nœud : « Classe » ou « Classe:script.gd » (le script dit QUI l'a créé, la classe CE qu'il est).
static func cle_noeud(n: Node) -> String:
	var sc: Script = n.get_script()
	if sc != null and sc.resource_path != "":
		return "%s:%s" % [n.get_class(), sc.resource_path.get_file()]
	return n.get_class()

## Inventaire des nœuds de l'arbre (préfixe « A ») et des orphelins (préfixe « O », Node.get_orphan_node_ids : nœuds hors de l'arbre
## encore vivants) par clé ; « O^ » compte les RACINES d'orphelins (un orphelin sans parent : c'est lui que quelqu'un garde).
static func inventaire(arbre: SceneTree) -> Dictionary:
	var inv := {}
	var pile: Array[Node] = [arbre.root]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		var k := "A " + cle_noeud(n)
		inv[k] = int(inv.get(k, 0)) + 1
		for e in n.get_children(true):
			pile.append(e)
	for id in Node.get_orphan_node_ids():
		var o := instance_from_id(id) as Node
		if o == null:
			continue
		var k := "O " + cle_noeud(o)
		inv[k] = int(inv.get(k, 0)) + 1
		if o.get_parent() == null:
			var kr := "O^ %s [%s]" % [cle_noeud(o), String(o.name).left(24)]
			inv[kr] = int(inv.get(kr, 0)) + 1
	return inv

## Écarts d'inventaire b - a, les `n` plus forts en valeur absolue (lignes « LT INV <écart> <clé> (a → b) »).
static func inventaire_ecarts(a: Dictionary, b: Dictionary, n := 40, prefixe := "LT INV") -> Array:
	var ecarts: Array = []
	var cles := a.duplicate()
	cles.merge(b)
	for k in cles:
		var d := int(b.get(k, 0)) - int(a.get(k, 0))
		if d != 0:
			ecarts.append([d, k])
	ecarts.sort_custom(func(x, y): return absi(x[0]) > absi(y[0]))
	for i in mini(n, ecarts.size()):
		print("%s %+d %s (%d → %d)" % [prefixe, ecarts[i][0], ecarts[i][1], int(a.get(ecarts[i][1], 0)), int(b.get(ecarts[i][1], 0))])
	return ecarts

# ------------------------------------------------------------------------------------------------ conteneurs (lot M)
## Lot M (NEW-M1, croissance de MEMORY_STATIC sans hausse du nombre d'objets) : poids des CONTENEURS GDScript (Array, Dictionary,
## Packed*Array, String) — ce que Performance.OBJECT_COUNT ne voit pas. Deux familles :
##  « S <script>.<var> » : les `static var` de tous les scripts de res://scripts (lus par Script.get) ;
##  « I <script>.<var> » : les membres des nœuds de l'arbre (somme sur tous les nœuds portant ce script ; « #n » = nombre de nœuds) ;
##  « I O:<script>.<var> » : idem pour les nœuds hors de l'arbre encore vivants (sous-arbres des racines de Node.get_orphan_node_ids).
## Poids = nombre d'éléments en profondeur (4 niveaux ; une chaîne compte longueur/16, un Packed*Array son size()) : un indice de
## croissance, pas des octets.

static func _poids(v: Variant, prof := 0) -> int:
	match typeof(v):
		TYPE_ARRAY:
			var a: Array = v
			var s := a.size()
			if prof < 4:
				for e in a:
					s += _poids(e, prof + 1)
			return s
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var s := d.size()
			if prof < 4:
				for k in d:
					s += _poids(k, prof + 1) + _poids(d[k], prof + 1)
			return s
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v).length() / 16
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, \
		TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			return v.size()
	return 0

static func _lister_statiques(dossier: String, liste: Array) -> void:
	var re := RegEx.create_from_string("(?m)^static var ([A-Za-z_][A-Za-z0-9_]*)")
	for f in DirAccess.get_files_at(dossier):
		if not f.ends_with(".gd"):
			continue
		var chemin := dossier.path_join(f)
		var txt := FileAccess.get_file_as_string(chemin)
		var noms := re.search_all(txt)
		if noms.is_empty():
			continue
		var sc := load(chemin) as Script
		if sc == null:
			continue
		for r in noms:
			liste.append([sc, r.get_string(1)])
	for d in DirAccess.get_directories_at(dossier):
		_lister_statiques(dossier.path_join(d), liste)

## `statiques` : liste [[Script, nom]] gardée par l'appelant (remplie au 1er appel ; pas de static var ici).
static func conteneurs(arbre: SceneTree, statiques: Array) -> Dictionary:
	if statiques.is_empty():
		_lister_statiques("res://scripts", statiques)
	var c := {}
	for e in statiques:
		var p := _poids((e[0] as Script).get(e[1]))
		if p > 0:
			c["S %s.%s" % [(e[0] as Script).resource_path.get_file(), e[1]]] = p
	var pile: Array[Node] = [arbre.root]
	for id in Node.get_orphan_node_ids():      # racines des sous-arbres hors de l'arbre (gabarits, contenu de lieu retiré…) : préfixe « O: »
		var o := instance_from_id(id) as Node
		if o != null and o.get_parent() == null:
			pile.append(o)
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		var hors := not n.is_inside_tree()
		for e in n.get_children(true):
			pile.append(e)
		for mk in n.get_meta_list():      # (lot M2) métadonnées des nœuds : « M <classe ou script>.<méta> »
			var pm := _poids(n.get_meta(mk))
			if pm > 0:
				var km := "M %s%s.%s" % ["O:" if hors else "", _nom_court(n), mk]
				c[km] = int(c.get(km, 0)) + pm
		var sc: Script = n.get_script()
		if sc == null:
			continue
		var f := ("O:" if hors else "") + sc.resource_path.get_file()
		c["#n " + f] = int(c.get("#n " + f, 0)) + 1
		for pr in sc.get_script_property_list():
			if not (pr["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			var t: int = pr["type"]
			if t != TYPE_ARRAY and t != TYPE_DICTIONARY and t != TYPE_STRING and t < TYPE_PACKED_BYTE_ARRAY and t != TYPE_NIL and t != TYPE_OBJECT:
				continue
			var v: Variant = n.get(pr["name"])
			if t == TYPE_OBJECT or (t == TYPE_NIL and typeof(v) == TYPE_OBJECT):
				_poids_refcounted(v, f + "." + String(pr["name"]), c)   # (lot M2) un niveau dans les RefCounted tenus par un nœud
				continue
			var p := _poids(v)
			if p > 0:
				var k := "I %s.%s" % [f, pr["name"]]
				c[k] = int(c.get(k, 0)) + p
	return c

## (lot M2) Conteneurs des membres d'un RefCounted scripté tenu par un nœud (SurfaceCorps, états d'IA…) : « R <nœud>.<membre>:<var> ».
static func _poids_refcounted(v: Variant, prefixe: String, c: Dictionary) -> void:
	if not is_instance_valid(v) or not (v is RefCounted):
		return
	var sc: Script = (v as Object).get_script()
	if sc == null:
		return
	for pr in sc.get_script_property_list():
		if not (pr["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var p := _poids((v as Object).get(pr["name"]))
		if p > 0:
			var k := "R %s:%s" % [prefixe, pr["name"]]
			c[k] = int(c.get(k, 0)) + p

static func _nom_court(n: Node) -> String:
	var sc: Script = n.get_script()
	return sc.resource_path.get_file() if sc != null else n.get_class()
