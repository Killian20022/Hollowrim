class_name ArmureVisible
extends Node
## ARMURE PORTÉE VISIBLE (branche rpg/armures_legeres, convention conception_rpg/CONVENTION_ARMURES_3D.md) : écoute
## EquipementCorps.change et habille le corps du joueur à la 3e personne (corps_joueur.gd) avec le modèle porté de chaque pièce
## de tête / torse / mains / pieds : assets/modeles/armures/porte/<id>.glb (maillage SKINNÉ sur le squelette du héros, mêmes noms
## d'os : il est rattaché au Skeleton3D du corps et suit toutes ses animations). Pièce sans glb : rien ne change (le héros garde sa
## tenue). Ce qu'une pièce recouvre est MASQUÉ sur le héros (copie filtrée des maillages, l'original est remis quand on l'ôte) :
##   tete  : casque, crête, camail, cheveux (la barbe et le visage restent) ;
##   torse : cotte (triangles qui ont un sommet à |x| < 0,415 : la manche au-delà, sous le coude, reste), mante, plastron, épaulières, col, tabard, pèlerine, ceinture, surcot ;
##   mains : tout ce qui dépasse |x| = 0,58 en pose de repos (gants, revers fourrés, brassards, bout des manches) ;
##   pieds : bottes, revers fourrés, bas du pantalon (sous y = 0,40).
## 1re personne : les gants / gantelets portés (modèle porté HD, matière et brillance comprises) sont posés sur le squelette des bras FPS (mains.gd,
## matières ab_* d'AvantBras) à la place des mains d'origine : voir _habiller_fps.
## JAMBIÈRES : emplacement « jambes » d'EquipementCorps (fiche data/objets/armures.json, glb de chausses/) ; _poser_chausses.
## Matériaux : texture cuite du glb (alpha = brillance) + preset de matière (cuir, fourrure, os, fer, acier, or) rendu par le shader
## « matière » des armes (EpeesLongues.shader_matiere : ps1 + reflets en paliers), contour des personnages.
##   ArmureVisible.equiper(corps, squelette, equipement_corps, mains) -> ArmureVisible   (corps_joueur._creer_modele)
##   ArmureVisible.instancier_sol(id) -> Node3D      (pièce posée au sol / présentoir, null si pas de glb)

const PORTE := "res://assets/modeles/armures/porte/"
const SOL := "res://assets/modeles/armures/sol/"
const EMPLACEMENTS := ["tete", "torse", "mains", "pieds"]
## Seuils de masquage (pose de repos du héros, repère du squelette : y haut, z devant).
const MAINS_X := 0.58
const TORSE_X := 0.415
## Torses à manches de mailles (armures lourdes de l'agent Y) : la cotte est coupée un peu plus loin sur l'épaule (le sommet de
## l'épaule, |x| = 0,42, ressortait de 17 à 20 mm dans le combo d'épée et le jet de sort à deux mains).
const TORSE_X_MANCHES := 0.445
const TORSES_MANCHES := ["cuirasse_fer", "cuirasse_acier_nordique", "cuirasse_gardiens", "brigandine_braise"]
const PIEDS_Y := 0.40
const PIEDS_Y_ACC := 0.58	# pans fourrés du héros au-dessus du genou (bottes hautes de l'agent Y) ; surface 0 seulement (la pèlerine reste)
const TETE_Y := 1.585
const JAMBES_Y := 0.93	# haut des chausses (gen_legeres.py : triangles du pantalon sous y = 0,93)
const CAPE_Y := 1.50
## Secteurs angulaires autour du bassin pour l'ourlet réel de la pièce de torse.
const SECTEURS := 16
## Masquages propres à une pièce (en plus de son emplacement) : la capuche du thaumaturge (agent Y) retombe en pèlerine sur le col de
## fourrure et la mante du héros, qui la traversaient (46 mm) quand elle est portée seule.
const MASQUES_PIECE := {"capuche_thaumaturge": ["cape"]}
const CAMAIL_Y := 1.46
const TORSE_PANTALON_Y := 0.71	# sommet le plus haut du triangle (gros triangles du pantalon)
## Mèches de la nuque (cheveux sous le casque du héros) qui tombent dans le col d'une pièce de torse.
const TORSE_CHEVEUX_Y := 1.575

