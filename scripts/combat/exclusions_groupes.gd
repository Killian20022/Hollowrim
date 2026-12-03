extends RefCounted
## Lot R (HR-031, audit 2026-12-03) : liste d'exclusion « RID de tous les CollisionObject3D d'un ou plusieurs groupes » mise en cache.
## Avant, chaque rayon (projectile, ligne de vue, sang, critters…) la reconstruisait : get_nodes_in_group + test de type + get_rid
## pour CHAQUE membre, soit O(rayons × ennemis du monde). Les ennemis vivants sont sur le calque 1 comme le décor ; un calque
## « acteurs » dédié aurait obligé à retoucher tous les masques qui les touchent aujourd'hui (lame, viseur, ragdolls, objets lancés,
## cassables…) : voir technical_audit/lots/LOT_R.md.
##
## Le contenu rendu est STRICTEMENT celui de l'ancienne boucle au moment de l'appel. Le cache d'une clé est jeté :
##  - quand un nœud membre d'un groupe suivi entre dans l'arbre ou en sort (SceneTree.node_added / node_removed : couvre la mort par
##    queue_free, les copies de la grotte, les morceaux de monde libérés, un nœud libéré et un autre ajouté dans la même image) ;
##  - quand le nombre de membres d'un groupe a changé depuis la construction (add_to_group / remove_from_group sur un nœud déjà dans
##    l'arbre, typiquement dans _ready, APRÈS node_added) ;
##  - par invalider() : bascule d'un nœud d'un groupe à l'autre sans changement de nombre (pnj_combat.gd).
## Le RID d'un CollisionObject3D est fixe pendant toute sa vie ; le type d'un objet ne change pas.
## Rien n'est retiré de la liste quand un membre meurt sans quitter l'arbre (collision_layer = 0) : c'était déjà le cas avant.
##
## Usage : `ExclusionsGroupes.ajouter(ex, get_tree(), "ennemis")` ajoute les RID à `ex` (clé "a|b" pour plusieurs groupes) ;
## `ExclusionsGroupes.rids(arbre, cle)` rend une COPIE (l'appelant peut la compléter). Fil principal uniquement.

const SUIVIS: Array[StringName] = [&"ennemis", &"cibles_combat"]

static var _arbre: SceneTree
## cle -> [Array[RID], PackedInt32Array (nombre de membres de chaque groupe à la construction), Array[StringName] groupes]
static var _caches := {}
## compteurs de diagnostic (sonde / test) : constructions et appels servis par le cache
static var reconstructions := 0
static var appels := 0

static func invalider() -> void:
	_caches.clear()

static func _sur_noeud(n: Node) -> void:
	if _caches.is_empty():
		return
	for g in SUIVIS:
		if n.is_in_group(g):
			_caches.clear()
			return

static func _brancher(arbre: SceneTree) -> void:
	if _arbre == arbre:
		return
	if _arbre != null and is_instance_valid(_arbre):
		if _arbre.node_added.is_connected(_sur_noeud):
			_arbre.node_added.disconnect(_sur_noeud)
		if _arbre.node_removed.is_connected(_sur_noeud):
			_arbre.node_removed.disconnect(_sur_noeud)
	_arbre = arbre
	_caches.clear()
	arbre.node_added.connect(_sur_noeud)
	arbre.node_removed.connect(_sur_noeud)

static func _liste(arbre: SceneTree, cle: String) -> Array[RID]:
	_brancher(arbre)
	appels += 1
	var c: Array = _caches.get(cle, [])
	if not c.is_empty():
		var nb: PackedInt32Array = c[1]
		var gs: Array = c[2]
		var ok := true
		for i in gs.size():
			if arbre.get_node_count_in_group(gs[i]) != nb[i]:
				ok = false
				break
		if ok:
			return c[0]
	reconstructions += 1
	var gs: Array[StringName] = []
	for s in cle.split("|"):
		gs.append(StringName(s))
		assert(SUIVIS.has(StringName(s)), "ExclusionsGroupes : groupe non suivi " + s)
	var ex: Array[RID] = []
	var nb := PackedInt32Array()
	for g in gs:
		nb.append(arbre.get_node_count_in_group(g))
		for e in arbre.get_nodes_in_group(g):
			if e is CollisionObject3D:
				ex.append((e as CollisionObject3D).get_rid())
	_caches[cle] = [ex, nb, gs]
	return ex

## Ajoute à `ex` les RID des CollisionObject3D des groupes de `cle` ("ennemis" ou "ennemis|cibles_combat").
static func ajouter(ex: Array, arbre: SceneTree, cle: String) -> void:
	ex.append_array(_liste(arbre, cle))

## Copie de la liste (à compléter librement par l'appelant).
static func rids(arbre: SceneTree, cle: String) -> Array[RID]:
	return _liste(arbre, cle).duplicate()
