class_name Sauvegardes
extends RefCounted
## Emplacements de sauvegarde : 3 emplacements manuels (1 à 3) + 1 automatique (0).
##   - emplacement 1 = le fichier d'avant les emplacements (user://sauvegarde.json) : les parties existantes n'ont rien à migrer ;
##   - emplacements 2 et 3 : sauvegarde_2.json, sauvegarde_3.json ; automatique : sauvegarde_auto.json (même dossier) ;
##   - tests et captures (arguments utilisateur, --script, sans fenêtre) : mêmes noms sur le fichier de TEST de la copie du projet.
## L'écriture est sûre (`ecrire`) : fichier temporaire unique, relu et vérifié, version précédente gardée en .bak/.bak2, puis
## renommage ; `reparer` / `lire_partie` récupèrent un temporaire complet ou un .bak après une coupure (audit lot S).
## Le format du contenu (JSON versionné, Migration) n'a pas changé : les anciennes sauvegardes se lisent telles quelles.
## `actif` : l'emplacement de la partie en cours (celui que lisent Monde.charger et Monde.fichier_sauvegarde, et où écrivent
## F5, la fermeture du jeu et « Retour au titre »). L'écran titre le règle sur la sauvegarde la plus récente.

const AUTO := 0
const NB_MANUELS := 3
const SAUVEGARDE_REELLE := "user://sauvegarde.json"

static var actif := 1

## Fichier de TEST de cette copie du projet : un par worktree, pour que deux tests lancés ensemble ne s'écrasent pas.
static func fichier_test() -> String:
	return "user://sauvegarde_test_%08x.json" % (hash(ProjectSettings.globalize_path("res://")) & 0xffffffff)

## Fichier de l'emplacement 1 (celui d'avant les emplacements).
static func fichier_base() -> String:
	var args := OS.get_cmdline_args()
	if OS.get_cmdline_user_args().size() > 0 or "--script" in args or "-s" in args or DisplayServer.get_name() == "headless":
		return fichier_test()
	return SAUVEGARDE_REELLE

## Fichier d'un emplacement (0 = automatique, 1 à 3 = manuels).
static func fichier(emplacement: int) -> String:
	var base := fichier_base()
	match emplacement:
		1:
			return base
		AUTO:
			return base.get_basename() + "_auto.json"
	return base.get_basename() + "_%d.json" % emplacement

static func nom(emplacement: int) -> String:
	return "Sauvegarde automatique" if emplacement == AUTO else "Emplacement %d" % emplacement

## Les quatre emplacements, dans l'ordre d'affichage : automatique d'abord, puis 1 à 3.
static func tous() -> Array:
	return [AUTO, 1, 2, 3]

static func valide(emplacement: int) -> bool:
	return partie_valide(fichier(emplacement))

## Emplacement lisible le plus récemment écrit (date du fichier) ; -1 s'il n'y en a aucun. Égalité : le manuel l'emporte.
static func plus_recent() -> int:
	var meilleur := -1
	var t_max := -1
	for e: int in [1, 2, 3, AUTO]:
		if not valide(e):
			continue
		var t := int(FileAccess.get_modified_time(fichier(e)))
		if t > t_max:
			t_max = t
			meilleur = e
	return meilleur

## Premier emplacement manuel sans partie valide (nouvelle partie, F5 depuis l'automatique) ; -1 si les trois sont pris.
static func premier_libre() -> int:
	for e in range(1, NB_MANUELS + 1):
		if not valide(e):
			return e
	return -1

## Emplacement où F5 écrit : celui de la partie en cours s'il est manuel, sinon le premier libre, sinon le 1.
static func emplacement_rapide() -> int:
	if actif >= 1:
		return actif
	var libre := premier_libre()
	return libre if libre >= 1 else 1

## Copies de secours LOCALES (audit E-05) : chaque écriture garde la version précédente en <fichier>.bak et l'avant-dernière
## en <fichier>.bak2, pour TOUS les emplacements (l'automatique compris) et les fichiers personnage. Rien à configurer.
const GENERATIONS := 2
## Une seule écriture à la fois (fil de l'autosauvegarde et fil principal sur le même fichier, audit E-08).
static var _verrou := Mutex.new()
static var _compteur := 0
## Dernière récupération automatique faite (texte lisible ; "" s'il n'y en a pas eu) : tests, journal, écran titre.
static var derniere_recuperation := ""

static func chemin_bak(chemin: String, n := 1) -> String:
	return chemin + (".bak" if n <= 1 else ".bak%d" % n)

static func _abs(chemin: String) -> String:
	return ProjectSettings.globalize_path(chemin)