## Preset par nom de matériau Blender (même sens que EpeesLongues.MATIERES ; l'alpha de la texture porte la brillance).
const MATIERES := {
	"cuir": {"teinte": Color(1.04, 1.0, 0.98), "bord": 0.14, "poli": 0.22},
	"fourrure": {"teinte": Color(1.02, 1.0, 0.98), "bord": 0.05, "poli": 0.05},
	"os": {"teinte": Color(1.02, 1.0, 0.97), "bord": 0.10, "poli": 0.30},
	"fer": {"teinte": Color(1.0, 1.0, 1.02), "metal": 0.5, "poli": 0.35, "reflet": Color(0.95, 0.96, 1.0)},
	"acier": {"teinte": Color(1.04, 1.04, 1.06), "metal": 0.75, "poli": 0.7, "reflet": Color(0.94, 0.98, 1.05)},
	"or": {"teinte": Color(1.0, 1.0, 1.0), "metal": 0.72, "poli": 0.6, "reflet": Color(1.06, 0.9, 0.62)},
	# --- armures HD (branche armures_hd/os_verre) : clés « preset.variante » (nom complet du matériau Blender), sinon le preset seul
	# acier patiné des armures lourdes HD (affinage 2026-11-11) : moins de reflet de ciel que « acier » (lu blanc/plastique en plein jour)
	"fer.rouille": {"teinte": Color(1.0, 0.98, 0.96), "metal": 0.28, "poli": 0.22, "reflet": Color(0.95, 0.92, 0.88)},
	# verre : OPAQUE à faux translucide (facettes en dégradé, veines internes et filets peints dans l'atlas + reflet vitreux rasant
	# « bord ») ; aucun tri alpha (Godot et navigateur)
	"verre": {"teinte": Color(0.96, 1.0, 0.97), "metal": 0.06, "bord": 0.7, "poli": 0.95, "reflet": Color(0.86, 1.0, 0.9),
		"spec": 0.55, "exp": 160.0, "spec_col": Color(0.62, 0.9, 0.74), "fresnel": 0.22, "seuil": Vector2(0.25, 0.8)},
	# runes niellées incrustées : fond presque noir, glyphes clairs ; la variante « .enchante » les fait luire (émission ∝ albédo²)
	"runes": {"teinte": Color(1.0, 1.0, 1.0), "metal": 0.4, "poli": 0.6, "reflet": Color(1.0, 0.96, 0.85)},
	"runes.enchante": {"teinte": Color(1.1, 1.25, 1.12), "metal": 0.2, "poli": 0.6, "lueur": 2.4, "reflet": Color(0.8, 1.0, 0.85)},
	"verre.enchante": {"teinte": Color(1.0, 1.06, 1.0), "metal": 0.06, "bord": 0.85, "poli": 0.95, "lueur": 0.06, "reflet": Color(0.8, 1.0, 0.88),
		"spec": 0.6, "exp": 160.0, "spec_col": Color(0.6, 0.9, 0.74), "fresnel": 0.24, "seuil": Vector2(0.25, 0.8)},
	"or.enchante": {"teinte": Color(1.04, 1.02, 1.0), "metal": 0.75, "poli": 0.7, "lueur": 0.05, "reflet": Color(1.08, 0.94, 0.66)},
	# variantes à lueur propre (émission = albédo² : seuls les texels clairs rougeoient, le reste de la pièce reste mat)
	"cuir.braise": {"teinte": Color(1.04, 1.0, 0.98), "bord": 0.14, "poli": 0.22, "lueur": 0.7},
	"fer.argent": {"teinte": Color(1.0, 1.0, 1.02), "metal": 0.25, "poli": 0.5, "reflet": Color(0.95, 0.97, 1.0)},
	"fer.argent.p": {"teinte": Color(1.0, 1.0, 1.02), "metal": 0.25, "poli": 0.5, "reflet": Color(0.95, 0.97, 1.0)},
	"cuir.braise.c": {"teinte": Color(1.04, 1.0, 0.98), "bord": 0.14, "poli": 0.22, "lueur": 0.7},
	"fourrure.runes": {"teinte": Color(1.02, 1.0, 0.98), "bord": 0.05, "poli": 0.05, "lueur": 0.14},
	# Armures HD obsidienne + or (planche planche_armures_5.png ; branche armures_hd/obsidienne_or). Clé = nom COMPLET du matériau
	# (« preset.variante ») quand elle existe, sinon le préfixe. lueur : émission = albédo² × lueur (seuls les texels clairs,
	# magma / fente / runes / broderies, rayonnent : la pierre noire et le bleu nuit restent éteints).
	"obsidienne": {"teinte": Color(0.97, 0.96, 1.0), "metal": 0.1, "bord": 0.6, "poli": 0.6, "reflet": Color(0.9, 0.86, 1.0), "lueur": 0.75},
	"obsidienne.enchante": {"teinte": Color(0.97, 0.96, 1.0), "metal": 0.1, "bord": 0.6, "poli": 0.6, "reflet": Color(0.9, 0.86, 1.0), "lueur": 1.1},
	"or.patine": {"teinte": Color(1.0, 1.0, 1.0), "metal": 0.0, "poli": 0.0, "reflet": Color(1.0, 0.95, 0.82)},
	"or.lion": {"teinte": Color(1.0, 1.0, 1.0), "metal": 0.0, "poli": 0.0, "reflet": Color(1.0, 0.95, 0.82)},
	# --- ARMURES LOURDES v3 (branche armures/lourdes_hd_v3, 2026-11-12) : shader_lourd (vrai spéculaire des lumières de la scène :
	# soleil le jour, torche la nuit ; ciel reflété dans l'albédo, donc éteint dans le noir ; aucune émission, aucun scintillement).
	# spec = force de l'éclat, exp = finesse (grand = point net, vitreux), spec_col = teinte de l'éclat, fresnel = liseré rasant.
	# Les clés ci-dessous ne servent qu'aux familles fer, acier nordique, obsidienne, or (et leurs enchantées / chausses).
	"acier.patine": {"teinte": Color(0.92, 0.92, 0.95), "metal": 0.62, "poli": 0.6, "reflet": Color(0.78, 0.83, 0.92),
		"spec": 2.6, "exp": 90.0, "spec_col": Color(0.86, 0.93, 1.0), "fresnel": 0.10, "seuil": Vector2(0.30, 0.85)},
	"fer.lourd": {"teinte": Color(0.84, 0.83, 0.83), "metal": 0.4, "poli": 0.4, "reflet": Color(0.86, 0.85, 0.83),
		"spec": 2.2, "exp": 70.0, "spec_col": Color(0.95, 0.93, 0.9), "fresnel": 0.05, "seuil": Vector2(0.28, 0.85)},
	"fer.obsidienne": {"teinte": Color(0.95, 0.95, 0.97), "metal": 0.4, "poli": 0.4, "reflet": Color(0.84, 0.82, 0.88),
		"spec": 1.8, "exp": 26.0, "spec_col": Color(0.92, 0.9, 1.0), "fresnel": 0.06, "seuil": Vector2(0.2, 0.8)},
	"obsidienne.lourd": {"teinte": Color(0.97, 0.96, 1.0), "metal": 0.12, "bord": 0.45, "poli": 0.6, "reflet": Color(0.9, 0.86, 1.0), "lueur": 0.75,
		"spec": 2.6, "exp": 60.0, "spec_col": Color(0.96, 0.94, 1.0), "fresnel": 0.20, "seuil": Vector2(0.28, 0.75)},
	"obsidienne.lourd.enchante": {"teinte": Color(0.97, 0.96, 1.0), "metal": 0.12, "bord": 0.45, "poli": 0.6, "reflet": Color(0.9, 0.86, 1.0), "lueur": 1.1,
		"spec": 2.6, "exp": 60.0, "spec_col": Color(0.96, 0.94, 1.0), "fresnel": 0.20, "seuil": Vector2(0.28, 0.75)},
	"or.lourd": {"teinte": Color(1.0, 0.97, 0.9), "metal": 0.3, "poli": 0.5, "reflet": Color(1.04, 0.84, 0.5),
		"spec": 1.8, "exp": 60.0, "spec_col": Color(1.0, 0.82, 0.42), "fresnel": 0.12, "seuil": Vector2(0.3, 0.95)},
	"or.lourd.enchante": {"teinte": Color(1.02, 1.0, 0.98), "metal": 0.32, "poli": 0.52, "reflet": Color(1.06, 0.86, 0.52), "lueur": 0.05,
		"spec": 1.9, "exp": 60.0, "spec_col": Color(1.0, 0.82, 0.42), "fresnel": 0.13, "seuil": Vector2(0.3, 0.95)},
	"tissu": {"teinte": Color(1.0, 1.0, 1.0), "bord": 0.12, "poli": 0.08},
	"tissu.enchante": {"teinte": Color(1.0, 1.0, 1.0), "bord": 0.12, "poli": 0.08, "lueur": 0.8},
	"gemme": {"teinte": Color(1.05, 1.0, 1.0), "metal": 0.05, "bord": 0.45, "poli": 1.0, "lueur": 0.25, "reflet": Color(1.0, 0.93, 0.94)},
	"gemme.enchante": {"teinte": Color(1.05, 1.0, 1.0), "metal": 0.05, "bord": 0.45, "poli": 1.0, "lueur": 0.6, "reflet": Color(1.0, 0.93, 0.94)},
	# --- ensembles HD rubis / saphir (sources_blender/armures/rubis_saphir) : plaques de cristal facettées (texture propre de cristal,
	# profondeur des gemmes des armes), structure de métal sombre, sertis, gemmes ; « .enchante » = même modèle, lueur des cristaux,
	# des gemmes et des runes plus forte.
	# v3 : plaques = métal sombre + incrustations de grenat / de saphir nuit (matière mate, éclat limité) ; « cristal_* » = éclats seuls.
	"plaque_rubis": {"teinte": Color(1.0, 0.98, 0.97), "metal": 0.35, "poli": 0.4, "bord": 0.2, "profondeur": 0.02, "lueur": 0.04, "reflet": Color(1.0, 0.82, 0.8),
		"spec": 1.2, "exp": 96.0, "cap": 0.45, "spec_col": Color(1.0, 0.86, 0.82), "fresnel": 0.12, "seuil": Vector2(0.3, 0.7)},
	"plaque_rubis.enchante": {"teinte": Color(1.02, 0.98, 0.97), "metal": 0.35, "poli": 0.45, "bord": 0.25, "profondeur": 0.02, "lueur": 0.16, "reflet": Color(1.0, 0.82, 0.8),
		"spec": 1.3, "exp": 96.0, "cap": 0.45, "spec_col": Color(1.0, 0.86, 0.82), "fresnel": 0.14, "seuil": Vector2(0.3, 0.7)},
	"plaque_saphir": {"teinte": Color(0.98, 0.99, 1.02), "metal": 0.4, "poli": 0.4, "bord": 0.2, "profondeur": 0.02, "lueur": 0.04, "reflet": Color(0.88, 0.94, 1.04),
		"spec": 1.2, "exp": 96.0, "cap": 0.45, "spec_col": Color(0.86, 0.93, 1.0), "fresnel": 0.12, "seuil": Vector2(0.3, 0.7)},
	"plaque_saphir.enchante": {"teinte": Color(1.0, 1.0, 1.04), "metal": 0.4, "poli": 0.45, "bord": 0.25, "profondeur": 0.02, "lueur": 0.16, "reflet": Color(0.88, 0.94, 1.04),
		"spec": 1.3, "exp": 96.0, "cap": 0.45, "spec_col": Color(0.86, 0.93, 1.0), "fresnel": 0.14, "seuil": Vector2(0.3, 0.7)},
	"cristal_rubis": {"teinte": Color(1.0, 0.98, 0.98), "metal": 0.08, "poli": 0.6, "bord": 0.35, "profondeur": 0.03, "lueur": 0.06, "reflet": Color(1.0, 0.72, 0.74),
		"spec": 1.8, "exp": 176.0, "cap": 0.45, "spec_col": Color(1.0, 0.9, 0.88), "fresnel": 0.25, "seuil": Vector2(0.05, 0.4)},
	"cristal_rubis.enchante": {"teinte": Color(1.06, 1.0, 1.0), "metal": 0.08, "poli": 0.7, "bord": 0.45, "profondeur": 0.03, "lueur": 0.2, "reflet": Color(1.0, 0.72, 0.74),
		"spec": 1.8, "exp": 176.0, "cap": 0.45, "spec_col": Color(1.0, 0.9, 0.88), "fresnel": 0.28, "seuil": Vector2(0.05, 0.4)},
	"acier_rubis": {"teinte": Color(1.0, 0.97, 0.97), "metal": 0.6, "poli": 0.55, "reflet": Color(1.04, 0.9, 0.88),
		"spec": 1.2, "exp": 96.0, "cap": 0.45, "spec_col": Color(1.0, 0.88, 0.84), "fresnel": 0.1, "seuil": Vector2(0.16, 0.7)},
	"acier_rubis.enchante": {"teinte": Color(1.0, 0.97, 0.97), "metal": 0.6, "poli": 0.55, "lueur": 0.22, "reflet": Color(1.04, 0.9, 0.88),
		"spec": 1.2, "exp": 96.0, "cap": 0.45, "spec_col": Color(1.0, 0.88, 0.84), "fresnel": 0.1, "seuil": Vector2(0.16, 0.7)},
	"acier_rubis.maille": {"teinte": Color(1.0, 0.97, 0.97), "metal": 0.5, "poli": 0.45, "reflet": Color(1.02, 0.92, 0.9)},
	"serti_rubis": {"teinte": Color(1.0, 0.98, 0.96), "metal": 0.68, "poli": 0.65, "reflet": Color(1.06, 0.9, 0.78),
		"spec": 1.4, "exp": 96.0, "cap": 0.45, "spec_col": Color(1.0, 0.9, 0.7), "fresnel": 0.1, "seuil": Vector2(0.2, 0.8)},
	"rubis": {"teinte": Color(1.12, 1.0, 1.0), "bord": 0.45, "poli": 1.0, "metal": 0.05, "profondeur": 0.05, "lueur": 0.5, "reflet": Color(1.0, 0.93, 0.94),
		"spec": 1.9, "exp": 208.0, "cap": 0.45, "spec_col": Color(1.0, 0.92, 0.9), "fresnel": 0.3, "seuil": Vector2(0.05, 0.4)},
	"rubis.enchante": {"teinte": Color(1.15, 1.0, 1.0), "bord": 0.5, "poli": 1.0, "metal": 0.05, "profondeur": 0.05, "lueur": 0.9, "reflet": Color(1.0, 0.93, 0.94),
		"spec": 1.9, "exp": 208.0, "cap": 0.45, "spec_col": Color(1.0, 0.92, 0.9), "fresnel": 0.3, "seuil": Vector2(0.05, 0.4)},
	"cristal_saphir": {"teinte": Color(0.98, 0.98, 1.02), "metal": 0.08, "poli": 0.6, "bord": 0.35, "profondeur": 0.03, "lueur": 0.06, "reflet": Color(0.9, 0.95, 1.04),
		"spec": 1.8, "exp": 176.0, "cap": 0.45, "spec_col": Color(0.9, 0.95, 1.0), "fresnel": 0.25, "seuil": Vector2(0.05, 0.4)},
	"cristal_saphir.enchante": {"teinte": Color(1.0, 1.0, 1.06), "metal": 0.08, "poli": 0.7, "bord": 0.45, "profondeur": 0.03, "lueur": 0.2, "reflet": Color(0.9, 0.95, 1.04),
		"spec": 1.8, "exp": 176.0, "cap": 0.45, "spec_col": Color(0.9, 0.95, 1.0), "fresnel": 0.28, "seuil": Vector2(0.05, 0.4)},
	"acier_saphir": {"teinte": Color(1.0, 1.0, 1.04), "metal": 0.7, "poli": 0.65, "reflet": Color(0.92, 0.97, 1.06),
		"spec": 1.3, "exp": 96.0, "cap": 0.45, "spec_col": Color(0.88, 0.94, 1.0), "fresnel": 0.1, "seuil": Vector2(0.16, 0.7)},
	"acier_saphir.enchante": {"teinte": Color(1.0, 1.0, 1.04), "metal": 0.7, "poli": 0.65, "lueur": 0.22, "reflet": Color(0.92, 0.97, 1.06),
		"spec": 1.3, "exp": 96.0, "cap": 0.45, "spec_col": Color(0.88, 0.94, 1.0), "fresnel": 0.1, "seuil": Vector2(0.16, 0.7)},
	"acier_saphir.maille": {"teinte": Color(1.0, 1.0, 1.04), "metal": 0.55, "poli": 0.5, "reflet": Color(0.92, 0.97, 1.06)},
	"serti_saphir": {"teinte": Color(1.02, 1.02, 1.04), "metal": 0.75, "poli": 0.75, "reflet": Color(0.94, 0.98, 1.05),
		"spec": 1.4, "exp": 96.0, "cap": 0.45, "spec_col": Color(1.0, 0.95, 0.8), "fresnel": 0.1, "seuil": Vector2(0.2, 0.8)},
	"saphir": {"teinte": Color(1.0, 1.0, 1.12), "bord": 0.45, "poli": 1.0, "metal": 0.05, "profondeur": 0.05, "lueur": 0.5, "reflet": Color(0.92, 0.96, 1.04),
		"spec": 1.9, "exp": 208.0, "cap": 0.45, "spec_col": Color(0.92, 0.96, 1.0), "fresnel": 0.3, "seuil": Vector2(0.05, 0.4)},
	"saphir.enchante": {"teinte": Color(1.0, 1.0, 1.15), "bord": 0.5, "poli": 1.0, "metal": 0.05, "profondeur": 0.05, "lueur": 0.9, "reflet": Color(0.92, 0.96, 1.04),
		"spec": 1.9, "exp": 208.0, "cap": 0.45, "spec_col": Color(0.92, 0.96, 1.0), "fresnel": 0.3, "seuil": Vector2(0.05, 0.4)},
}
## Variante VISUELLE enchantée (objets rares) : même modèle, matériaux « <preset>.enchante » quand la fiche porte
## "variante_materiau": "enchante" ou que l'identifiant finit par _enchante (glb du modèle de base si la fiche n'en donne pas).
const ENCHANTE := "enchante"
## Textures plus grandes que 256 (armures HD, atlas 1024²) : shader_armure (mipmaps, profondeur locale) pour qu'elles ne
## scintillent pas en mouvement au 480 x 270.
const TEX_HD := 256

static var _shader_or: Shader

## Shader de l'or des armures (sans toucher au shader « matière » des épées) : matière HD + faux reflet d'environnement (ciel clair en
## haut -> brun-or sombre en bas, selon la normale réfléchie), éclat spéculaire serré jaune pâle, liseré de fresnel doré.
static func shader_or() -> Shader:
	if _shader_or == null:
		_shader_or = Shader.new()
		var bloc := """	{
		vec3 or_n = normalize(NORMAL);
		vec3 or_v = normalize(VIEW);
		vec3 or_r = normalize((INV_VIEW_MATRIX * vec4(reflect(-or_v, or_n), 0.0)).xyz);
		float or_b = texture(tex_base, uv).a;
		float or_h = smoothstep(-0.35, 0.75, or_r.y);
		vec3 or_env = mix(vec3(0.10, 0.06, 0.02), vec3(1.05, 0.95, 0.70), or_h);
		ALBEDO = mix(ALBEDO, ALBEDO * or_env * 1.25, 0.85 * or_b);
		float or_s = pow(max(dot(or_r, normalize(vec3(-0.45, 0.72, 0.52))), 0.0), 36.0);
		or_s = step(0.45, or_s) + 0.4 * step(0.12, or_s) * (1.0 - step(0.45, or_s));
		EMISSION += vec3(1.0, 0.97, 0.80) * or_s * 0.9 * or_b;
		float or_f = 1.0 - clamp(dot(or_n, or_v), 0.0, 1.0);
		or_f = floor(or_f * or_f * or_f * 4.0) / 4.0;
		EMISSION += vec3(1.0, 0.80, 0.30) * or_f * 0.22 * or_b;
	}
	ROUGHNESS = 1.0;
}"""
		_shader_or.code = shader_armure().code.replace("\tROUGHNESS = 1.0;\n}", bloc)
	return _shader_or
