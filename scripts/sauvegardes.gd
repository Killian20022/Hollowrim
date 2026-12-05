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
## Suffixe du fichier de TEST (ISO-1). Vide : nom partagé par les lancements d'un même dossier de projet (certains tests se
## passent la partie d'un processus à l'autre). Un test qui écrit/corrompt la sauvegarde sans partage y met `suffixe_processus()`.
static var suffixe_test := ""

static func suffixe_processus() -> String:
	return "_p%d" % OS.get_process_id()

## Fichier de TEST de cette copie du projet : un par worktree, pour que deux tests lancés ensemble ne s'écrasent pas.
static func fichier_test() -> String:
	return "user://sauvegarde_test_%08x%s.json" % [hash(ProjectSettings.globalize_path("res://")) & 0xffffffff, suffixe_test]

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
		var lu := lire_partie(fichier(e), false, false)   # simple consultation : rien de réparé, aucune date changée (LOT_S2)
		if not bool(lu["ok"]):
			continue
		var t := int(FileAccess.get_modified_time(String(lu["source"])))   # date de la partie qui serait chargée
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
	if FileAccess.file_exists(chemin):
		var actuel: Variant = lire_dict(chemin)
		if actuel != null and version_max >= 0 and int((actuel as Dictionary).get("version", 1)) > version_max:
			DirAccess.remove_absolute(_abs(tmp))
			push_warning("Écriture refusée : %s vient d'une version plus récente du jeu (%s > %d)." % [chemin, str((actuel as Dictionary).get("version")), version_max])
			return ERR_UNAVAILABLE
		if actuel != null:
			_tourner(chemin)
		else:
			_garder_corrompue(chemin, true)
	return _poser(tmp, chemin)   # en cas d'échec le .tmp complet reste sur le disque : `lire_partie` / `reparer` l'adoptent ensuite

## Rotation des copies de secours : .bak -> .bak2 (la plus ancienne disparaît), puis la cible LISIBLE -> .bak (renommée ; copiée
## si elle est verrouillée par un antivirus ou OneDrive : elle reste alors en place).
static func _tourner(chemin: String) -> void:
	for n in range(GENERATIONS, 1, -1):
		if FileAccess.file_exists(chemin_bak(chemin, n - 1)):
			DirAccess.remove_absolute(_abs(chemin_bak(chemin, n)))
			DirAccess.rename_absolute(_abs(chemin_bak(chemin, n - 1)), _abs(chemin_bak(chemin, n)))
	DirAccess.remove_absolute(_abs(chemin_bak(chemin)))
	if DirAccess.rename_absolute(_abs(chemin), _abs(chemin_bak(chemin))) != OK:
		DirAccess.copy_absolute(_abs(chemin), _abs(chemin_bak(chemin)))

## La cible illisible gardée à part en <cible>.corrompue (jamais poussée dans les .bak). `deplacer` : renommée (copiée si le
## renommage échoue) ; sinon copiée, la cible restant en place jusqu'à ce qu'on la remplace.
static func _garder_corrompue(chemin: String, deplacer: bool) -> void:
	DirAccess.remove_absolute(_abs(chemin + ".corrompue"))
	if not deplacer or DirAccess.rename_absolute(_abs(chemin), _abs(chemin + ".corrompue")) != OK:
		DirAccess.copy_absolute(_abs(chemin), _abs(chemin + ".corrompue"))

## Renomme le temporaire `tmp` sur `chemin` (Windows : renommer sur un fichier existant peut exiger de le retirer d'abord).
static func _poser(tmp: String, chemin: String) -> Error:
	var err := DirAccess.rename_absolute(_abs(tmp), _abs(chemin))
	if err != OK and FileAccess.file_exists(chemin):
		DirAccess.remove_absolute(_abs(chemin))
		err = DirAccess.rename_absolute(_abs(tmp), _abs(chemin))
	return err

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

