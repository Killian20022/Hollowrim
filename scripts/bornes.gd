class_name Bornes
## Bornes des journaux et registres qui grossiraient sans fin pendant une longue partie (audit technique, lot J : HR-053, HR-054,
## HR-055, HR-101). Deux formes :
## - journal en anneau : `noter(journal, entree, maxi)` garde les `maxi` entrées les plus récentes (les tests lisent la fin) ;
## - registre indexé par id d'instance : purge des objets libérés, amortie (`seuil_suivant` : on ne repurge qu'après doublement).

## Taille minimale d'un registre avant la première purge (en dessous, purger coûterait plus que garder).
const SEUIL_MIN := 256

## Ajoute `entree` au journal et retire la plus ancienne au-delà de `maxi`.
static func noter(journal: Array, entree: Variant, maxi: int) -> void:
	journal.append(entree)
	while journal.size() > maxi:
		journal.pop_front()

## Retire les clés (ids d'instance) dont l'objet n'existe plus. Renvoie le nombre de clés retirées.
static func purger_ids(d: Dictionary) -> int:
	var morts: Array = []
	for k: Variant in d:
		if not (k is int) or not is_instance_id_valid(k):
			morts.append(k)
	for k: Variant in morts:
		d.erase(k)
	return morts.size()

## Retire les entrées dont la valeur est un objet libéré (registres id réseau -> nœud). Renvoie le nombre retiré.
static func purger_valeurs(d: Dictionary) -> int:
	var morts: Array = []
	for k: Variant in d:
		var v: Variant = d[k]
		if typeof(v) == TYPE_OBJECT and not is_instance_valid(v):
			morts.append(k)
	for k: Variant in morts:
		d.erase(k)
	return morts.size()

## Prochain seuil de purge après une purge qui a laissé `taille` entrées vivantes (coût amorti constant par ajout).
static func seuil_suivant(taille: int, mini := SEUIL_MIN) -> int:
	return maxi(mini, taille * 2)