## --- Brillance des métaux précieux et des gemmes (shaders communs, dérivés de shader_armure ; 2026-11-03) ---------------------
## Même principe que shader_or : on greffe un bloc avant la fin du fragment de shader_armure() (donc ps1 : quantification, mipmaps, masque
## « brillance » = alpha de la texture de base conservés). Pas de PBR lisse, pas d'alpha : tout en paliers (3 à 5 niveaux), ALU seule
## (une lecture de texture en plus pour la gemme), utilisable sur Iris Xe. Uniform br_eclat (clé "eclat" du preset, 1 par défaut) = force.
const BR_UNIFORMS := "uniform float mt_lueur = 0.0;\nuniform float br_eclat = 1.0;"
static var _shader_metal: Shader
static var _shader_gemme: Shader

static func _derive(bloc: String) -> Shader:
	var sh := Shader.new()
	sh.code = shader_armure().code.replace("uniform float mt_lueur = 0.0;", BR_UNIFORMS).replace("\tROUGHNESS = 1.0;\n}", bloc)
	return sh

## MÉTAL PRÉCIEUX (acier nordique, obsidienne, argent, éléments métalliques des uniques ; or via shader_or). Brillance :
##  1. reflet d'environnement en paliers : ciel clair / horizon / sol sombre selon la normale réfléchie (4 paliers) + bandes d'azimut
##     (nuages, fenêtres) ; il glisse quand la caméra tourne ; teinte = mt_reflet du preset ;
##  2. éclats spéculaires NETS (deux sources, seuil dur) qui se déplacent avec la caméra ;
##  3. liseré de fresnel en paliers ;
##  4. veine de lumière qui balaie la pièce quand on tourne autour (bande étroite, repère modèle) ;
##  5. scintillement discret : quelques cellules de 4 texels s'allument brièvement selon l'angle de vue (+ lente dérive du temps).
static func shader_metal() -> Shader:
	if _shader_metal == null:
		_shader_metal = _derive("""	{
		vec3 bp_n = normalize(NORMAL);
		vec3 bp_v = normalize(VIEW);
		vec3 bp_r = normalize((INV_VIEW_MATRIX * vec4(reflect(-bp_v, bp_n), 0.0)).xyz);
		float bp_k = br_eclat * step(0.15, texture(tex_base, uv).a) * mix(0.55, 1.0, texture(tex_base, uv).a);
		float bp_e = bp_r.y > 0.6 ? 1.0 : (bp_r.y > 0.2 ? 0.7 : (bp_r.y > -0.15 ? 0.4 : 0.1));
		float bp_az = floor(fract(atan(bp_r.z, bp_r.x) * 0.159155 + 0.5) * 6.0);
		bp_e *= 0.8 + 0.4 * step(0.5, fract(bp_az * 0.5));
		float bp_f = 1.0 - clamp(dot(bp_n, bp_v), 0.0, 1.0);
		float bp_fq = floor(bp_f * bp_f * 4.0) / 4.0;
		ALBEDO = mix(ALBEDO, ALBEDO * (0.4 + 1.5 * bp_e) * mt_reflet, 0.8 * bp_k);
		EMISSION += mt_reflet * bp_e * bp_e * (0.08 + 0.14 * bp_fq) * bp_k;
		float bp_s1 = pow(max(dot(bp_r, normalize(vec3(-0.45, 0.72, 0.52))), 0.0), 200.0);
		float bp_s2 = pow(max(dot(bp_r, normalize(vec3(0.62, 0.45, -0.64))), 0.0), 120.0);
		EMISSION += vec3(1.0, 0.97, 0.92) * (step(0.45, bp_s1) + 0.6 * step(0.45, bp_s2)) * 0.85 * bp_k;
		EMISSION += mt_reflet * bp_fq * 0.14 * bp_k;
		vec3 bp_m = normalize(l9_vue);
		float bp_ph = dot(l9_pos, vec3(2.3, 3.1, 1.7)) + dot(bp_m, vec3(2.2, 3.4, 1.5));
		EMISSION += mt_reflet * step(0.93, fract(bp_ph)) * 0.45 * bp_k * step(0.25, bp_f);
		vec2 bp_c = floor(uv * 160.0);
		float bp_h = fract(sin(dot(bp_c, vec2(12.9898, 78.233))) * 43758.5453);
		float bp_t = fract(bp_h * 7.0 + dot(bp_v, vec3(5.0, 7.0, 3.0)) + TIME * 0.25);
		EMISSION += vec3(1.0, 0.98, 0.9) * step(0.55, bp_h) * step(0.99, bp_t) * 0.9 * bp_k;
	}
	ROUGHNESS = 1.0;
}""")
	return _shader_metal

## GEMME / VERRE : aucun alpha (pas de tri). Ajoute, SANS toucher aux couleurs de base (tout est additif, en émission, teinté par
## l'albédo lui-même et éclairci vers le blanc) : fresnel en paliers (bords plus clairs), lueur interne décalée par parallaxe selon
## l'angle de vue (relecture de la texture : profondeur, donne l'impression de voir à travers), reflet de ciel pâle, éclats
## spéculaires nets et quelques facettes qui s'allument selon l'angle.
static func shader_gemme() -> Shader:
	if _shader_gemme == null:
		_shader_gemme = _derive("""	{
		vec3 gm_n = normalize(NORMAL);
		vec3 gm_v = normalize(VIEW);
		vec3 gm_r = normalize((INV_VIEW_MATRIX * vec4(reflect(-gm_v, gm_n), 0.0)).xyz);
		float gm_k = br_eclat * step(0.1, texture(tex_base, uv).a);
		float gm_f = 1.0 - clamp(dot(gm_n, gm_v), 0.0, 1.0);
		float gm_fq = floor(gm_f * gm_f * 5.0) / 5.0;
		vec3 gm_cl = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.33))), 0.35);
		EMISSION += mix(gm_cl, vec3(1.0), 0.3) * gm_fq * 0.3 * gm_k;
		vec3 gm_vm = normalize(l9_vue);
		vec3 gm_in = texture(tex_base, uv - gm_vm.xy * 0.012).rgb;
		vec3 gm_ic = mix(gm_in, vec3(dot(gm_in, vec3(0.33))), 0.4);
		EMISSION += gm_ic * gm_ic * (0.45 - 0.2 * gm_f) * gm_k;
		float gm_e = gm_r.y > 0.45 ? 1.0 : (gm_r.y > -0.1 ? 0.55 : 0.15);
		EMISSION += vec3(0.78, 0.88, 1.0) * gm_e * gm_e * (0.04 + 0.08 * gm_fq) * gm_k;
		float gm_s = pow(max(dot(gm_r, normalize(vec3(-0.45, 0.72, 0.52))), 0.0), 120.0);
		EMISSION += vec3(1.0, 0.99, 0.96) * step(0.5, gm_s) * 0.9 * gm_k;
		vec2 gm_c = floor(uv * 128.0);
		float gm_h = fract(sin(dot(gm_c, vec2(12.9898, 78.233))) * 43758.5453);
		float gm_t = fract(gm_h * 5.0 + dot(gm_v, vec3(3.0, 4.0, 2.0)));
		EMISSION += vec3(1.0, 0.99, 0.96) * step(0.5, gm_h) * step(0.965, gm_t) * 0.55 * gm_k;
	}
	ROUGHNESS = 1.0;
}""")
	return _shader_gemme

## --- ARMURES v3 (2026-11-12, copié de la branche lourdes_hd_v3) : matière sous les VRAIES lumières (cristal, verre, gemmes) --------------------------------------------------------------
## Dérivé de shader_armure (ps1 : accroche des sommets, affine, mipmaps, texels nets ; alpha de la texture = brillance cuite : arêtes
## polies, rayures ; creux et crasse éteints). Différences avec shader_metal / shader_or :
##  - l'éclat spéculaire vient d'une fonction light() : chaque lumière de la scène (soleil, lune, TORCHE, feux) pose son propre point
##    de lumière, de sa couleur, là où il doit être ; la nuit, seule la torche fait briller les arêtes ;
##  - le reflet du ciel reste dans l'ALBÉDO (shader matière : il est éclairé par la scène, donc sombre la nuit) ; aucun terme en
##    émission (plus de pièce qui luit dans le noir), pas de cellules scintillantes ni de veine balayante ;
##  - éclat en deux paliers à bords adoucis (smoothstep étroit) : lisible en 480 x 270 sans crénelage qui clignote en mouvement ;
##  - liseré de fresnel en paliers dans l'albédo (obsidienne vitreuse, or chaud).
static var _shader_lourd: Shader
static func shader_lourd() -> Shader:
	if _shader_lourd == null:
		_shader_lourd = Shader.new()
		var c := shader_armure().code
		c = c.replace("ALBEDO += mt_reflet * mt_s * (mt_km + mt_bord * 0.5) * mt_b * 0.9;", "")
		c = c.replace("uniform float mt_lueur = 0.0;", "uniform float mt_lueur = 0.0;\nuniform float lr_spec = 1.0;\nuniform float lr_cap = 50.0;\nuniform float lr_exp = 40.0;\nuniform vec3 lr_col : source_color = vec3(1.0);\nuniform float lr_fresnel = 0.0;\nuniform vec2 lr_seuil = vec2(0.3, 0.9);")
		c = c.replace("\tROUGHNESS = 1.0;\n}", """	{
		vec3 lr_n = normalize(NORMAL);
		vec3 lr_v = normalize(VIEW);
		float lr_a = texture(tex_base, uv).a;
		float lr_f = 1.0 - clamp(dot(lr_n, lr_v), 0.0, 1.0);
		float lr_fq = floor(lr_f * lr_f * 4.0) / 4.0;
		ALBEDO += mt_reflet * ALBEDO * lr_fq * lr_fresnel * 2.0 * (0.4 + 0.6 * lr_a) + mt_reflet * lr_fq * lr_fresnel * 0.08;
		// masque d'éclat (arêtes polies) passé à light() par ROUGHNESS (une varying fragment -> light donnait des NaN aux arêtes ;
		// SPECULAR_AMOUNT est celui de la LUMIÈRE). SPECULAR = 0 : aucun reflet d'environnement du moteur (le ciel est déjà dans l'albédo).
		SPECULAR = 0.0;
		ROUGHNESS = 1.0 - 0.9 * smoothstep(lr_seuil.x, lr_seuil.y, lr_a);
	}
}

void light() {
	float lr_ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp(lr_ndl, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 lr_h = normalize(LIGHT + VIEW);
	float lr_s = pow(clamp(dot(NORMAL, lr_h), 0.0, 1.0), lr_exp);
	float lr_haut = smoothstep(0.40, 0.55, lr_s);
	lr_s = lr_haut + 0.2 * smoothstep(0.10, 0.18, lr_s) * (1.0 - lr_haut);
	SPECULAR_LIGHT += min(lr_col * lr_s * lr_spec * clamp((1.0 - ROUGHNESS) / 0.9, 0.0, 1.0) * smoothstep(-0.05, 0.15, lr_ndl) * ATTENUATION * LIGHT_COLOR / PI, vec3(lr_cap));
}""")
		c = c.replace("specular_disabled", "specular_schlick_ggx")
		_shader_lourd.code = c
	return _shader_lourd