## Fichiers où lire `chemin`, du meilleur au moins bon, SANS rien modifier (audit contradictoire, LOT_S2) :
##   1. les temporaires complets (objet JSON) plus récents que la cible lisible, ou tous si elle est absente ou illisible : écriture
##      achevée dont le renommage a été refusé (Windows : antivirus, OneDrive), ou coupée entre deux renommages ;
##   2. la cible ;
##   3. .bak puis .bak2, si la cible est présente (illisible ou invalide) OU si un temporaire montre une écriture interrompue
##      (coupure entre « cible -> .bak » et « temporaire -> cible »). Cible absente SANS temporaire : effacement voulu, rien.
## Égalité de date (résolution d'une seconde) : la cible lisible l'emporte sur un temporaire.
static func _candidats(chemin: String) -> Array[String]:
	var tmps := _temporaires(chemin)
	var present := FileAccess.file_exists(chemin)
	var cible_lisible := present and lire_dict(chemin) != null
	var t_cible := FileAccess.get_modified_time(chemin) if cible_lisible else 0
	var res: Array[String] = []
	for t in tmps:
		if lire_dict(t) != null and (not cible_lisible or FileAccess.get_modified_time(t) > t_cible):
			res.append(t)
	if present:
		res.append(chemin)
	if present or not tmps.is_empty():
		for n in range(1, GENERATIONS + 1):
			res.append(chemin_bak(chemin, n))
	return res

## Met le fichier `source` (un candidat de `_candidats`) à la place de `chemin`, puis jette les autres temporaires.
##   - temporaire : la cible lisible devient .bak (rotation), sauf si le .bak en est déjà la copie (renommage refusé par
##     _ecrire : pas de génération perdue) ; illisible, elle est gardée en .corrompue ; puis renommage ;
##   - .bak / .bak2 : la cible présente est copiée en .corrompue, puis la copie de secours est COPIÉE sur la cible.
## Échec (cible verrouillée) : rien n'est jeté, la lecture suivante recommencera.
static func _adopter(chemin: String, source: String) -> Error:
	var tmps := _temporaires(chemin)
	var err := OK
	if source != chemin:
		var present := FileAccess.file_exists(chemin)
		var lisible := present and lire_dict(chemin) != null
		if source.ends_with(".tmp"):
			if lisible and not (FileAccess.file_exists(chemin_bak(chemin)) and FileAccess.get_md5(chemin) == FileAccess.get_md5(chemin_bak(chemin))):
				_tourner(chemin)
			elif present and not lisible:
				_garder_corrompue(chemin, true)
			err = _poser(source, chemin)
		else:
			if present:
				_garder_corrompue(chemin, false)
			err = DirAccess.copy_absolute(_abs(source), _abs(chemin))
	if err != OK:
		return err
	for t in tmps:
		if t != source:
			DirAccess.remove_absolute(_abs(t))
	return OK

## Texte lisible d'une récupération (avis au joueur, journal).
static func _texte_recuperation(chemin: String, source: String, raison: String) -> String:
	if source.ends_with(".tmp"):
		return "%s récupéré depuis %s (écriture inachevée)" % [chemin.get_file(), source.get_file()]
	if not FileAccess.file_exists(chemin):
		return "%s absent après une écriture interrompue : copie de secours %s chargée" % [chemin.get_file(), source.get_file()]
	return "%s abîmé (%s) : copie de secours %s chargée, l'abîmé gardé en .corrompue" % [chemin.get_file(), raison, source.get_file()]

## Récupération d'un fichier JSON quelconque (fichiers personnage ; les parties passent par `lire_partie`) : le premier candidat
## lisible de `_candidats` est mis à la place de la cible. Renvoie vrai si la cible est lisible à la sortie.
static func reparer(chemin: String) -> bool:
	_verrou.lock()
	var ok := _reparer(chemin)
	_verrou.unlock()
	return ok

