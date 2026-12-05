extends RefCounted
## (Sans class_name : chargé par preload depuis Vie, pour ne pas dépendre du cache des classes globales d'un dossier non réimporté.)
## Lot corr V (NEW-V1, test_vie) : petit graphe de points de passage du village, lu dans DONNEES (data/vie/graphe_village.json).
## Avant, Vie._via rendait la ligne droite (ou la place, ou une chaîne fixe pont → escalier codée dans vie.gd) : des civils butaient
## sur un étal de la place, sur la façade d'une maison de la haute rue (dernier point de la chaîne DANS la maison h5), et depuis
## 621eb725 (pas de saut sous les yeux du joueur) ils restaient coincés pour toujours.
## Ici : nœuds (x, z) et arêtes dans la donnée ; les arêtes qui passent le pont et l'escalier sont déclarées (la sonde de capsule
## `chemin_libre` y voit les rampes et le tablier comme des obstacles), les autres ont été vérifiées par cette sonde.
## route(n, a, b) : entre dans le graphe par le nœud le plus proche joignable en ligne droite depuis a, en sort par le plus proche
## joignable vers b, A* (AStar3D) entre les deux, puis raccourcit le début et la fin quand la ligne droite passe.
## Monde extensible : un autre village = un autre fichier de nœuds ; aucune coordonnée dans le code.

const DONNEES := "res://data/vie/graphe_village.json"
const N_ACCES := 8          # nœuds les plus proches essayés pour entrer dans le graphe / en sortir (une sonde de capsule chacun)
const R_ACCES := 22.0       # m : au-delà, un nœud n'est pas candidat
const R_PROCHE := 6.0       # m : nœud le plus proche accepté même sans ligne droite libre
const DY_ACCES := 2.5       # m : écart de hauteur maximal entre un point et un nœud d'accès (pas d'accès d'un palier à l'autre)
const DETOUR_MAX := 2.5     # une route plus longue que DETOUR_MAX x la ligne droite + DETOUR_MARGE m est refusée ([])
const DETOUR_MARGE := 15.0

var _astar := AStar3D.new()
var _pos: Array[Vector3] = []
var noms: PackedStringArray = []

## Lit la donnée ; false si le fichier manque ou est illisible (Vie retombe alors sur l'ancien passage par la place).
func charger(monde: Node, chemin := DONNEES) -> bool:
	if not FileAccess.file_exists(chemin):
		return false
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if not (j is Dictionary) or not (j.get("noeuds") is Dictionary):
		return false
	var ids := {}
	for nom: String in j["noeuds"]:
		var v: Array = j["noeuds"][nom]
		var x := float(v[0])
		var z := float(v[1])
		var p := Vector3(x, float(monde.hauteur(x, z)), z)
		ids[nom] = _pos.size()
		_astar.add_point(_pos.size(), p)
		_pos.append(p)
		noms.append(nom)
	for a: Array in (j.get("aretes", []) as Array) + (j.get("sans_sonde", []) as Array):
		if ids.has(a[0]) and ids.has(a[1]):
			_astar.connect_points(ids[a[0]], ids[a[1]])
	return not _pos.is_empty()

func taille() -> int:
	return _pos.size()

func position(nom: String) -> Vector3:
	var i := noms.find(nom)
	return _pos[i] if i >= 0 else Vector3.INF

## Points de passage de a vers b pour le corps `n` (qui fournit chemin_libre). [] si a et b ne touchent pas le graphe.
## `borne` : refuse un détour démesuré (trajet planifié, départ dans un bâtiment ouvert à deux pas de sa porte).
func route(n: Node, a: Vector3, b: Vector3, borne := true) -> Array:
	return _route(n, a, b, borne, true)

## Détour pour un civil coincé : sans limite de longueur ni raccourci (la ligne droite qui l'a coincé n'est pas retentée).
func detour(n: Node, a: Vector3, b: Vector3) -> Array:
	return _route(n, a, b, false, false)

func _route(n: Node, a: Vector3, b: Vector3, borne: bool, raccourcis: bool) -> Array:
	var ib := _acces(n, b)
	# détour : si le point qui l'a coincé est lui-même un nœud, il n'est pas repris comme entrée (même ligne droite, même blocage)
	var exclu := ib if not raccourcis and ib >= 0 and Vector2(_pos[ib].x - b.x, _pos[ib].z - b.z).length() < 0.5 else -1
	var ia := _acces(n, a, exclu)
	if ia < 0 or ib < 0:
		return []
	var r: Array = []
	for id in _astar.get_id_path(ia, ib):
		r.append(_pos[id])
	if r.is_empty():
		return []
	# raccourcis : le premier nœud est sauté si la ligne droite mène déjà au suivant, idem pour le dernier (une sonde de chaque côté)
	if raccourcis and r.size() >= 2 and n.chemin_libre(a, r[1]):
		r.pop_front()
	if raccourcis and r.size() >= 2 and n.chemin_libre(r[r.size() - 2], b):
		r.pop_back()
	# détour absurde (départ dans un bâtiment ouvert, à 3 m de sa porte : le graphe ferait le tour de la place) : refusé si `borne`
	var l := 0.0
	var prec := a
	for q: Vector3 in r:
		l += prec.distance_to(q)
		prec = q
	l += prec.distance_to(b)
	if borne and l > DETOUR_MAX * a.distance_to(b) + DETOUR_MARGE:
		return []
	return r

## Nœud d'accès de p : le plus proche (plan horizontal, même étage à DY_ACCES près) joignable en ligne droite parmi les N_ACCES
## plus proches ; à défaut le plus proche s'il est à moins de R_PROCHE (poste collé à un étal : le pilote fait les derniers mètres) ;
## -1 sinon (Vie garde alors l'ancien comportement : la place si elle est joignable, sinon la ligne droite).
func _acces(n: Node, p: Vector3, exclu := -1) -> int:
	var cands: Array = []
	for i in _pos.size():
		if i == exclu:
			continue
		var q := _pos[i]
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < R_ACCES and absf(q.y - p.y) < DY_ACCES:
			cands.append([d, i])
	if cands.is_empty():
		return -1
	cands.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0])
	for k in mini(N_ACCES, cands.size()):
		if n.chemin_libre(p, _pos[cands[k][1]]):
			return cands[k][1]
	return cands[0][1] if cands[0][0] < R_PROCHE else -1