## Shader de brillance d'un preset : gemme (verre, gemme), métal précieux (acier, obsidienne, argent), or (shader_or) ; null = matériau
## mat (cuir, fourrure, os, fer, tissu, runes). Seulement pour les atlas HD.
static func shader_brillance(nom: String) -> Shader:
	if MATIERES.get(nom, {}).has("spec"):
		return shader_lourd()
	if nom.begins_with("plaque_") or nom.begins_with("cristal_"):
		return shader_pierre(nom.contains("saphir"))
	if nom.begins_with("or"):
		return shader_or()
	if nom.begins_with("verre") or nom.begins_with("gemme"):
		return shader_gemme()
	if nom.begins_with("acier") or nom.begins_with("obsidienne") or nom.begins_with("fer.argent"):
		return shader_metal()
	return null
## Matière FPS (AvantBras) remplacée par famille de gants : clé de matière ab_* -> nom de matière du glb ou "" (inchangé).
const FPS_GANTS := ["ab_gant"]
const FPS_BRASSARD := ["ab_cuir", "ab_tresse", "ab_fourrure"]
const FPS_PLAQUES := ["ab_metal", "ab_fer"]

var squelette: Skeleton3D
var equipement: EquipementCorps
var mains: Node      # mains.gd (bras de la 1re personne), peut être null
var vue_3 := true
var _portees := {}            # emplacement -> MeshInstance3D posé sur le squelette
var _originaux := {}          # MeshInstance3D du héros -> Mesh d'origine
var _cheveux_visibles := {}   # MeshInstance3D -> visibilité d'origine
## MeshInstance3D -> material_override d'origine (null pour le héros) : le corps du Gardien (gardes en armure maison, compagnon mort de
## la crypte) porte ses matières en material_override ; les remettre à null laissait la cotte/jupe de mailles BLANCHE (sans matière).
var _mats_originaux := {}
var _fps_origine := {}        # [MeshInstance3D, surface] -> matériau d'origine
var _fps_id := ""
static var _mats := {}        # chemin du glb (+ variante, preset) -> {surface: WeakRef(ShaderMaterial)} (lot M2 : copies vivantes seulement)
static var _filtres := {}     # clé (maillage + zones) -> ArrayMesh filtré

static func equiper(parent: Node, sq: Skeleton3D, eq: EquipementCorps, bras: Node = null) -> ArmureVisible:
	var a: ArmureVisible = parent.get_node_or_null("ArmureVisible")
	if a == null:
		a = ArmureVisible.new()
		a.name = "ArmureVisible"
		parent.add_child(a)
	a.mains = bras
	a.installer(sq, eq)
	return a

## Chemin du modèle porté : champ « modele_porte » de la fiche (data/objets/armures.json), sinon la convention porte/<id>.glb.
static func chemin_porte(id: String) -> String:
	var c := String(Inventaire.objet(id).get("modele_porte", PORTE + id + ".glb")) if Inventaire.connu(id) else PORTE + id + ".glb"
	if not ResourceLoader.exists(c) and id.ends_with("_" + ENCHANTE):
		return chemin_porte(id.trim_suffix("_" + ENCHANTE))
	return c

static func chemin_sol(id: String) -> String:
	var c := String(Inventaire.objet(id).get("modele_sol", SOL + id + ".glb")) if Inventaire.connu(id) else SOL + id + ".glb"
	if not ResourceLoader.exists(c) and id.ends_with("_" + ENCHANTE):
		return chemin_sol(id.trim_suffix("_" + ENCHANTE))
	return c

## Variante de matériau d'une pièce : "enchante" (runes / gemmes luisantes) ou "".
static func variante(id: String) -> String:
	if Inventaire.connu(id) and Inventaire.objet(id).has("variante_materiau"):
		return String(Inventaire.objet(id)["variante_materiau"])
	return ENCHANTE if id.ends_with("_" + ENCHANTE) else ""

## VARIANTE de matériau d'une pièce (champ « variante_materiau » de la fiche, ex. "enchante" pour les variantes enchantées qui
## reprennent le glb de leur pièce « base ») : ses matériaux prennent le preset `<matière>.<variante>` (MATIERES), sinon le preset
## de base avec une faible lueur (LUEUR_VARIANTE). "" = aucune.
const LUEUR_VARIANTE := 0.12
## Pièce de base d'une variante (champ « base »), sinon l'id lui-même (chausses, tables par torse).
static func base_de(id: String) -> String:
	return String(Inventaire.objet(id).get("base", id)) if Inventaire.connu(id) else id

## Opti saccades (2026-11-20) : lit en tâche de fond le modèle porté de `id` (pièce montrée dans le menu : fiche du Sac, liste
## « Changer » de l'Équipement), pour que le clic « Porter » ne fasse plus le load() du glb sur le fil principal (90 à 250 ms mesurés
## par pièce, image figée dans le menu). La ressource lue reste tenue par le chargeur (une demande par pièce et par partie).
## Rien en --headless ; `--sans-opti-armures` : ancien comportement.
static var _demandes := {}
static func precharger(id: String) -> void:
	if id == "" or _demandes.has(id) or DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--sans-opti-armures"):
		return
	_demandes[id] = true
	if not Inventaire.connu(id) or String(Inventaire.objet(id).get("categorie", "")) != "armure":
		return
	var c := chemin_porte(id)
	if ResourceLoader.exists(c) and not ResourceLoader.has_cached(c):
		ResourceLoader.load_threaded_request(c)

static func a_modele(id: String) -> bool:
	return id != "" and ResourceLoader.exists(chemin_porte(id))

## (Re)branche le système sur un squelette (le corps est reconstruit à la résurrection) : tout est réappliqué.
func installer(sq: Skeleton3D, eq: EquipementCorps) -> void:
	if equipement != null and equipement != eq and equipement.change.is_connected(_sur_change):
		equipement.change.disconnect(_sur_change)
	squelette = sq
	equipement = eq
	_portees.clear()
	_originaux.clear()
	_mats_originaux.clear()
	_cheveux_visibles.clear()
	if equipement != null and not equipement.change.is_connected(_sur_change):
		equipement.change.connect(_sur_change)
	appliquer()

func _sur_change(e: String) -> void:
	if e in EMPLACEMENTS or e == "jambes" or e == "":
		appliquer()

## Pose les modèles portés de toutes les pièces et met à jour le masquage et les bras FPS.
func appliquer() -> void:
	if squelette == null or not is_instance_valid(squelette):
		return
	for e in EMPLACEMENTS:
		_poser(e)
	_poser_chausses()
	_masquer()
	_habiller_fps()
	definir_vue(vue_3)

## CHAUSSES (décision du 2026-11-02) : une pièce de torse portée apporte des chausses assorties (dérivées du pantalon du héros, mêmes
## poids : sources_blender/armures/legeres/gen_legeres.py -- chausses) ; le pantalon, la cotte et les pans du héros disparaissent
## alors entièrement (plus d'étoffe qui traverse les jupes, silhouette nette). Avec des bottes, les chausses sont coupées à leur haut.
## Torse inconnu de la table : chausses de cuir.
## JAMBIÈRES (emplacement « jambes » d'EquipementCorps, 2026-11-03) : une paire équipée (fiche « modele_porte » = un glb de chausses/) REMPLACE
## les chausses par défaut du torse, avec ou sans pièce de torse ; sans jambières équipées, rien ne change (chausses par torse).
const CHAUSSES := "res://assets/modeles/armures/chausses/"
const CHAUSSES_PAR_TORSE := {
	"armure_cuir": "cuir", "armure_fourrure": "fourrure", "cuirasse_os": "os",
	"cuirasse_fer": "fer", "cuirasse_acier_nordique": "acier", "cuirasse_gardiens": "gardiens", "brigandine_braise": "braise",
	"cuirasse_verre": "verre",
	"cuirasse_obsidienne": "obsidienne", "cuirasse_or": "or",
	"cuirasse_rubis": "rubis", "cuirasse_saphir": "saphir",
}

## Chausses portées d'office des armures lourdes v3 : matière à vrai spéculaire (shader_lourd), comme leurs plaques.
const PRESET_CHAUSSES := {"fer": "fer.lourd", "acier": "acier.patine", "obsidienne": "obsidienne.lourd"}

static func famille_chausses(id_torse: String) -> String:
	id_torse = base_de(id_torse)
	if id_torse.ends_with("_" + ENCHANTE) and not CHAUSSES_PAR_TORSE.has(id_torse):
		id_torse = id_torse.trim_suffix("_" + ENCHANTE)
	return String(CHAUSSES_PAR_TORSE.get(id_torse, "cuir")) if id_torse != "" else ""

func _poser_chausses() -> void:
	var jb := equipement.objet_a("jambes") if equipement != null else ""
	var id := ""
	var chemin := ""
	var var_mat := ""
	if jb != "" and a_modele(jb):
		id = jb
		chemin = chemin_porte(jb)
		var_mat = variante(jb)
	else:
		var fam := famille_chausses(porte("torse"))
		id = "chausses_" + fam
		chemin = CHAUSSES + fam + ".glb"
		if fam == "":
			id = ""
	var ancien: MeshInstance3D = _portees.get("jambes")
	if ancien != null and is_instance_valid(ancien):
		if String(ancien.get_meta("armure_id", "")) == id:
			return
		ancien.get_parent().remove_child(ancien)
		ancien.queue_free()
	_portees.erase("jambes")
	if id == "" or not ResourceLoader.exists(chemin):
		return
	var mi := charger_chemin(chemin, var_mat, preset_de(jb) if jb != "" else String(PRESET_CHAUSSES.get(famille_chausses(porte("torse")), "")))
	if mi == null:
		return
	mi.name = "armure_jambes"
	mi.set_meta("armure_id", id)
	mi.set_meta("armure_emplacement", "jambes")
	mi.set_meta("maillage_origine", mi.mesh)
	squelette.add_child(mi)
	mi.skeleton = NodePath("..")
	JoueurBase.ajuster_armure(mi, squelette)     # corps du joueur (femme) : pièce ajustée à sa morphologie
	_portees["jambes"] = mi

## Toutes les pièces posées (chausses comprises).
func maillages() -> Array[MeshInstance3D]:
	var r: Array[MeshInstance3D] = []
	for e in _portees:
		var mi: MeshInstance3D = _portees[e]
		if is_instance_valid(mi):
			r.append(mi)
	return r

## Identifiant porté et visible (glb présent) à un emplacement, "" sinon.
func porte(e: String) -> String:
	var mi: MeshInstance3D = _portees.get(e)
	return String(mi.get_meta("armure_id")) if mi != null and is_instance_valid(mi) else ""

func maillage(e: String) -> MeshInstance3D:
	var mi: MeshInstance3D = _portees.get(e)
	return mi if mi != null and is_instance_valid(mi) else null

func definir_vue(troisieme: bool) -> void:
	vue_3 = troisieme
	for e in _portees:
		var mi: MeshInstance3D = _portees[e]
		if is_instance_valid(mi):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if troisieme else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _poser(e: String) -> void:
	var id := equipement.objet_a(e) if equipement != null else ""
	var ancien: MeshInstance3D = _portees.get(e)
	if ancien != null and is_instance_valid(ancien):
		if String(ancien.get_meta("armure_id", "")) == id:
			return
		ancien.queue_free()
		ancien.get_parent().remove_child(ancien)
	_portees.erase(e)
	if not a_modele(id):
		return
	var mi := charger_porte(id)
	if mi == null:
		return
	mi.name = "armure_" + e
	mi.set_meta("armure_id", id)
	mi.set_meta("armure_emplacement", e)
	squelette.add_child(mi)
	mi.skeleton = NodePath("..")
	JoueurBase.ajuster_armure(mi, squelette)     # corps du joueur (femme) : pièce ajustée à sa morphologie
	_portees[e] = mi

## Maillage porté d'une pièce, prêt à rattacher à un Skeleton3D du héros (skin du glb, liaisons par NOM d'os ; matériaux habillés).
static func charger_porte(id: String) -> MeshInstance3D:
	return charger_chemin(chemin_porte(id), variante(id), preset_de(id))