static func _reparer(chemin: String) -> bool:
	for c in _candidats(chemin):
		if lire_dict(c) == null:
			continue
		if c != chemin:
			var texte := _texte_recuperation(chemin, c, "fichier illisible")
			if _adopter(chemin, c) == OK:
				derniere_recuperation = texte
				push_warning("Sauvegarde : " + texte)
		else:
			_adopter(chemin, c)
		return lire_dict(chemin) != null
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

## Copie de `v` où toute valeur à virgule non finie (NaN, INF) devient 0.0 (audit E-13 : JSON.stringify écrirait NaN en
## `null` et INF en `1e99999`).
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
			bon = nombre_fini(v) or (v == null and k != "version")   # null = ancien NaN (E-13) : valeur par défaut à l'import
		elif attendu is String and attendu == "booleen":
			bon = v is bool or nombre_fini(v) or v == null
		else:
			bon = typeof(v) == int(attendu)
		if not bon:
			return "clé « %s » de type inattendu (%s)" % [k, type_string(typeof(v))]
	if int((d as Dictionary).get("version", 1)) < 1:
		return "version %s invalide" % str(d["version"])
	return ""

## Lit une partie AVANT de l'appliquer : JSON, version, types des clés principales, sur le premier bon candidat de `_candidats`
## (temporaire complet plus récent, cible, .bak, .bak2).
## `reparer_fichiers` (chargement : Monde.charger) : le candidat retenu est mis à la place de la cible (la cible abîmée gardée en
## .corrompue), pour que la prochaine écriture ne pousse pas le fichier abîmé dans les copies de secours. FAUX (écran titre, listes,
## « Continuer » : partie_valide, plus_recent, resume) : AUCUN fichier n'est modifié (LOT_S2 : la réparation n'a lieu qu'au
## chargement, qui l'annonce au joueur ; la date de l'emplacement ne change pas en simple consultation).
## Renvoie {"ok": bool, "absent": bool, "donnees": Dictionary (migré), "source": fichier lu, "version_future": bool, "raison": String,
## "recuperation": texte si la partie vient d'ailleurs que la cible ("" sinon : à SIGNALER au joueur)}.
static func lire_partie(chemin: String, migrer := true, reparer_fichiers := true) -> Dictionary:
	var r := {"ok": false, "absent": false, "donnees": {}, "source": "", "version_future": false, "raison": "", "recuperation": ""}
	_verrou.lock()
	var d: Variant = null
	var choisi := ""
	for c in _candidats(chemin):
		var dc: Variant = lire_dict(c)
		var raison := "fichier illisible (JSON tronqué ou abîmé)" if dc == null else valider_partie(dc)
		if raison != "":
			if c == chemin:
				r["raison"] = raison
			continue
		choisi = c
		d = dc
		break
	if choisi != "":
		if choisi != chemin:
			r["recuperation"] = _texte_recuperation(chemin, choisi, String(r["raison"]))
		if reparer_fichiers and _adopter(chemin, choisi) == OK and choisi != chemin:
			derniere_recuperation = r["recuperation"]
			push_warning("Sauvegarde : " + derniere_recuperation)
	_verrou.unlock()
	if choisi == "":
		if not FileAccess.file_exists(chemin):
			r["absent"] = true
			r["raison"] = "aucune sauvegarde"
		return r
	r["ok"] = true
	r["source"] = choisi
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

## Vrai si `chemin` est une partie chargeable (cible saine, ou récupérable depuis un temporaire / un .bak). Ne modifie RIEN.
static func partie_valide(chemin: String) -> bool:
	return bool(lire_partie(chemin, false, false)["ok"])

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
	r["niveau"] = int(base.get("niveau", 0))
	return r

## Une ligne lisible : « Emplacement 2 — niveau 4 — 12 pièces — 04/11/2026 à 21h30 » ou « Emplacement 3 — vide ».
static func ligne(r: Dictionary) -> String:
	if r["vide"]:
		return "%s — vide" % r["nom"]
	var niveau := " — niveau %d" % r["niveau"] if int(r["niveau"]) > 0 else ""
	return "%s%s — %d pièces — %s" % [r["nom"], niveau, r["pieces"], r["date"]]
