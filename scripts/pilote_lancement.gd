extends Node
## Autoload « PiloteLancement » (le premier de la liste) : applique le pilote graphique voulu (relance du jeu si besoin) et pose / retire le
## marqueur de plantage. Règles et vocabulaire : voir PiloteGraphique (scripts/pilote_graphique.gd) et docs/COMPAT_GPU.md.

const VALIDE_APRES_S := 6.0     ## secondes de jeu après la fin du chargement pour juger le lancement réussi
const VALIDE_SECOURS_S := 180.0 ## sans monde (reste au titre) : jugé réussi au bout de ce temps

var niveau := 0              ## niveau de repli en cours (PiloteGraphique.profil)
var _marqueur_pose := false

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	PiloteGraphique.lire_pilote_actuel()

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tout_de_meme := OS.get_cmdline_user_args().has("--pilote-actif")
	if Jeu.mode_outil() and not tout_de_meme:
		return   # tests et captures : ni relance ni marqueur
	DiagCharge.etape("Lancement : pilote=%s méthode=%s carte=%s os=%s args=%s utilisateur=%s" % [PiloteGraphique.pilote_actuel, PiloteGraphique.methode_actuelle, PiloteGraphique.adaptateur, OS.get_version(), " ".join(OS.get_cmdline_args()), " ".join(OS.get_cmdline_user_args())])
	if OS.has_feature("editor") and not tout_de_meme:
		return
	var cfg := ConfigFile.new()
	cfg.load(PiloteGraphique.CHEMIN)
	var choix := String(cfg.get_value("pilote", "choix", "auto"))
	niveau = int(cfg.get_value("pilote", "repli", 0))
	# 1) le lancement précédent a-t-il planté ?
	var m := ConfigFile.new()
	if m.load(PiloteGraphique.MARQUEUR) == OK:
		var avant := int(m.get_value("lancement", "niveau", 0))
		niveau = mini(avant + 1, PiloteGraphique.NIVEAU_MAX)
		DiagCharge.etape("Le lancement précédent (pilote %s, niveau de repli %d) ne s'est pas terminé normalement : niveau %d" % [String(m.get_value("lancement", "pilote", "?")), avant, niveau])
		cfg.set_value("pilote", "repli", niveau)
		cfg.set_value("pilote", "plantages", int(cfg.get_value("pilote", "plantages", 0)) + 1)
		cfg.save(PiloteGraphique.CHEMIN)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PiloteGraphique.MARQUEUR))
	# 2) profil voulu
	var voulu := PiloteGraphique.profil(choix, niveau)
	var deja_relance := OS.get_cmdline_user_args().has("--pilote-relance")
	var force_en_ligne := OS.get_cmdline_user_args().has("--pilote-fixe")   # lancé par un .bat qui impose le pilote (Hollowrim_compat.bat) : on n'y touche pas
	if not PiloteGraphique.profil_en_cours(voulu, niveau) and not deja_relance and not force_en_ligne:
		DiagCharge.etape("Relance avec %s (niveau %d)" % [" ".join(PiloteGraphique.arguments_profil(voulu)), niveau])
		if _relancer(voulu, niveau):
			get_tree().quit()
			return
	_poser_marqueur()

func _relancer(profil: Dictionary, niv: int) -> bool:
	var args := PackedStringArray()
	for a in OS.get_cmdline_args():
		args.append(a)
	if OS.has_feature("editor"):   # (essais depuis l'éditeur : get_cmdline_args() ne rend pas --path)
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(PiloteGraphique.arguments_profil(profil))
	args.append("--")
	for a in OS.get_cmdline_user_args():
		args.append(a)
	args.append("--pilote-niveau=%d" % niv)
	args.append("--pilote-relance")
	return OS.create_process(OS.get_executable_path(), args) > 0

func _poser_marqueur() -> void:
	var m := ConfigFile.new()
	m.set_value("lancement", "pilote", PiloteGraphique.pilote_actuel)
	m.set_value("lancement", "niveau", niveau)
	m.set_value("lancement", "heure", Time.get_datetime_string_from_system())
	m.save(PiloteGraphique.MARQUEUR)
	_marqueur_pose = true
	get_tree().create_timer(VALIDE_SECOURS_S, true, false, true).timeout.connect(_valider)

## Le monde est chargé : le lancement est réussi s'il tient encore quelques secondes.
func monde_pret() -> void:
	if _marqueur_pose:
		get_tree().create_timer(VALIDE_APRES_S, true, false, true).timeout.connect(_valider)

func _valider() -> void:
	if not _marqueur_pose:
		return
	_marqueur_pose = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PiloteGraphique.MARQUEUR))
	DiagCharge.etape("Lancement validé (pilote %s, niveau de repli %d)" % [PiloteGraphique.pilote_actuel, niveau])

func _exit_tree() -> void:
	if _marqueur_pose:
		_marqueur_pose = false
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PiloteGraphique.MARQUEUR))   # sortie normale : pas un plantage
