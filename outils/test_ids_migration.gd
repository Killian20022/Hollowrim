extends SceneTree
## Étape 2 de l'agrandissement (P-2) : identifiants de données (scripts/ids_monde.gd) et migration de « draugrs_morts »
## (Migration.normaliser_morts). Fonctions pures, sans monde ni fenêtre (quelques secondes).
##   godot --headless --path . --script res://outils/test_ids_migration.gd
## Vérifie :
##   - format des identifiants de lieu / de morceau (aucune borne : morceaux négatifs et lointains) ;
##   - alias suivis en chaîne, sans boucle infinie ; table d'alias du jeu vide (aucun identifiant n'a changé à l'étape 2) ;
##   - migration d'une VRAIE sauvegarde v1 (outils/donnees_test/sauvegarde_v1_reelle.json) : mêmes morts, même ordre, identiques ;
##   - migration d'une v2 : doublons retirés, alias appliqués (table d'essai), éléments non texte laissés, idempotente ;
##   - valeur qui n'est pas un tableau : laissée telle quelle (Sauvegardes.valider_partie en juge) ; aller-retour JSON.

const V1_REELLE := "res://outils/donnees_test/sauvegarde_v1_reelle.json"

var _echecs := 0
var _n := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(ok: bool, msg: String) -> void:
	_n += 1
	print(("OK    " if ok else "ECHEC ") + msg)
	if not ok:
		_echecs += 1

func _tester() -> void:
	# --- identifiants
	_verif(IdsMonde.ident("grotte", 3) == "grotte:3" and IdsMonde.ident("crypte", "g4_mage") == "crypte:g4_mage", "ident(lieu, local)")
	_verif(IdsMonde.ident_morceau(Vector2i(-2, 7), 0) == "m-2_7:0" and IdsMonde.ident_morceau(EtendueMonde.cle_morceau(5000.0, -9000.0), 12) == "m83_-150:12",
		"ident_morceau : morceaux négatifs et lointains (%s)" % IdsMonde.ident_morceau(EtendueMonde.cle_morceau(5000.0, -9000.0), 12))
	_verif(IdsMonde.lieu_de("grotte:3") == "grotte" and IdsMonde.lieu_de("m-2_7:0") == "m-2_7" and IdsMonde.lieu_de("bandit_4") == "", "lieu_de")
	var table := {"sbire_4": "cercle:4", "vieux": "sbire_4", "a": "b", "b": "a"}
	_verif(IdsMonde.alias("sbire_4", table) == "cercle:4" and IdsMonde.alias("vieux", table) == "cercle:4" and IdsMonde.alias("inconnu", table) == "inconnu",
		"alias : direct, en chaîne, inconnu inchangé")
	var boucle := IdsMonde.alias("a", table)
	_verif(boucle == "a" or boucle == "b", "alias : une boucle a <-> b s'arrête (%s)" % boucle)
	_verif(IdsMonde.ALIAS_ENNEMIS.is_empty(), "table d'alias du jeu vide : aucun identifiant d'ennemi n'a changé à l'étape 2")

	# --- vraie sauvegarde v1
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(V1_REELLE))
	_verif(lu is Dictionary and (lu as Dictionary).get("draugrs_morts") is Array, "sauvegarde v1 réelle lue")
	if lu is Dictionary:
		var v1: Dictionary = lu
		var avant: Array = (v1["draugrs_morts"] as Array).duplicate()
		var mg := Migration.migrer(v1)
		_verif(mg.get("draugrs_morts") == avant, "v1 réelle migrée : mêmes morts, même ordre %s" % str(mg.get("draugrs_morts")))
		_verif(v1["draugrs_morts"] == avant, "migrer() ne touche pas l'original")
		for id in ["guerrier_0", "sbire_1", "sbire_2", "guerrier_3", "sbire_4"]:
			if not (mg["draugrs_morts"] as Array).has(id):
				_verif(false, "v1 réelle : %s (draugr du cercle, identifiant de donnée inchangé) reste mort" % id)

	# --- v2 synthétique
	var v2 := {"version": 2, "heure": 8.0, "draugrs_morts": ["bandit_4", "sbire_4", "bandit_4", 7, "vieux", "cr_niches_1"]}
	var n2 := Migration.normaliser_morts(v2.duplicate(true), table)
	_verif(n2["draugrs_morts"] == ["bandit_4", "cercle:4", 7, "cr_niches_1"], "v2 : doublons retirés, alias appliqués, non-texte gardé, ordre gardé %s" % str(n2["draugrs_morts"]))
	var n3 := Migration.normaliser_morts(n2.duplicate(true), table)
	_verif(n3 == n2, "normaliser_morts est idempotente")
	var propre := {"version": 2, "draugrs_morts": ["a1", "b2"]}
	var tableau_avant: Array = propre["draugrs_morts"]
	var np := Migration.normaliser_morts(propre)
	_verif(is_same(np["draugrs_morts"], tableau_avant), "liste déjà propre : rien n'est réécrit (même tableau)")
	_verif(Migration.migrer({"version": 2, "draugrs_morts": ["x", "x"]})["draugrs_morts"] == ["x"], "migrer() applique la normalisation aux v2")
	var futur := {"version": Migration.VERSION + 1, "draugrs_morts": ["x", "x"]}
	_verif(Migration.migrer(futur)["draugrs_morts"] == ["x", "x"], "version future : rendue telle quelle")
	for faux: Variant in [{}, "x", 3]:
		var d := {"version": 2, "draugrs_morts": faux}
		_verif(Migration.normaliser_morts(d.duplicate(true))["draugrs_morts"] == faux, "valeur non tableau laissée telle quelle (%s)" % type_string(typeof(faux)))
	var sans := Migration.normaliser_morts({"version": 2})
	_verif(not sans.has("draugrs_morts"), "clé absente : pas créée")
	# aller-retour JSON (comme un fichier)
	var rt: Variant = JSON.parse_string(JSON.stringify(n2))
	_verif(rt is Dictionary and Migration.normaliser_morts(rt, table)["draugrs_morts"] == [ "bandit_4", "cercle:4", 7.0, "cr_niches_1"], "aller-retour JSON stable (les nombres reviennent en flottants)")
	_verif(Sauvegardes.valider_partie(Migration.migrer({"version": 2, "draugrs_morts": ["a", "a"]})) == "", "partie migrée valide (Sauvegardes.valider_partie)")

	print("ECHECS : %d  (%d vérifications)" % [_echecs, _n])
	print("RESULTAT : ", "OK" if _echecs == 0 else "ECHEC")
	quit(0 if _echecs == 0 else 1)