## Dictionnaire JSON d'un fichier, ou null s'il est absent, vide, tronqué ou n'est pas un objet JSON.
static func lire_dict(chemin: String) -> Variant:
	if not FileAccess.file_exists(chemin):
		return null
	var j := JSON.new()   # instance : un fichier illisible ne remplit pas la console d'erreurs
	if j.parse(FileAccess.get_file_as_string(chemin)) != OK or not j.data is Dictionary:
		return null
	return j.data

## Écrit `texte` dans `chemin` sans jamais perdre la version précédente. Renvoie OK ou le code d'erreur.
##   1. fichier temporaire au nom UNIQUE (<cible>.<pid>_<n>.tmp : deux écritures simultanées ne se marchent pas dessus),
##      vidé (flush), relu et re-parsé ;
##   2. la cible actuelle, si elle est lisible, devient <cible>.bak (l'ancien .bak devient .bak2) ; illisible, elle est gardée
##      à part en <cible>.corrompue (jamais poussée dans les .bak) ;
##   3. le temporaire est renommé sur la cible.
## Une coupure à n'importe quel moment laisse soit l'ancienne cible, soit un .tmp complet + le .bak : `reparer` les retrouve.
## `version_max` >= 0 : refuse (ERR_UNAVAILABLE) d'écraser une cible lisible d'une version PLUS RÉCENTE (fichier d'un exe plus
## récent : audit E-10).
static func ecrire(chemin: String, texte: String, version_max := -1) -> Error:
	_verrou.lock()
	var err := _ecrire(chemin, texte, version_max)
	_verrou.unlock()
	return err

static func _ecrire(chemin: String, texte: String, version_max: int) -> Error:
	_compteur += 1
	var tmp := "%s.%d_%d.tmp" % [chemin, OS.get_process_id(), _compteur]
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(texte)
	f.flush()   # tampons vidés vers le système (pas de fsync disque en GDScript : la rotation .bak couvre la coupure de courant)
	var err := f.get_error()
	f.close()
	if err != OK:
		DirAccess.remove_absolute(_abs(tmp))
		return err
	if lire_dict(tmp) == null:   # on ne remplace la bonne sauvegarde que par un fichier relu et valide
		DirAccess.remove_absolute(_abs(tmp))
		return ERR_FILE_CORRUPT
	var abs_cible := _abs(chemin)
	if FileAccess.file_exists(chemin):
		var actuel: Variant = lire_dict(chemin)
		if actuel != null and version_max >= 0 and int((actuel as Dictionary).get("version", 1)) > version_max:
			DirAccess.remove_absolute(_abs(tmp))
			push_warning("Écriture refusée : %s vient d'une version plus récente du jeu (%s > %d)." % [chemin, str((actuel as Dictionary).get("version")), version_max])
			return ERR_UNAVAILABLE
		var garde := chemin_bak(chemin) if actuel != null else chemin + ".corrompue"
		if actuel != null:
			for n in range(GENERATIONS, 1, -1):   # .bak -> .bak2 (la plus ancienne disparaît)
				if FileAccess.file_exists(chemin_bak(chemin, n - 1)):
					DirAccess.remove_absolute(_abs(chemin_bak(chemin, n)))
					DirAccess.rename_absolute(_abs(chemin_bak(chemin, n - 1)), _abs(chemin_bak(chemin, n)))
		DirAccess.remove_absolute(_abs(garde))
		if DirAccess.rename_absolute(abs_cible, _abs(garde)) != OK:
			DirAccess.copy_absolute(abs_cible, _abs(garde))   # cible verrouillée (antivirus, OneDrive) : au moins une copie
	err = DirAccess.rename_absolute(_abs(tmp), abs_cible)
	if err != OK and FileAccess.file_exists(chemin):   # Windows : renommer sur un fichier existant peut exiger de le retirer d'abord
		DirAccess.remove_absolute(abs_cible)
		err = DirAccess.rename_absolute(_abs(tmp), abs_cible)
	return err   # en cas d'échec le .tmp complet reste sur le disque : `reparer` le promeut au prochain chargement

## Temporaires d'écriture de `chemin` (<cible>.<pid>_<n>.tmp et l'ancien <cible>.tmp), du plus récent au plus ancien.
static func _temporaires(chemin: String) -> Array[String]:
	var res: Array[String] = []
	var dossier := chemin.get_base_dir()
	var prefixe := chemin.get_file() + "."
	if not DirAccess.dir_exists_absolute(_abs(dossier)):
		return res
	for f in DirAccess.get_files_at(dossier):
		if f.begins_with(prefixe) and f.ends_with(".tmp"):
			res.append(dossier.path_join(f))
	res.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	return res

