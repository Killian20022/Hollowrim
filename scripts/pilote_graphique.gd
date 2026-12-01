class_name PiloteGraphique
extends RefCounted
## Pilote de rendu (Vulkan, Direct3D 12 ou OpenGL 3.3 « compatibilité ») : choix du joueur, repli après plantage. Voir docs/COMPAT_GPU.md.
## Partie statique (appelable partout, aussi en --script) ; la logique de lancement et les minuteries sont dans l'autoload
## PiloteLancement (scripts/pilote_lancement.gd).
##
## - Choix du joueur (Options > Affichage > Pilote graphique) : auto | vulkan | d3d12 | opengl3, dans user://pilote_graphique.cfg.
##   « auto » = le moteur choisit seul (project.godot : Vulkan, puis Direct3D 12, puis OpenGL 3.3 si le matériel ne gère pas Vulkan/D3D12).
## - Un pilote ne se change qu'au démarrage du moteur : si le pilote voulu n'est pas celui en cours, le jeu se relance une fois avec
##   --rendering-driver (argument --pilote-relance : jamais deux relances de suite).
## - Repli après plantage : un marqueur user://lancement_en_cours.cfg est posé au démarrage et retiré quand le monde est chargé depuis
##   quelques secondes (monde_pret) ou à la sortie normale. S'il est encore là au lancement suivant, le lancement précédent a planté
##   avec CE pilote : on passe au suivant de la chaîne (Vulkan → Direct3D 12 → OpenGL), mémorisé dans « repli » jusqu'à ce que le joueur
##   rechoisisse un pilote dans les Options. Un plantage AVANT le premier script (ouverture du pilote lui-même) ne laisse pas de
##   marqueur : outils/Hollowrim_compat.bat (--rendering-driver opengl3) sert à ce cas.
## Sans effet en --headless, dans l'éditeur, et pendant les tests/captures (arguments utilisateur : Jeu.mode_outil) sauf --pilote-actif.

const CHEMIN := "user://pilote_graphique.cfg"
const MARQUEUR := "user://lancement_en_cours.cfg"
const CHOIX := ["auto", "vulkan", "d3d12", "opengl3"]
const NOMS := {"auto": "Auto", "vulkan": "Vulkan", "d3d12": "Direct3D 12", "opengl3": "OpenGL (compatibilité)"}
## Niveaux de repli après plantage : 0 = réglage du joueur, 1 = même pilote avec le rendu en fil SÉQUENTIEL (--render-thread safe : les
## plantages relevés dans les minidumps sont tous dans des fils de travail, voir docs/COMPAT_GPU.md), 2 = OpenGL + fil séquentiel.
const NIVEAU_MAX := 2

static var pilote_actuel := ""          ## pilote réellement en cours (vulkan, d3d12, opengl3)
static var methode_actuelle := ""
static var adaptateur := ""

## Lit le pilote en cours (appelé par l'autoload au démarrage ; sans fenêtre : rien).
static func lire_pilote_actuel() -> void:
	if DisplayServer.get_name() == "headless":
		return
	pilote_actuel = normaliser(RenderingServer.get_current_rendering_driver_name())
	methode_actuelle = RenderingServer.get_current_rendering_method()
	adaptateur = "%s %s (API %s)" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()]

## Vrai si le rendu en cours est OpenGL (compatibilité) : plusieurs effets y sont simplifiés (docs/COMPAT_GPU.md).
static func est_opengl() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

## Appelé par le monde à la fin du chargement (lancement jugé réussi s'il tient encore quelques secondes).
static func monde_pret() -> void:
	DiagCharge.etape("Monde prêt")
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre != null:
		var n := arbre.root.get_node_or_null("PiloteLancement")
		if n != null:
			n.call("monde_pret")

## « opengl3_angle » / « opengl3_es » comptent comme OpenGL.
static func normaliser(nom: String) -> String:
	return "opengl3" if nom.begins_with("opengl3") else nom

## Profil à appliquer : {"pilote": "" (celui du moteur) | vulkan | d3d12 | opengl3, "fil": "" (réglage du projet : fil séparé) | safe}.
static func profil(choix: String, niveau: int) -> Dictionary:
	var pilote := "" if choix == "auto" else choix
	var fil := ""
	if niveau >= 1:
		fil = "safe"
	if niveau >= 2:
		pilote = "opengl3"
	return {"pilote": pilote, "fil": fil}

## Niveau de repli avec lequel ce processus a été relancé (--pilote-niveau=N), -1 s'il n'a pas été relancé.
## NB : OS.get_cmdline_args() ne contient PAS les arguments que le moteur consomme (--render-thread, --rendering-driver…) : on ne peut pas les relire.
static func niveau_relance() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pilote-niveau="):
			return int(a.get_slice("=", 1))
	return -1

## Arguments du moteur pour un profil (OpenGL : le moteur de rendu « compatibilité » doit être demandé aussi).
static func arguments_profil(p: Dictionary) -> PackedStringArray:
	var r := PackedStringArray()
	if p["pilote"] == "opengl3":
		r.append_array(["--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3"])
	elif p["pilote"] != "":
		# sans --rendering-method, le moteur prendrait Forward+ au lieu du moteur du projet (Mobile)
		r.append_array(["--rendering-method", "mobile", "--rendering-driver", String(p["pilote"])])
	if p["fil"] != "":
		r.append_array(["--render-thread", String(p["fil"])])
	return r

## Vrai si le moteur tourne déjà avec ce profil.
static func profil_en_cours(p: Dictionary, niveau: int) -> bool:
	if p["pilote"] != "" and p["pilote"] != pilote_actuel:
		return false
	if p["fil"] != "" and niveau_relance() < niveau:
		return false
	return true

## Choix du joueur (Options). Un choix explicite remet le repli automatique à zéro ; prend effet au redémarrage.
static func choix_enregistre() -> String:
	var cfg := ConfigFile.new()
	cfg.load(CHEMIN)
	return String(cfg.get_value("pilote", "choix", "auto"))

## Vrai si les constructions de chargement doivent se faire sur le fil principal : --sans-fils, case Options « Chargement sûr », ou repli niveau >= 1.
static func sans_fil_voulu() -> bool:
	if OS.get_cmdline_user_args().has("--sans-fils"):
		return true
	var cfg := ConfigFile.new()
	cfg.load(CHEMIN)
	return bool(cfg.get_value("pilote", "chargement_sur", false)) or int(cfg.get_value("pilote", "repli", 0)) >= 1

static func chargement_sur_enregistre() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(CHEMIN)
	return bool(cfg.get_value("pilote", "chargement_sur", false))

static func regler_chargement_sur(v: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CHEMIN)
	cfg.set_value("pilote", "chargement_sur", v)
	cfg.save(CHEMIN)

## Niveau de repli enregistré (0 = aucun).
static func repli_enregistre() -> int:
	var cfg := ConfigFile.new()
	cfg.load(CHEMIN)
	return int(cfg.get_value("pilote", "repli", 0))

static func regler_choix(choix: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CHEMIN)
	cfg.set_value("pilote", "choix", choix)
	cfg.set_value("pilote", "repli", 0)
	cfg.set_value("pilote", "plantages", 0)
	cfg.save(CHEMIN)
