extends SceneTree
## Étape 1 de l'agrandissement : CONTRAT DE COORDONNÉES (scripts/etendue_monde.gd). Sans monde ni fenêtre (quelques secondes).
##   godot --headless --path . --script res://outils/test_contrat_coordonnees.gd
## Vérifie :
##   1. EtendueMonde est cohérent (DEMI, PAS, NOEUDS, morceaux) et garde EXACTEMENT les valeurs du monde actuel (monde inchangé) ;
##   2. les constantes reprises ailleurs (monde.gd, joueur.gd, sol.gd, sol_v2.gd, rochers.gd, vegetation.gd, chemins.gd,
##      abords_tumulus.gd) sont celles d'EtendueMonde ; Lieux.LIEUX (carte) est d'accord avec les lieux d'EtendueMonde ;
##   3. les littéraux de bornes retirés à l'étape 1 n'existent plus dans les fichiers (le « grep = 0 » de la feuille de route) ;
##      à la base a0843e99, ce contrôle échoue (les littéraux y sont) ;
##   4. les valeurs par défaut des uniforms de shaders qui décrivent le terrain (ps1 carte_rect, carte_terrain rect) valent
##      celles d'EtendueMonde (le jeu les repose de toute façon : sol.gd, carte_monde.gd) ; le relief de la couche de neige lit
##      sa grille dans relief_grille (posé par CoucheNeige) et la taille de la texture, plus de 120 / 119 en dur ;
##   5. la grille des morceaux vaut pour toute coordonnée (aucune borne) et recouvre exactement les 4 × 4 morceaux du terrain.

var _echecs := 0
var _n := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(ok: bool, msg: String) -> void:
	_n += 1
	print(("OK    " if ok else "ECHEC ") + msg)
	if not ok:
		_echecs += 1

func _texte(chemin: String) -> String:
	return FileAccess.get_file_as_string(chemin) if FileAccess.file_exists(chemin) else ""

func _consts(chemin: String) -> Dictionary:
	var s: Variant = load(chemin)
	return (s as Script).get_script_constant_map() if s is Script else {}

## Nombres de la valeur par défaut d'un uniform (« uniform vecN nom = vecN(a, b, …); ») dans le code d'un shader.
func _defaut_uniform(code: String, nom: String) -> PackedFloat64Array:
	var re := RegEx.new()
	re.compile("uniform\\s+vec[234]\\s+" + nom + "\\s*=\\s*vec[234]\\(([^)]*)\\)")
	var m := re.search(code)
	var r := PackedFloat64Array()
	if m == null:
		return r
	for p in m.get_string(1).split(","):
		r.append(float(p.strip_edges()))
	return r