## Récupération (audit E-03/E-04) : cible lisible -> temporaires orphelins supprimés, rien d'autre. Cible ABSENTE -> le
## temporaire complet le plus récent est promu (coupure pendant le renommage). Cible PRÉSENTE mais illisible (tronquée, zéros)
## -> gardée en .corrompue, remplacée par le premier lisible parmi les temporaires, .bak, .bak2. Une cible absente n'est jamais
## « ressuscitée » depuis un .bak (fichier effacé exprès). Renvoie vrai si la cible est lisible à la sortie.
static func reparer(chemin: String) -> bool:
	_verrou.lock()
	var ok := _reparer(chemin)
	_verrou.unlock()
	return ok

static func _reparer(chemin: String) -> bool:
	var tmps := _temporaires(chemin)
	if lire_dict(chemin) != null:
		for t in tmps:
			DirAccess.remove_absolute(_abs(t))   # écriture jamais achevée (la cible, elle, est saine)
		return true
	var present := FileAccess.file_exists(chemin)
	var candidats: Array[String] = []
	candidats.assign(tmps)
	if present:
		candidats.append(chemin_bak(chemin, 1))
		for n in range(2, GENERATIONS + 1):
			candidats.append(chemin_bak(chemin, n))
	for c in candidats:
		if lire_dict(c) == null:
			continue
		if present:
			DirAccess.remove_absolute(_abs(chemin + ".corrompue"))
			DirAccess.rename_absolute(_abs(chemin), _abs(chemin + ".corrompue"))
		var err := DirAccess.rename_absolute(_abs(c), _abs(chemin)) if c.ends_with(".tmp") else DirAccess.copy_absolute(_abs(c), _abs(chemin))
		if err != OK:
			continue
		for t in tmps:
			if t != c:
				DirAccess.remove_absolute(_abs(t))
		derniere_recuperation = "%s récupéré depuis %s%s" % [chemin.get_file(), c.get_file(), " (l'illisible gardé en .corrompue)" if present else ""]
		push_warning("Sauvegarde : " + derniere_recuperation)
		return true
	return false

## Efface un fichier de sauvegarde ET ses copies (.bak, .bak2, temporaires) : outils de test, effacement voulu.
static func effacer(chemin: String) -> void:
	_verrou.lock()
	for t in _temporaires(chemin):
		DirAccess.remove_absolute(_abs(t))
	DirAccess.remove_absolute(_abs(chemin))
	for n in range(1, GENERATIONS + 1):
		DirAccess.remove_absolute(_abs(chemin_bak(chemin, n)))
	_verrou.unlock()

## Copie de `v` où toute valeur à virgule non finie (NaN, INF) devient 0.0 (audit E-13 : JSON ne relit pas « nan »).
static func assainir(v: Variant) -> Variant:
	if v is float:
		return v if is_finite(v) else 0.0
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = assainir(v[k])
		return d
	if v is Array:
		var a := []
		for e in v:
			a.append(assainir(e))
		return a
	return v

# ---------- validation d'une partie (audit E-06/E-10, B-07) ----------

## Types attendus des clés principales d'une partie (format v1 ou v2, avant ou après Migration). Une clé ABSENTE est permise
## (anciennes sauvegardes) ; une clé PRÉSENTE d'un autre type rend le fichier invalide : rien n'est importé.
const TYPES_PARTIE := {
	"version": "nombre", "heure": "nombre", "jour": "nombre",
	"herse": "booleen", "dragon_vaincu": "booleen", "test_butin_fait": "booleen",
	"quetes": TYPE_DICTIONARY, "vie": TYPE_DICTIONARY, "sommeil": TYPE_DICTIONARY, "faune": TYPE_DICTIONARY,
	"butin": TYPE_DICTIONARY, "marchands": TYPE_DICTIONARY, "objets_vivants": TYPE_DICTIONARY,
	"joueur": TYPE_DICTIONARY, "progression": TYPE_DICTIONARY, "equipement_corps": TYPE_DICTIONARY, "stockage": TYPE_DICTIONARY,
	"inventaire": TYPE_DICTIONARY, "magie": TYPE_DICTIONARY, "crime": TYPE_DICTIONARY, "rangs": TYPE_DICTIONARY,
	"competences": TYPE_DICTIONARY,   # v1
	"draugrs_morts": TYPE_ARRAY, "villageois_parles": TYPE_ARRAY, "lieux_vus": TYPE_ARRAY, "aides_vues": TYPE_ARRAY,
}

static func nombre_fini(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v))