## Preset de matière imposé par la fiche (champ « preset_materiau », ex. "acier") : les chausses de fer, d'acier, des gardiens et de verre
## sont livrées avec un matériau Blender « cuir » (rendu mat) ; la fiche des jambières correspondantes leur donne la bonne matière.
static func preset_de(id: String) -> String:
	return String(Inventaire.objet(id).get("preset_materiau", "")) if Inventaire.connu(id) else ""

static func charger_chemin(chemin: String, var_mat := "", preset := "") -> MeshInstance3D:
	var ps := load(chemin) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var src: MeshInstance3D = null
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null:
			src = mi
			break
	if src == null:
		inst.free()
		return null
	src.get_parent().remove_child(src)
	src.owner = null
	inst.free()
	src.transform = Transform3D.IDENTITY
	_habiller_maillage(src, chemin, var_mat, preset)
	return src

## Pièce posée au sol / présentoir (glb statique, pivot au sol), matériaux habillés ; null si absente.
static func instancier_sol(id: String) -> Node3D:
	if not ResourceLoader.exists(chemin_sol(id)):
		return null
	var n: Node3D = (load(chemin_sol(id)) as PackedScene).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		_habiller_maillage(mi, chemin_sol(id), variante(id), preset_de(id))
	n.name = "armure_sol_" + id
	return n

static func _habiller_maillage(mi: MeshInstance3D, chemin: String, var_mat := "", preset := "") -> void:
	var cle := chemin + ("|" + var_mat if var_mat != "" else "") + ("|=" + preset if preset != "" else "")
	# LOD automatiques de l'import (generate_lods) : en 480x270 le moteur choisissait des niveaux très simplifiés qui mangeaient les
	# plaques fines et la pelisse posées sur la coque (charte HD : la géométrie détaillée doit rester visible)
	mi.lod_bias = 64.0
	# (lot M2) matières partagées par les copies VIVANTES d'une pièce, tenues par WeakRef : le cache gardait à vie les matières de
	# chaque glb déjà vu (étals réassortis, butin, PNJ) et avec elles leurs textures HD (~1,2 Mo par glb, 36 glb = 43 Mo au bout de
	# 20 réassorts). Une pièce revue après la libération de toutes ses copies reçoit des matières neuves, identiques (même
	# materiau(), réglages globaux de Palette appliqués à la création comme avant).
	var mats := _mats_vivantes(cle)
	if mats.is_empty():
		var d := {}
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var nom := nom_preset(preset if preset != "" else (m.resource_name if m else "cuir"), var_mat)
			var tex: Texture2D = (m as BaseMaterial3D).albedo_texture if m is BaseMaterial3D else null
			mats[s] = materiau(nom, tex, var_mat)
			d[s] = weakref(mats[s])
		_mats[cle] = d
		if _mats.size() >= _seuil_mats:
			for k in _mats.keys():
				if _mats_vivantes(k).is_empty():
					_mats.erase(k)
			_seuil_mats = Bornes.seuil_suivant(_mats.size(), 64)
	for s in mi.mesh.get_surface_count():
		if mats.has(s):
			mi.set_surface_override_material(s, mats[s])

static var _seuil_mats := 64

## Matières encore vivantes de l'entrée `cle` de _mats ({surface: ShaderMaterial}) ; vide si l'entrée manque ou si une matière
## a été libérée (l'entrée est alors refaite en entier).
static func _mats_vivantes(cle: String) -> Dictionary:
	var res := {}
	var d: Dictionary = _mats.get(cle, {})
	for s in d:
		var mat: Variant = (d[s] as WeakRef).get_ref()
		if mat == null:
			return {}
		res[s] = mat
	return res

## Shader des PIERRES (rubis / saphir) : faux translucide SANS alpha (pas de tri, le corps ne transparaît pas). Le masque « pierre » est
## porté par l'alpha de la texture (>= 0,6 : incrustation de grenat / de saphir nuit ou éclat ; < 0,5 : structure de métal, qui garde la
## matière de l'acier). Sur les pierres : désaturation, reflet d'environnement (ciel clair en haut, sombre en bas), cœur qui s'éclaire
## (lumière qui traverse, plus fort face à la caméra), liseré de fresnel clair en paliers, deux petits éclats spéculaires nets.
static var _shaders_pierre := {}
static func shader_pierre(saphir: bool) -> Shader:
	if not _shaders_pierre.has(saphir):
		# passe 2 : saphir = vrai cristal bleu (moins désaturé, moins de reflet d'environnement « chrome », cœur plus lumineux)
		var pale := "vec3(0.45, 0.68, 1.0)" if saphir else "vec3(0.95, 0.52, 0.50)"
		var bloc := """	{
		vec3 gm_n = normalize(NORMAL);
		vec3 gm_v = normalize(VIEW);
		float gm_m = smoothstep(0.50, 0.60, texture(tex_base, uv).a);
		vec3 gm_r = normalize((INV_VIEW_MATRIX * vec4(reflect(-gm_v, gm_n), 0.0)).xyz);
		float gm_f = 1.0 - clamp(dot(gm_n, gm_v), 0.0, 1.0);
		float gm_l = dot(ALBEDO, vec3(0.3, 0.59, 0.11));
		ALBEDO = mix(ALBEDO, vec3(gm_l) * PALE * 1.1, DESAT * gm_m);
		float gm_h = smoothstep(-0.25, 0.8, gm_r.y);
		ALBEDO = mix(ALBEDO, ALBEDO * mix(vec3(0.55), vec3(1.4), gm_h), ENVM * gm_m);
		float gm_c = 1.0 - gm_f;
		EMISSION += ALBEDO * (0.30 + 0.55 * gm_c * gm_c) * EMIF * gm_m;
		float gm_fr = floor(gm_f * gm_f * gm_f * 4.0) / 4.0;
		EMISSION += PALE * gm_fr * 0.3 * gm_m;
		float gm_s1 = pow(max(dot(gm_r, normalize(vec3(-0.45, 0.72, 0.52))), 0.0), 70.0);
		float gm_s2 = pow(max(dot(gm_r, normalize(vec3(0.62, 0.45, -0.35))), 0.0), 110.0);
		EMISSION += mix(PALE, vec3(1.0), 0.45) * (step(0.5, gm_s1) + 0.8 * step(0.5, gm_s2)) * 0.5 * gm_m;
	}
	ROUGHNESS = 1.0;
}""".replace("PALE", pale).replace("EMIF", "1.25" if saphir else "1.5").replace("DESAT", "0.06" if saphir else "0.22").replace("ENVM", "0.30" if saphir else "0.55")
		var sh := Shader.new()
		sh.code = shader_armure().code.replace("\tROUGHNESS = 1.0;\n}", bloc)
		_shaders_pierre[saphir] = sh
	return _shaders_pierre[saphir]

## Matériau PS1 « matière » d'une pièce (texture cuite, alpha = brillance) + contour des personnages.
## Clé de MATIERES pour un nom de matériau Blender « preset[.variante][.001] » : « preset.variante » s'il existe, sinon « preset » ;
## avec var_mat (ex. "enchante") : « preset.enchante » s'il existe (sinon comme sans variante).
static func nom_preset(nom_blender: String, var_mat := "") -> String:
	var parts := nom_blender.split(".")
	var preset := parts[0]
	var v := parts[1] if parts.size() > 1 and not parts[1].is_valid_int() else ""
	if var_mat != "" and v != "" and MATIERES.has(preset + "." + v + "." + var_mat):
		return preset + "." + v + "." + var_mat
	if var_mat != "" and MATIERES.has(preset + "." + var_mat):
		return preset + "." + var_mat
	if v != "" and MATIERES.has(preset + "." + v):
		return preset + "." + v
	return preset

static func materiau(nom: String, tex: Texture2D, var_mat := "") -> ShaderMaterial:
	var p: Dictionary = MATIERES.get(nom, MATIERES.get(nom.get_slice(".", 0), MATIERES["cuir"]))
	if var_mat != "" and not MATIERES.has(nom) :
		p = p.duplicate()
		p["lueur"] = maxf(float(p.get("lueur", 0.0)), LUEUR_VARIANTE)
	if tex == null:
		tex = Palette.tex("cuir", Palette.CUIR, 4, 0.5)
	var m := Palette.materiau(tex, Vector2.ONE, p.get("teinte", Color.WHITE))
	m.shader = shader_armure() if tex.get_width() > TEX_HD else EpeesLongues.shader_matiere(false)
	if tex.get_width() > TEX_HD:
		var sh_b := shader_brillance(nom)
		if sh_b != null:
			m.shader = sh_b
	m.set_shader_parameter("tex_neige", tex)    # couleurs de sommet du glb d'alpha nul : pas de neige
	m.set_shader_parameter("neige_tient", 0.0)   # au sol : jamais la neige du monde sur les faces vers le haut (glb sans couleur de sommet inclus)
	m.set_shader_parameter("mt_boite", 0.0)
	for k in ["metal", "poli", "bord", "profondeur", "lueur"]:
		m.set_shader_parameter("mt_" + k, float(p.get(k, 0.0)))
	m.set_shader_parameter("mt_opacite", 1.0)
	m.set_shader_parameter("br_eclat", float(p.get("eclat", 1.0)))
	if p.has("spec"):
		m.set_shader_parameter("lr_spec", float(p["spec"]))
		m.set_shader_parameter("lr_exp", float(p.get("exp", 40.0)))
		m.set_shader_parameter("lr_cap", float(p.get("cap", 50.0)))
		m.set_shader_parameter("lr_col", p.get("spec_col", Color.WHITE))
		m.set_shader_parameter("lr_fresnel", float(p.get("fresnel", 0.0)))
		m.set_shader_parameter("lr_seuil", p.get("seuil", Vector2(0.3, 0.9)))
	m.set_shader_parameter("mt_reflet", p.get("reflet", Color.WHITE))
	m.set_shader_parameter("reflet_force", 0.0)
	m.set_shader_parameter("reflet_fil", 0.0)
	m.next_pass = GuerrierNordique.contour()
	m.resource_name = "armure_" + nom + ("." + var_mat if var_mat != "" else "")
	return m

## Shader des armures HD : celui des matières (EpeesLongues.shader_matiere) avec la texture de base lue AVEC mipmaps (texels
## nets au plus proche, mais plus de scintillement des atlas 1024² en mouvement) et la couche interne « profondeur » relue autour
## du MÊME texel (atlas : l'ancien décalage fixe lisait une autre pièce).
static var _shader_armure: Shader
static func shader_armure() -> Shader:
	if _shader_armure == null:
		_shader_armure = Shader.new()
		_shader_armure.code = EpeesLongues.shader_matiere(false).code \
			.replace("uniform sampler2D tex_base : source_color, filter_nearest, repeat_enable;", "uniform sampler2D tex_base : source_color, filter_nearest_mipmap, repeat_enable;") \
			.replace("uniform sampler2D tex_neige : source_color, filter_nearest, repeat_enable;", "uniform sampler2D tex_neige : source_color, filter_nearest_mipmap, repeat_enable;") \
			.replace("texture(tex_base, uv * vec2(1.0, 0.7) + vec2(0.37, 0.11) - mt_vm.xy * mt_profondeur).rgb", "texture(tex_base, uv - mt_vm.xy * mt_profondeur).rgb * vec3(0.85, 1.0, 0.9)")
	return _shader_armure

static func est_shader_armure(sh: Shader) -> bool:
	return sh == EpeesLongues.shader_matiere(false) or sh == shader_armure() or sh == shader_or() or sh == shader_metal() or sh == shader_gemme() or sh == shader_pierre(false) or sh == shader_pierre(true) or sh == shader_lourd()

# ------------------------------------------------------------------------------------------------------------- masquage
## Zones recouvertes par les pièces réellement posées ; « cape » en plus quand la pièce de tête descend sur les épaules (capuche
## à pèlerine : son bas au repos est sous CAPE_Y) : le col de fourrure et la mante du héros passent alors dessous.
func zones() -> Array:
	var z := []
	for e in EMPLACEMENTS:
		if maillage(e) != null:
			z.append(e)
	if maillage("jambes") != null:
		z.append("jambes")
	var t := maillage("tete")
	if t != null and (t.get_aabb().position.y < CAPE_Y or MASQUES_PIECE.get(porte("tete"), []).has("cape")):
		z.append("cape")
	return z