func _tester() -> void:
	# --- 1. cohérence et valeurs du monde actuel (inchangées par l'étape 1)
	_verif(EtendueMonde.DEMI * 2.0 == EtendueMonde.TAILLE and EtendueMonde.ORIGINE == -EtendueMonde.DEMI, "DEMI = TAILLE / 2, ORIGINE = -DEMI")
	_verif(EtendueMonde.PAS * EtendueMonde.CASES == EtendueMonde.TAILLE and EtendueMonde.NOEUDS == EtendueMonde.CASES + 1, "PAS × CASES = TAILLE, NOEUDS = CASES + 1")
	_verif(EtendueMonde.CASES % EtendueMonde.MORCEAU == 0 and EtendueMonde.COTE_MORCEAU == EtendueMonde.PAS * EtendueMonde.MORCEAU, "les morceaux pavent le maillage (CASES multiple de MORCEAU)")
	_verif(fmod(EtendueMonde.ORIGINE, EtendueMonde.COTE_MORCEAU) == 0.0, "le coin du terrain est sur la grille des morceaux")
	_verif(EtendueMonde.TAILLE == 240.0 and EtendueMonde.CASES == 120 and EtendueMonde.MORCEAU == 30, "monde actuel : 240 m, 120 cases, morceaux de 30 cases (valeurs d'avant l'étape 1)")
	_verif(EtendueMonde.LIMITE_JOUEUR == 108.0 and EtendueMonde.BORD_SAPINS == 116.0 and EtendueMonde.BORD_DECOR == 112.0 and EtendueMonde.BORD_GROS_ROCHERS == 118.0 and EtendueMonde.RAYON_POURTOUR == 100.0,
		"bords d'avant l'étape 1 : joueur 108, sapins 116, décor 112, sol v2 118, pourtour 100")
	_verif(EtendueMonde.CUVETTE == Vector2(70.0, 118.0) and EtendueMonde.CUVETTE_HAUTEUR == 24.0, "cuvette d'avant l'étape 1 : smoothstep(70, 118) × 24")
	_verif(EtendueMonde.CERCLE == Vector3(-38.0, 0.0, -34.0) and EtendueMonde.VILLAGE == Vector3(44.0, 0.0, 40.0) and EtendueMonde.TUMULUS == Vector3(-38.0, 0.0, -48.0)
		and EtendueMonde.TUMULUS_DISQUE == Vector2(-38.0, -54.5), "lieux d'avant l'étape 1 : cercle, village, tertre, butte")
	_verif(EtendueMonde.CERCLE_XZ == Vector2(EtendueMonde.CERCLE.x, EtendueMonde.CERCLE.z) and EtendueMonde.VILLAGE_XZ == Vector2(EtendueMonde.VILLAGE.x, EtendueMonde.VILLAGE.z) and EtendueMonde.TUMULUS_XZ == Vector2(EtendueMonde.TUMULUS.x, EtendueMonde.TUMULUS.z),
		"variantes XZ des lieux")

	# --- 2. constantes reprises ailleurs = EtendueMonde
	var mo := _consts("res://scripts/monde.gd")
	_verif(mo.get("TAILLE") == EtendueMonde.TAILLE and mo.get("CASES") == EtendueMonde.CASES and mo.get("MORCEAU") == EtendueMonde.MORCEAU, "monde.gd : TAILLE, CASES, MORCEAU")
	_verif(mo.get("CERCLE") == EtendueMonde.CERCLE and mo.get("VILLAGE") == EtendueMonde.VILLAGE and mo.get("TUMULUS") == EtendueMonde.TUMULUS and mo.get("TUMULUS_DISQUE") == EtendueMonde.TUMULUS_DISQUE,
		"monde.gd : CERCLE, VILLAGE, TUMULUS, TUMULUS_DISQUE")
	var ds: Array = mo.get("DRAUGRS_SURFACE", [])
	_verif(ds.size() == 5 and is_equal_approx(float(ds[0][1]), EtendueMonde.CERCLE.x + 2.6) and is_equal_approx(float(ds[0][2]), EtendueMonde.CERCLE.z + 1.2),
		"monde.gd : draugrs du cercle posés depuis CERCLE")
	_verif(_consts("res://scripts/joueur.gd").get("LIMITE") == EtendueMonde.LIMITE_JOUEUR, "joueur.gd : LIMITE = EtendueMonde.LIMITE_JOUEUR")
	var so := _consts("res://scripts/sol.gd")
	_verif(so.get("ORIGINE") == EtendueMonde.ORIGINE and int(so.get("TAILLE", 0)) == 960 and float(so.get("TAILLE", 0)) * float(so.get("TEXEL", 0.0)) == EtendueMonde.TAILLE,
		"sol.gd : carte de 960 texels de 0,25 m depuis ORIGINE (tout le terrain)")
	_verif(_consts("res://scripts/sol_v2.gd").get("MONDE") == Vector4(-119.5, -119.5, 119.5, 119.5), "sol_v2.gd : MONDE = ±119,5 m (valeur d'avant)")
	var ro := _consts("res://scripts/rochers.gd")
	_verif(ro.get("CENTRE_CERCLE") == EtendueMonde.CERCLE_XZ and ro.get("ELLIPSE_TUMULUS") == EtendueMonde.TUMULUS_DISQUE, "rochers.gd : cercle et butte")
	_verif(_consts("res://scripts/vegetation.gd").get("ELLIPSE_CENTRE") == EtendueMonde.TUMULUS_DISQUE, "vegetation.gd : centre de l'ellipse du tertre")
	_verif(_consts("res://scripts/chemins.gd").get("CONE_CIBLE") == EtendueMonde.CERCLE_XZ, "chemins.gd : cible du cône = cercle")
	_verif(_consts("res://scripts/abords_tumulus.gd").get("BUTTE") == EtendueMonde.TUMULUS_DISQUE, "abords_tumulus.gd : butte")
	var lieux := {}
	for l: Array in Lieux.LIEUX:
		lieux[String(l[0])] = Vector2(float(l[3]), float(l[4]))
	_verif(lieux.get("skarnholt") == EtendueMonde.VILLAGE_XZ and lieux.get("cercle") == EtendueMonde.CERCLE_XZ and lieux.get("tertre") == EtendueMonde.TUMULUS_XZ,
		"Lieux.LIEUX (carte, boussole) d'accord avec EtendueMonde : Skarnholt, cercle, tertre")

	# --- 3. littéraux retirés (fichier, texte interdit) : 0 occurrence
	var interdits := [
		["res://scripts/monde.gd", "240.0"], ["res://scripts/monde.gd", "Vector3(-38.0"], ["res://scripts/monde.gd", "Vector3(44.0"],
		["res://scripts/monde.gd", "Vector2(-38.0"], ["res://scripts/monde.gd", "smoothstep(70.0"],
		["res://scripts/joueur.gd", "108.0"],
		["res://scripts/vegetation.gd", "randf_range(-116.0"], ["res://scripts/vegetation.gd", "randf_range(-112.0"],
		["res://scripts/vegetation.gd", "x + 38.0"], ["res://scripts/vegetation.gd", "Vector2(-38.0"],
		["res://scripts/rochers.gd", "randf_range(-112.0"], ["res://scripts/rochers.gd", "Vector2(-38.0"],
		["res://scripts/sol.gd", "-120.0"], ["res://scripts/sol.gd", ":= 960"],
		["res://scripts/sol_v2.gd", "119.5,"], ["res://scripts/sol_v2.gd", "-118.0"], ["res://scripts/sol_v2.gd", "> 100.0"],
		["res://scripts/couche_neige.gd", "121"],
		["res://scripts/eau_village.gd", "120.0"],
		["res://scripts/menu/carte_monde.gd", "120.0"], ["res://scripts/menu/carte_monde.gd", ":= 121"], ["res://scripts/menu/carte_monde.gd", "Vector2(-38.0"],
		["res://scripts/chemins.gd", "Vector2(-38.0, -34.0)"],
		["res://scripts/abords_tumulus.gd", "Vector2(-38.0, -54.5)"],
		["res://scripts/banc_fps.gd", "Vector2(-38, -34)"],
		["res://shaders/ps1.gdshader", "ivec2(120)"], ["res://shaders/ps1.gdshader", "ivec2(119)"], ["res://shaders/ps1.gdshader", "p + 120.0"],
	]
	var restes: Array = []
	for it: Array in interdits:
		var t := _texte(String(it[0]))
		if t == "":
			restes.append("%s illisible" % it[0])
		elif t.contains(String(it[1])):
			restes.append("%s contient « %s »" % [String(it[0]).get_file(), it[1]])
	_verif(restes.is_empty(), "%d littéraux de bornes retirés (fichier, texte) : aucun ne reste%s" % [interdits.size(), "" if restes.is_empty() else " — " + ", ".join(restes)])

	# --- 4. shaders
	var ps1 := _texte("res://shaders/ps1.gdshader")
	var cr := _defaut_uniform(ps1, "carte_rect")
	_verif(cr.size() == 3 and cr[0] == EtendueMonde.ORIGINE and cr[1] == EtendueMonde.ORIGINE and absf(cr[2] - 1.0 / EtendueMonde.TAILLE) < 1e-9,
		"ps1.gdshader : défaut de carte_rect = (ORIGINE, ORIGINE, 1/TAILLE) %s" % str(cr))
	var ct := _defaut_uniform(_texte("res://shaders/carte_terrain.gdshader"), "rect")
	_verif(ct.size() == 4 and ct[0] == EtendueMonde.ORIGINE and ct[1] == EtendueMonde.ORIGINE and absf(ct[2] - 1.0 / EtendueMonde.TAILLE) < 1e-9 and ct[3] == EtendueMonde.DEMI,
		"carte_terrain.gdshader : défaut de rect = (ORIGINE, ORIGINE, 1/TAILLE, DEMI) %s" % str(ct))
	_verif(ps1.contains("uniform vec3 relief_grille") and ps1.contains("(p - relief_grille.xy) * relief_grille.z") and ps1.contains("textureSize(relief_hauteurs, 0)"),
		"ps1.gdshader : couche de neige lue sur relief_grille et la taille de la texture")
	_verif(_texte("res://scripts/couche_neige.gd").contains("\"relief_grille\""), "couche_neige.gd : pose relief_grille depuis EtendueMonde")

	# --- 5. grille des morceaux sans borne
	_verif(EtendueMonde.cle_morceau(0.0, 0.0) == Vector2i(0, 0) and EtendueMonde.cle_morceau(-0.001, 0.0) == Vector2i(-1, 0), "cle_morceau : 0 et juste sous 0")
	_verif(EtendueMonde.cle_morceau(EtendueMonde.ORIGINE, EtendueMonde.ORIGINE) == Vector2i(-2, -2) and EtendueMonde.cle_morceau(EtendueMonde.DEMI - 0.001, EtendueMonde.DEMI - 0.001) == Vector2i(1, 1),
		"cle_morceau : coins du terrain actuel -> (-2,-2) et (1,1)")
	_verif(EtendueMonde.cle_morceau(5000.5, -12345.0) == Vector2i(83, -206) and EtendueMonde.cle_morceau(1.0e6, -1.0e6) == Vector2i(16666, -16667),
		"cle_morceau : coordonnées lointaines (5 km, 1 000 km) sans borne")
	var loc := EtendueMonde.local_morceau(-12345.0, 77.7)
	_verif(loc.x >= 0.0 and loc.x < EtendueMonde.COTE_MORCEAU and loc.y >= 0.0 and loc.y < EtendueMonde.COTE_MORCEAU, "local_morceau dans [0, COTE_MORCEAU[ %s" % str(loc))
	var mc := EtendueMonde.morceaux_du_terrain()
	var ok_m := mc.size() == (EtendueMonde.CASES / EtendueMonde.MORCEAU) * (EtendueMonde.CASES / EtendueMonde.MORCEAU)
	for mj in range(0, EtendueMonde.CASES, EtendueMonde.MORCEAU):          # morceaux de monde._terrain : coin (ORIGINE + mi × PAS, ORIGINE + mj × PAS)
		for mi_ in range(0, EtendueMonde.CASES, EtendueMonde.MORCEAU):
			var coin := Vector2(EtendueMonde.ORIGINE + mi_ * EtendueMonde.PAS, EtendueMonde.ORIGINE + mj * EtendueMonde.PAS)
			var cle := EtendueMonde.cle_morceau(coin.x + 0.5, coin.y + 0.5)
			ok_m = ok_m and cle in mc and EtendueMonde.coin_morceau(cle) == coin
	_verif(ok_m, "les %d morceaux du terrain de monde._terrain tombent sur la grille (coin exact)" % mc.size())
	_verif(EtendueMonde.rect() == Rect2(-120.0, -120.0, 240.0, 240.0) and EtendueMonde.dans_terrain(120.0, -120.0) and not EtendueMonde.dans_terrain(120.01, 0.0), "rect() et dans_terrain()")

	print("ECHECS : %d  (%d vérifications)" % [_echecs, _n])
	print("RESULTAT : ", "OK" if _echecs == 0 else "ECHEC")
	quit(0 if _echecs == 0 else 1)