## "" si `d` a la forme d'une partie, sinon la raison (lisible) du refus.
static func valider_partie(d: Variant) -> String:
	if not d is Dictionary:
		return "le fichier n'est pas une partie"
	for k: String in TYPES_PARTIE:
		if not (d as Dictionary).has(k):
			continue
		var v: Variant = d[k]
		var attendu: Variant = TYPES_PARTIE[k]
		var bon := false
		if attendu is String and attendu == "nombre":
			bon = nombre_fini(v)
		elif attendu is String and attendu == "booleen":
			bon = v is bool or nombre_fini(v)
		else:
			bon = typeof(v) == int(attendu)
		if not bon:
			return "clé « %s » de type inattendu (%s)" % [k, type_string(typeof(v))]
	if (d as Dictionary).has("joueur"):
		var j: Dictionary = d["joueur"]
		if j.has("position") and not (j["position"] is Array and (j["position"] as Array).size() == 3 and nombre_fini(j["position"][0]) and nombre_fini(j["position"][1]) and nombre_fini(j["position"][2])):
			return "position du joueur illisible"
	if int((d as Dictionary).get("version", 1)) < 1:
		return "version %s invalide" % str(d["version"])
	return ""

## Lit une partie AVANT de l'appliquer : réparation (temporaire, .bak), JSON, version, types des clés principales.
## Cible illisible ou mal formée -> .bak puis .bak2 (la cible abîmée est gardée en .corrompue et le .bak sain remis à sa place,
## pour que la prochaine écriture ne pousse pas le fichier abîmé dans les copies de secours).
## Renvoie {"ok": bool, "absent": bool, "donnees": Dictionary (migré), "source": chemin lu, "version_future": bool, "raison": String}.
static func lire_partie(chemin: String, migrer := true) -> Dictionary:
	var r := {"ok": false, "absent": false, "donnees": {}, "source": "", "version_future": false, "raison": ""}
	reparer(chemin)
	if not FileAccess.file_exists(chemin):
		r["absent"] = true
		r["raison"] = "aucune sauvegarde"
		return r
	var sources: Array[String] = [chemin]
	for n in range(1, GENERATIONS + 1):
		sources.append(chemin_bak(chemin, n))
	for c in sources:
		var d: Variant = lire_dict(c)
		var raison := "fichier illisible (JSON tronqué ou abîmé)" if d == null else valider_partie(d)
		if raison != "":
			if c == chemin:
				r["raison"] = raison
			continue
		if c != chemin:
			_verrou.lock()
			DirAccess.remove_absolute(_abs(chemin + ".corrompue"))
			DirAccess.copy_absolute(_abs(chemin), _abs(chemin + ".corrompue"))
			DirAccess.copy_absolute(_abs(c), _abs(chemin))
			_verrou.unlock()
			derniere_recuperation = "%s abîmé (%s) : copie de secours %s chargée, l'abîmé gardé en .corrompue" % [chemin.get_file(), r["raison"], c.get_file()]
			push_warning("Sauvegarde : " + derniere_recuperation)
		r["ok"] = true
		r["source"] = c
		r["version_future"] = Migration.version_de(d) > Migration.VERSION
		if not migrer:   # simple vérification (écran titre, listes) : pas de migration
			r["donnees"] = d
			return r
		r["donnees"] = Migration.migrer(d)
		var apres := valider_partie(r["donnees"])
		if apres != "":   # migration qui produirait une forme inattendue : on refuse plutôt que d'importer à moitié
			r["ok"] = false
			r["raison"] = "après migration : " + apres
		return r
	return r

## Vrai si `chemin` est une partie chargeable (cible saine, ou réparée depuis un temporaire / un .bak).
static func partie_valide(chemin: String) -> bool:
	return bool(lire_partie(chemin, false)["ok"])

## Résumé d'un emplacement pour les listes : {emplacement, nom, vide (bool), date, heure, pieces, niveau}.
static func resume(emplacement: int) -> Dictionary:
	var r := {"emplacement": emplacement, "nom": nom(emplacement), "vide": true, "date": "", "heure": -1.0, "pieces": 0, "niveau": 0}
	var f := fichier(emplacement)
	var base := Jeu.resume_sauvegarde(f)
	if base.is_empty():
		return r
	r["vide"] = false
	r["date"] = base["date"]
	r["heure"] = base["heure"]
	r["pieces"] = base["pieces"]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
	var prog: Variant = d.get("progression", {})
	if prog is Dictionary:
		r["niveau"] = int((prog as Dictionary).get("niveau", 0))
	return r

## Une ligne lisible : « Emplacement 2 — niveau 4 — 12 pièces — 04/11/2026 à 21h30 » ou « Emplacement 3 — vide ».
static func ligne(r: Dictionary) -> String:
	if r["vide"]:
		return "%s — vide" % r["nom"]
	var niveau := " — niveau %d" % r["niveau"] if int(r["niveau"]) > 0 else ""
	return "%s%s — %d pièces — %s" % [r["nom"], niveau, r["pieces"], r["date"]]