## Limites RÉELLES des pièces portées (repos) : on ne masque que ce qu'elles recouvrent (pas de seuil global : une cuirasse courte
## ou des bottes basses laissent voir le pantalon dessous).
##   ourlets : bas de la pièce de torse PAR SECTEUR autour du bassin (16, fentes comblées), interpolé selon l'angle : la cotte, le
##             pantalon et les pans du héros sont COUPÉS à cette hauteur + 2 cm (ni trou sous un ourlet qui remonte, ni étoffe qui
##             dépasse sous un ourlet bas) ; « ourlet » = le plus haut ;
##   bottes : haut des bottes, prudent = le plus BAS des points hauts par secteur autour de chaque jambe.
func limites() -> Dictionary:
	var lim := {}
	var t := maillage("torse")
	if porte("torse") in TORSES_MANCHES:
		lim["torse_x"] = TORSE_X_MANCHES
	if t != null:
		var mins := {}
		for p: Vector3 in t.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			# hors des fentes de jupe (milieu devant / derrière, comblées par les secteurs voisins)
			if absf(p.x) < 0.26 and absf(p.x) > 0.045 and p.y < 1.1:
				var k := int(floor((atan2(p.x, p.z) + PI) / TAU * SECTEURS)) % SECTEURS
				mins[k] = minf(mins.get(k, INF), p.y)
		if not mins.is_empty():
			lim["ourlet"] = (mins.values() as Array).max()
			var h := PackedFloat32Array()
			h.resize(SECTEURS)
			for k in SECTEURS:
				if mins.has(k):
					h[k] = mins[k]
					continue
				var d := 1
				while not mins.has((k + d) % SECTEURS) and not mins.has((k - d + SECTEURS) % SECTEURS) and d < SECTEURS:
					d += 1
				h[k] = maxf(mins.get((k + d) % SECTEURS, -INF), mins.get((k - d + SECTEURS) % SECTEURS, -INF))
			lim["ourlets"] = h
	var b := maillage("pieds")
	if b != null:
		var maxs := {}
		for p: Vector3 in b.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if p.y > 0.7:
				continue
			var cx := 0.114 * signf(p.x)
			var k := int(floor((atan2(p.x - cx, p.z - 0.03) + PI) / TAU * 8.0)) + (100 if p.x > 0 else 0)
			maxs[k] = maxf(maxs.get(k, -INF), p.y)
		var h := INF
		for k in maxs:
			h = minf(h, maxs[k])
		if h < INF:
			lim["bottes"] = h
			lim["bottes_max"] = (maxs.values() as Array).max()
	return lim

## Cotte de mailles du héros (grise, damier) visible au coude et aux manchettes sous les armures de cuir / fourrure / os : teinte en cuir
## sombre (aucun jour gris entre la manche et la manchette).
const TORSES_COTTE_TEINTE := ["armure_cuir", "armure_fourrure", "cuirasse_os"]
static var _bras_teinte: ShaderMaterial
## Bras nus / manches de maille du maillage « peau » : seulement entre |x| 0,40 et 0,60 du héros (coude et haut de l'avant-bras) ; le reste
## (visage, cou, mains) n'est pas touché.
static func _doublure_bras() -> ShaderMaterial:
	if _bras_teinte == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode cull_disabled;
varying float lx;
void vertex() { lx = abs(VERTEX.x); }
void fragment() {
	if (lx < 0.395 || lx > 0.60) { discard; }
	ALBEDO = vec3(0.30, 0.20, 0.12);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}"""
		_bras_teinte = ShaderMaterial.new()
		_bras_teinte.shader = sh
	return _bras_teinte

static var _cotte_teinte: ShaderMaterial
static func _doublure_cotte() -> ShaderMaterial:
	if _cotte_teinte == null:
		_cotte_teinte = materiau("cuir", null)
		_cotte_teinte.next_pass = null
		_cotte_teinte.set_shader_parameter("tex_neige", _cotte_teinte.get_shader_parameter("tex_base"))
	return _cotte_teinte

## Opti 2026-11-20 (persos_anim) : une pièce du corps ENTIÈREMENT recouverte garde des surfaces réduites au triangle sans aire [0, 0, 0]
## (index des matériaux surchargés) : invisible, mais un appel de dessin par surface (et par passe d'ombre, et par contour next_pass).
## On la cache tant qu'elle est vide (méta « cache_vide »), on la remontre dès qu'elle a de nouveau des triangles. Rendu identique.
## --sans-opti-pieces-vides : comportement d'avant.
static var opti_vides := not OS.get_cmdline_user_args().has("--sans-opti-pieces-vides")
static var _vides := {}      # id du maillage -> vrai s'il n'a aucun triangle avec de l'aire

static func sans_aire(m: Mesh) -> bool:
	if m == null:
		return false
	var id := m.get_instance_id()
	if _vides.has(id):
		return _vides[id]
	var vide := m.get_surface_count() > 0
	for s in m.get_surface_count():
		if not vide:
			break
		var a := m.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if ix.is_empty():
			vide = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 0
			continue
		for t in range(0, ix.size() - 2, 3):
			if ix[t] != ix[t + 1] or ix[t] != ix[t + 2]:
				vide = false
				break
	_vides[id] = vide
	return vide

func _cacher_si_vide(mi: MeshInstance3D) -> void:
	if not opti_vides:
		return
	var vide := sans_aire(mi.mesh)
	if vide and mi.visible:
		mi.visible = false
		mi.set_meta("cache_vide", true)
	elif not vide and mi.get_meta("cache_vide", false):
		mi.visible = true
		mi.remove_meta("cache_vide")

func _masquer() -> void:
	var z := zones()
	var lim := limites()
	var cle_z := ",".join(z) + "|" + str(lim)
	var ch := maillage("jambes")
	if ch != null:
		var orig_ch: Mesh = ch.get_meta("maillage_origine")
		if lim.has("bottes"):
			var cle_ch := "%d|bottes|%.3f" % [orig_ch.get_instance_id(), lim["bottes"]]
			if not _filtres.has(cle_ch):
				var a := orig_ch.surface_get_arrays(0)
				var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				a = _couper(a, ix, float(lim["bottes"]) - 0.02, INF)
				var m := ArrayMesh.new()
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
				m.surface_set_material(0, orig_ch.surface_get_material(0))
				_filtres[cle_ch] = m
			ch.mesh = _filtres[cle_ch]
		else:
			ch.mesh = orig_ch
	for mi: MeshInstance3D in squelette.find_children("*", "MeshInstance3D", false, false):
		if mi.has_meta("armure_id"):
			continue
		var nom := String(mi.name)
		if nom.begins_with("Hair_Long"):
			if not _cheveux_visibles.has(mi):
				_cheveux_visibles[mi] = mi.visible
			mi.visible = bool(_cheveux_visibles[mi]) and not z.has("tete")
		if not mi.visible and not _originaux.has(mi):
			continue
		if not _originaux.has(mi):
			_originaux[mi] = mi.mesh
		if nom in ["tunique", "brassards", "accessoires", "mante", "pantalon"]:
			if not _mats_originaux.has(mi):
				_mats_originaux[mi] = mi.material_override
			mi.material_override = _doublure_cotte() if base_de(porte("torse")) in TORSES_COTTE_TEINTE else _mats_originaux[mi]
		elif nom == "peau":
			mi.material_overlay = _doublure_bras() if base_de(porte("torse")) in TORSES_COTTE_TEINTE else null
		var orig: Mesh = _originaux[mi]
		if z.is_empty() or not _concerne(nom, z):
			mi.mesh = orig
			_cacher_si_vide(mi)
			if nom == "tunique":
				_doubler_manches(mi, false)
			continue
		var cle := "%d|%s" % [orig.get_instance_id(), cle_z]
		if not _filtres.has(cle):
			_filtres[cle] = _filtrer(orig, nom, z, lim)
		mi.mesh = _filtres[cle]
		_cacher_si_vide(mi)
		if nom == "tunique":
			_doubler_manches(mi, z.has("torse") and not (porte("torse") in TORSES_MANCHES))

## Précieuses v3b : sous une pièce de torse SANS manche de mailles, ce qui reste de la cotte du héros (manche entre la coupe et la
## manchette) se voyait au coude comme un damier clair. On le teinte en doublure de cuir sombre (la maille y reste en relief discret).
static var _tex_dbl: ImageTexture
## Doublure de cuir sombre : texture quasi unie (4 tons très proches, sans motif de maille) en 8 x 8 texels.
static func _tex_doublure() -> ImageTexture:
	if _tex_dbl == null:
		var im := Image.create(8, 8, true, Image.FORMAT_RGBA8)
		var tons := [Color(0.20, 0.14, 0.10), Color(0.22, 0.15, 0.11), Color(0.18, 0.13, 0.09), Color(0.21, 0.15, 0.10)]
		for y in 8:
			for x in 8:
				im.set_pixel(x, y, tons[(x * 3 + y * 5 + (x ^ y)) % 4])
		im.generate_mipmaps()
		_tex_dbl = ImageTexture.create_from_image(im)
	return _tex_dbl

func _doubler_manches(mi: MeshInstance3D, actif: bool) -> void:
	if not actif and not mi.has_meta("doublure_orig"):
		return
	if not mi.has_meta("doublure_orig"):
		mi.set_meta("doublure_orig", mi.material_override)
	var base: Material = mi.get_meta("doublure_orig")
	if not actif:
		mi.material_override = base
		return
	if base is ShaderMaterial:
		var m := (base as ShaderMaterial).duplicate() as ShaderMaterial
		m.set_shader_parameter("tex_base", _tex_doublure())
		m.set_shader_parameter("teinte", Color(1, 1, 1))
		m.set_shader_parameter("saturation", 1.0)
		mi.material_override = m

## Hauteur de l'ourlet (pièce de torse) au-dessus du point p (interpolée entre secteurs).
static func ourlet_en(lim: Dictionary, p: Vector3) -> float:
	if not lim.has("ourlets"):
		return float(lim.get("ourlet", TORSE_PANTALON_Y))
	var h: PackedFloat32Array = lim["ourlets"]
	var f := (atan2(p.x, p.z) + PI) / TAU * SECTEURS - 0.5
	var k0 := int(floor(f))
	var t := f - k0
	return lerpf(h[posmod(k0, SECTEURS)], h[posmod(k0 + 1, SECTEURS)], t)

static func _concerne(nom: String, z: Array) -> bool:
	match nom:
		"tunique":
			return z.has("torse") or z.has("mains") or z.has("jambes")
		"mante", "Hair_Long":
			return z.has("torse") or z.has("cape")
		"brassards", "peau":
			return z.has("mains")
		"bottes":
			return z.has("pieds")
		"pantalon":
			return z.has("pieds") or z.has("torse") or z.has("jambes")
		"accessoires":
			return true
	return false

static func _dans(r: Rect2i, u: Vector2) -> bool:
	return u.x >= r.position.x and u.y >= r.position.y and u.x < r.end.x and u.y < r.end.y

## true si le triangle (centre c au repos, centre UV u en texels de l'atlas des accessoires) est recouvert.
static func recouvert(nom: String, surface: int, c: Vector3, u: Vector2, z: Array, haut := -INF, x_min := INF, bas := INF, lim := {}) -> bool:
	if haut == -INF:
		haut = c.y
	if x_min == INF:
		x_min = absf(c.x)
	if bas == INF:
		bas = c.y
	var ourlet: float = lim.get("ourlet", TORSE_PANTALON_Y)
	var h_bottes: float = lim.get("bottes", PIEDS_Y_ACC)
	if z.has("mains") and absf(c.x) > MAINS_X and nom in ["tunique", "brassards", "peau", "accessoires"]:
		return true
	if z.has("pieds"):
		# seulement les triangles ENTIÈREMENT sous le haut des bottes portées
		if nom == "bottes":
			return true     # les bottes du héros disparaissent entièrement sous les bottes portées (sinon la semelle et la cheville percent)
		if nom == "pantalon" and haut < h_bottes - 0.015:
			return true
		if nom == "accessoires" and surface == 0 and (haut < h_bottes - 0.005 or (bas < h_bottes - 0.02 and c.y < h_bottes + 0.02)):
			return true     # revers fourrés des bottes du héros : y compris ceux qui dépassent juste au-dessus des bottes portées
		if nom == "accessoires" and surface == 1 and haut < float(lim.get("bottes_max", h_bottes)) - 0.005:
			return true     # pointe des pans (tabard) qui pend entre des bottes hautes
	var acc := nom == "accessoires" and surface == 0
	var oeil := acc and _dans(GuerrierTextures.R_OEIL, u)
	var casque := acc and (_dans(GardienTextures.R_CASQUE, u) or _dans(GardienTextures.R_BANDEAU, u))
	var camail := acc and _dans(GuerrierTextures.R_PLASTRON, u) and c.y > CAMAIL_Y
	if z.has("tete") and nom == "accessoires" and not oeil and (casque or camail or c.y > TETE_Y):
		return true
	if z.has("cape"):
		if nom == "mante":
			return true
		if acc and not oeil and not casque and c.y > 1.36 and c.y < TETE_Y and absf(c.x) < 0.34:
			return true     # col de fourrure, fibules, haut des épaulières : sous la pèlerine de la capuche
		if nom == "accessoires" and surface == 1 and c.z < 0.0:
			return true     # pèlerine du héros (dos) : elle passait à travers la pèlerine de la capuche
	if z.has("jambes"):
		# chausses portées : pantalon, cotte (hors manches) et pans du héros entièrement retirés
		if nom == "pantalon":
			return true
		# cotte et pans du héros : entièrement retirés sous une pièce de torse ; avec des jambières SEULES, seulement ce qui descend sur
		# les jambes (sous JAMBES_Y, haut des chausses) : la tenue du héros au-dessus reste
		var sous := z.has("torse") or bas < JAMBES_Y
		if sous and nom == "tunique" and x_min < float(lim.get("torse_x", TORSE_X)):
			return true
		if acc and haut < PIEDS_Y_ACC - 0.005:
			return true     # revers fourrés des bottes du héros : sous les chausses (les os et le verre descendent jusqu'à la cheville)
		if sous and acc and not oeil and not casque and not camail and c.y > 0.40 and c.y < TETE_Y and absf(c.x) < 0.45:
			return true
	if z.has("torse"):
		if camail:
			return true     # camail du casque de base : il tombe sur le col et traverserait le haut de la pièce de torse (nuque)
		if nom == "pantalon" and bas > ourlet_en(lim, c) + 0.035:
			return true     # pantalon ENTIÈREMENT sous la pièce de torse (hanches) : il passerait au travers quand la cuisse se lève
		if nom == "tunique" and x_min < float(lim.get("torse_x", TORSE_X)) and bas > ourlet_en(lim, c) + 0.035:     # sous la pièce ; la jupe de mailles sous une cuirasse courte reste
			return true
		if nom == "mante":
			return true
		if nom == "Hair_Long" and c.y < TORSE_CHEVEUX_Y:
			return true
		if nom == "accessoires":
			if surface == 1:
				return true
			if not oeil and not casque and not camail and bas > maxf(0.40, ourlet_en(lim, c) + 0.01) and c.y < TETE_Y and absf(c.x) < 0.45:
				return true
	return false

## Copie du maillage sans les triangles recouverts (mêmes surfaces, mêmes sommets : les matériaux surchargés restent valables).
static func _filtrer(orig: Mesh, nom: String, z: Array, lim := {}) -> ArrayMesh:
	var m := ArrayMesh.new()
	# formes (poings du joueur de base) gardées : sans elles, la main restait ouverte sur l'épée dès qu'une armure filtrait la peau
	var formes: int = orig.get_blend_shape_count() if orig is ArrayMesh else 0
	for k in formes:
		m.add_blend_shape((orig as ArrayMesh).get_blend_shape_name(k))
	if formes > 0:
		m.blend_shape_mode = (orig as ArrayMesh).blend_shape_mode
	for s in orig.get_surface_count():
		var a := orig.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var atlas := Vector2(GuerrierTextures.ATLAS) if s == 0 else Vector2(GuerrierTextures.DECOUPES)
		var garde := PackedInt32Array()
		if nom == "pantalon" and (z.has("torse") or z.has("pieds")) and not z.has("jambes"):
			# pantalon : COUPÉ exactement aux bords des pièces (ses grands triangles traversaient l'ourlet ; les masquer entiers
			# laissait voir le fond à travers la cuisse) : on garde la tranche entre le haut des bottes et le bas de la pièce de torse
			var bas_g: float = lim.get("bottes", PIEDS_Y) - 0.02 if z.has("pieds") else -INF
			var haut_g: float = (0.02 if lim.has("ourlets") else float(lim.get("ourlet", TORSE_PANTALON_Y)) + 0.03) if z.has("torse") else INF
			a = _couper(a, idx, bas_g, haut_g, lim)
			if (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 0, 0])
			# lot V : avec des formes (joueur de base), la surface doit fournir TOUTES les formes, sinon le moteur la refuse
			# (« p_blend_shapes.size() != blend_shapes.size() ») : le pantalon disparaissait et les surfaces suivantes se décalaient
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, _formes_surface(orig, m, s, a, formes))
			m.surface_set_material(s, orig.surface_get_material(s))
			continue
		var a_couper := PackedInt32Array()
		var coupe_tunique := nom == "tunique" and z.has("torse") and not z.has("jambes")
		var torse_x: float = lim.get("torse_x", TORSE_X)
		var coupe_acc := nom == "accessoires" and s == 0 and z.has("torse") and lim.has("ourlets") and not z.has("jambes")
		for t in range(0, idx.size() - 2, 3):
			var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
			if coupe_tunique and minf(absf(v[idx[t]].x), minf(absf(v[idx[t + 1]].x), absf(v[idx[t + 2]].x))) < torse_x and not (z.has("mains") and absf(c.x) > MAINS_X):
				# cotte sous la pièce de torse : coupée à l'ourlet réel (la jupe de mailles reste sous une cuirasse courte)
				a_couper.append_array([idx[t], idx[t + 1], idx[t + 2]])
				continue
			var u := Vector2.ZERO
			if not uv.is_empty():
				u = (uv[idx[t]] + uv[idx[t + 1]] + uv[idx[t + 2]]) / 3.0 * atlas
			if coupe_acc and absf(c.x) < 0.45 and c.y < 1.2 and c.y > 0.40 and not _dans(GuerrierTextures.R_OEIL, u) \
					and minf(v[idx[t]].y, minf(v[idx[t + 1]].y, v[idx[t + 2]].y)) <= ourlet_en(lim, c) + 0.01 \
					and not (z.has("pieds") and maxf(v[idx[t]].y, maxf(v[idx[t + 1]].y, v[idx[t + 2]].y)) < float(lim.get("bottes", -INF)) - 0.005):
				a_couper.append_array([idx[t], idx[t + 1], idx[t + 2]])     # surcot, pans : coupés à l'ourlet réel
				continue
			var ys := [v[idx[t]].y, v[idx[t + 1]].y, v[idx[t + 2]].y]
			if not recouvert(nom, s, c, u, z, ys.max(), minf(absf(v[idx[t]].x), minf(absf(v[idx[t + 1]].x), absf(v[idx[t + 2]].x))), ys.min(), lim):
				garde.append(idx[t])
				garde.append(idx[t + 1])
				garde.append(idx[t + 2])
		if not a_couper.is_empty():
			a = _couper(a, a_couper, -INF, (0.01 if coupe_acc else 0.02) if lim.has("ourlets") else float(lim.get("ourlet", TORSE_PANTALON_Y)) + 0.02, lim)
			var ic: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			garde.append_array(ic)
		if garde.is_empty():
			garde = PackedInt32Array([0, 0, 0])     # surface gardée (index des matériaux surchargés), sans aire
		a[Mesh.ARRAY_INDEX] = garde
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, _formes_surface(orig, m, s, a, formes))
		m.surface_set_material(s, orig.surface_get_material(s))
	return m

## Découpe des triangles par les plans horizontaux y = bas et y = haut (on garde l'entre-deux) ; sommets créés interpolés (position,
## normale, tangente, couleur, UV, poids d'os mêlés et renormalisés).
## Formes (blend shapes) de la surface `s` filtrée (tableaux `a`) : celles de l'original si les sommets sont les mêmes, sinon des
## formes neutres (= base) — sommets ajoutés par une coupe, formes abandonnées (pas sur la peau). [] sans formes.
static func _formes_surface(orig: Mesh, m: ArrayMesh, s: int, a: Array, formes: int) -> Array:
	if formes <= 0:
		return []
	var fa: Array = orig.surface_get_blend_shape_arrays(s)
	if fa.size() == formes and (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == (fa[0][Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		return fa
	fa = []
	for k in formes:       # une surface doit fournir toutes les formes : formes neutres (= base)
		var neutre: Array = []
		neutre.resize(Mesh.ARRAY_MAX)
		if m.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE:    # décalages nuls
			var zv := PackedVector3Array(); zv.resize((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			neutre[Mesh.ARRAY_VERTEX] = zv
		else:
			neutre[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
			neutre[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
			neutre[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]
		fa.append(neutre)
	return fa

static func _couper(a: Array, idx: PackedInt32Array, bas: float, haut: float, lim := {}) -> Array:
	var v: PackedVector3Array = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var n: PackedVector3Array = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate() if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var tg: PackedFloat32Array = (a[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate() if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var col: PackedColorArray = (a[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate() if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var uv: PackedVector2Array = (a[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate() if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var uv2: PackedVector2Array = (a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).duplicate() if a[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
	var bo: PackedInt32Array = (a[Mesh.ARRAY_BONES] as PackedInt32Array).duplicate() if a[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var we: PackedFloat32Array = (a[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).duplicate() if a[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var nv0 := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var nb := bo.size() / maxi(nv0, 1)
	var cache := {}
	var mi_ := func(i: int, j: int, t: float) -> int:
		var cle := Vector3(mini(i, j), maxi(i, j), snappedf(t if i < j else 1.0 - t, 0.0001))
		if cache.has(cle):
			return cache[cle]
		v.append(v[i].lerp(v[j], t))
		if not n.is_empty():
			n.append(n[i].lerp(n[j], t).normalized())
		if not tg.is_empty():
			for k in 4:
				tg.append(lerpf(tg[i * 4 + k], tg[j * 4 + k], t))
		if not col.is_empty():
			col.append(col[i].lerp(col[j], t))
		if not uv.is_empty():
			uv.append(uv[i].lerp(uv[j], t))
		if not uv2.is_empty():
			uv2.append(uv2[i].lerp(uv2[j], t))
		if nb > 0:
			var d := {}
			for k in nb:
				d[bo[i * nb + k]] = float(d.get(bo[i * nb + k], 0.0)) + we[i * nb + k] * (1.0 - t)
				d[bo[j * nb + k]] = float(d.get(bo[j * nb + k], 0.0)) + we[j * nb + k] * t
			var paires := []
			for b in d:
				paires.append([d[b], b])
			paires.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var somme := 0.0
			for k in mini(nb, paires.size()):
				somme += paires[k][0]
			for k in nb:
				bo.append(paires[k][1] if k < paires.size() else 0)
				we.append(paires[k][0] / maxf(somme, 1e-6) if k < paires.size() else 0.0)
		cache[cle] = v.size() - 1
		return v.size() - 1
	var sortie := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var poly: Array = [idx[t], idx[t + 1], idx[t + 2]]
		for plan in [[bas, 1.0], [haut, -1.0]]:     # garder y >= bas, puis y <= haut (haut : + ourlet réel par secteur si lim)
			var h: float = plan[0]
			if is_inf(h) or poly.is_empty():
				continue
			var sg: float = plan[1]
			var parsecteur := sg < 0.0 and lim.has("ourlets")
			var res := []
			for k in poly.size():
				var i: int = poly[k]
				var j: int = poly[(k + 1) % poly.size()]
				var hi_ := ourlet_en(lim, v[i]) + h if parsecteur else h
				var hj_ := ourlet_en(lim, v[j]) + h if parsecteur else h
				var di := (v[i].y - hi_) * sg
				var dj := (v[j].y - hj_) * sg
				if di >= 0.0:
					res.append(i)
				if (di >= 0.0) != (dj >= 0.0):
					res.append(mi_.call(i, j, di / (di - dj)))
			poly = res
		for k in range(1, poly.size() - 1):
			sortie.append(poly[0])
			sortie.append(poly[k])
			sortie.append(poly[k + 1])
	var b := a.duplicate()
	b[Mesh.ARRAY_VERTEX] = v
	if not n.is_empty(): b[Mesh.ARRAY_NORMAL] = n
	if not tg.is_empty(): b[Mesh.ARRAY_TANGENT] = tg
	if not col.is_empty(): b[Mesh.ARRAY_COLOR] = col
	if not uv.is_empty(): b[Mesh.ARRAY_TEX_UV] = uv
	if not uv2.is_empty(): b[Mesh.ARRAY_TEX_UV2] = uv2
	if nb > 0:
		b[Mesh.ARRAY_BONES] = bo
		b[Mesh.ARRAY_WEIGHTS] = we
	b[Mesh.ARRAY_INDEX] = sortie
	return b

# ------------------------------------------------------------------------------------------------------------- 1re personne
## Gants / gantelets en 1re personne (v2, 2026-11-03) : les bras FPS d'origine (bras_fps.glb : mains aux doigts lisibles, plaques sur le dos
## de la main et les phalanges, brassards) GARDENT leur géométrie, donc leur emprise à l'écran (le modèle porté de la 3e personne, essayé en v1,
## était énorme à cette distance). Seules leurs matières changent, selon la famille de la paire équipée :
##   gant (ab_gant)          : cuir, maille ou étoffe de la matière ;
##   plaques (ab_metal, ab_fer) : plaques de la matière (acier gris clair, verre vert-cristal, obsidienne à veines de magma, or…), avec le
##                              shader de brillance du preset (shader_brillance) ;
##   brassards (ab_cuir, ab_tresse, ab_fourrure) : teinte seulement.
## Les textures sont repeintes depuis celles d'AvantBras (le relief peint reste : la luminance passe dans la rampe de la matière).
## Shaders des bras : double face (comme les ab_*), sans contour.
const FPS_LUEUR := 0.6
const FPS_ECLAT := 1.0
## famille -> {"gant": [motif, rampe, preset, brillance], "plaque": [...]} ; motif "cuir" | "maille" ; rampe = couleurs sombre -> claire.
const FPS_STYLES := {
	"fer": {"gant": ["maille", ["#2a2929", "#4a4846", "#6e6a66", "#938e88", "#b8b2aa"], "fer", 0.4],
		"plaque": ["plaque", ["#2a2927", "#4a4744", "#726e69", "#9b968f", "#c4beb5"], "fer", 0.55]},
	"acier": {"gant": ["maille", ["#363b42", "#5b626b", "#7f8790", "#a0a8b0", "#c4cbd1"], "acier", 0.6],
		"plaque": ["plaque", ["#3a4048", "#626972", "#8a919a", "#adb4bc", "#d2d8de"], "acier", 0.9]},
	"verre": {"gant": ["cuir", ["#0e2a1a", "#184a2e", "#26704a", "#3a9a66", "#58c488"], "cuir", 0.1],
		"plaque": ["plaque", ["#0c4a2a", "#1f8a52", "#3fd08a", "#98f4c4", "#e6fff2"], "verre", 1.0]},
	"obsidienne": {"gant": ["cuir", ["#030204", "#0a090d", "#15131b", "#221e2a", "#2f2a3a"], "cuir", 0.1],
		"plaque": ["obsidienne", ["#050408", "#0f0d14", "#1c1824", "#2e2938", "#463f55"], "obsidienne", 0.9]},
	"or": {"gant": ["maille", ["#0a1030", "#14204a", "#1f3070", "#2c4294", "#3a56b8"], "tissu", 0.2],
		"plaque": ["plaque", ["#5a3f10", "#a4741c", "#d9a52e", "#f3cf5c", "#fff0a8"], "or", 0.9]},
	"rubis": {"gant": ["cuir", ["#150608", "#2a0c10", "#45141a", "#65202a", "#85303a"], "cuir", 0.1],
		"plaque": ["plaque", ["#2a060a", "#6a1018", "#b02430", "#e8505a", "#ffb0a8"], "plaque_rubis", 1.0]},
	"saphir": {"gant": ["cuir", ["#050c1c", "#0a1a38", "#122c5a", "#1c4488", "#2c60b4"], "cuir", 0.1],
		"plaque": ["plaque", ["#061430", "#0e3a7a", "#2a6ad0", "#7ab0f0", "#d8ecff"], "plaque_saphir", 1.0]},
}
static var _fps_mats := {}      # "famille|rôle" -> ShaderMaterial
static var _fps_double := {}    # Shader -> même shader en double face

func _habiller_fps() -> void:
	if mains == null or not is_instance_valid(mains):
		return
	var bras: Node = mains.get("bras")
	if bras == null:
		return
	var id := equipement.objet_a("mains") if equipement != null else ""
	if not a_modele(id):
		id = ""
	_fps_id = id
	# remettre les matières d'origine
	for k in _fps_origine:
		var mi: MeshInstance3D = k[0]
		if is_instance_valid(mi):
			mi.set_surface_override_material(k[1], _fps_origine[k])
	_fps_origine.clear()
	if id == "":
		return
	var mats := materiaux_fps(id)
	for mi: MeshInstance3D in bras.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var nom := m.resource_name.get_slice(".", 0) if m else ""
			if mats.has(nom):
				_fps_origine[[mi, s]] = mi.get_surface_override_material(s)
				mi.set_surface_override_material(s, mats[nom])

static func _double_face(sh: Shader) -> Shader:
	if not _fps_double.has(sh):
		var d := Shader.new()
		d.code = sh.code.replace("render_mode ", "render_mode cull_disabled, ")
		_fps_double[sh] = d
	return _fps_double[sh]

## Texture 64² d'un rôle (« gant », « plaque ») : luminance de la texture d'origine d'AvantBras passée dans la rampe de la matière ; alpha = brillance.
static func _texture_fps(source: String, motif: String, rampe: Array, brillance: float) -> ImageTexture:
	var cols: Array = rampe.map(func(h: String) -> Color: return Color(h))
	var src := AvantBras.peindre(source)
	var img := Image.create(AvantBras.T, AvantBras.T, false, Image.FORMAT_RGBA8)
	for y in AvantBras.T:
		for x in AvantBras.T:
			var k := clampf((src.get_pixel(x, y).get_luminance() - 0.06) / 0.55, 0.0, 1.0)
			var a := brillance
			if motif == "maille":
				var bx := (x + 2 * ((y / 4) % 2)) % 4
				var by := y % 4
				var bord := bx == 0 or bx == 3 or by == 0 or by == 3
				k = clampf(k * 0.45 + (0.55 if bord else 0.12), 0.0, 1.0)
				a = brillance * (1.0 if bord else 0.4)
			var c: Color = AvantBras._rampe(cols, k, 9)
			if motif == "obsidienne" and AvantBras._fbm(x, y, 77) > 0.74:
				c = Color("#e0561c").lerp(Color("#ffb060"), AvantBras._h(x, y, 3))     # veine de magma
				a = 1.0
			c.a = a
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func _materiau_fps(famille: String, role: String) -> ShaderMaterial:
	var cle := famille + "|" + role
	if _fps_mats.has(cle):
		return _fps_mats[cle]
	var st: Array = FPS_STYLES[famille][role]
	var source := "gant" if role == "gant" else "metal"
	var tex := _texture_fps(source, String(st[0]), st[1], float(st[3]))
	var nom := String(st[2])
	var m := materiau(nom, tex)
	m.next_pass = null
	var sh: Shader = shader_brillance(nom)
	if sh == null:
		sh = shader_armure()
	m.shader = _double_face(sh)
	for k: Array in [["mt_lueur", FPS_LUEUR], ["br_eclat", FPS_ECLAT]]:
		var v: Variant = m.get_shader_parameter(k[0])
		if v is float:
			m.set_shader_parameter(k[0], float(v) * float(k[1]))
	m.resource_name = "fps_" + cle
	_fps_mats[cle] = m
	return m

## Matières des bras FPS pour une paire de gants portée : texture et matière du glb, tons de la pièce (gants, revers, plaques).
static func materiaux_fps(id: String) -> Dictionary:
	var famille := id.get_slice("_", 1)
	# bras FPS aux UV propres et répétées : on garde leurs textures, teintées vers la matière portée
	var d := {}
	var teintes := {
		"cuir": [Color(1.0, 0.78, 0.6), Color(0.95, 0.8, 0.66), Color(0.8, 0.7, 0.6)],
		"fourrure": [Color(0.95, 0.8, 0.64), Color(1.25, 1.18, 1.05), Color(0.8, 0.7, 0.6)],
		"os": [Color(0.55, 0.5, 0.48), Color(0.62, 0.55, 0.5), Color(1.35, 1.25, 1.05)],
		# gantelets des armures lourdes (rpg/armures_lourdes) : gant de cuir sombre sous les lames, plaques claires
		"fer": [Color(0.5, 0.48, 0.47), Color(0.6, 0.56, 0.52), Color(1.05, 1.05, 1.1)],
		"acier": [Color(0.56, 0.6, 0.68), Color(0.66, 0.66, 0.7), Color(1.2, 1.24, 1.32)],
		"hrafn": [Color(0.78, 0.36, 0.3), Color(0.7, 0.42, 0.36), Color(1.1, 1.1, 1.15)],   # cuir rouge sombre, ongles d'acier
		"verre": [Color(0.95, 0.76, 0.58), Color(0.42, 0.62, 0.46), Color(0.55, 1.25, 0.72)],
		"obsidienne": [Color(0.3, 0.29, 0.33), Color(0.34, 0.32, 0.36), Color(0.42, 0.4, 0.46)],
		"or": [Color(1.25, 1.02, 0.62), Color(0.45, 0.5, 0.85), Color(1.35, 1.1, 0.65)],
		"rubis": [Color(0.55, 0.34, 0.33), Color(1.1, 0.36, 0.4), Color(0.95, 0.3, 0.36)],
		"saphir": [Color(0.42, 0.48, 0.62), Color(0.46, 0.66, 1.15), Color(0.42, 0.6, 1.1)],
	}
	var t: Array = teintes.get(famille, teintes["cuir"])
	var ab := AvantBras.materiaux()
	for k in FPS_GANTS:
		d[k] = _teinter(ab[k], t[0])
	for k in FPS_BRASSARD:
		d[k] = _teinter(ab[k], t[1])
	for k in FPS_PLAQUES:
		d[k] = _teinter(ab[k], t[2])
	if FPS_STYLES.has(famille):      # matière HD : gant et plaques repeints (les brassards gardent la teinte)
		for k in FPS_GANTS:
			d[k] = _materiau_fps(famille, "gant")
		for k in FPS_PLAQUES:
			d[k] = _materiau_fps(famille, "plaque")
		d["ab_cuir"] = _materiau_fps(famille, "plaque")      # brassard : plaque de la matière (la fourrure du bord garde sa teinte)
		d["ab_tresse"] = _materiau_fps(famille, "plaque")
	return d

static func _teinter(m: ShaderMaterial, c: Color) -> ShaderMaterial:
	var m2 := m.duplicate() as ShaderMaterial
	var t0: Variant = m.get_shader_parameter("teinte")
	m2.set_shader_parameter("teinte", (t0 if t0 is Color else Color.WHITE) * c)
	return m2
