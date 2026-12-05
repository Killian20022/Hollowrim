#!/usr/bin/env bash
# Enchaîne tous les outils/test_*.gd SANS FENÊTRE (--headless) et affiche un résumé OK/ÉCHEC + durée.
#   bash outils/tous_les_tests.sh [motif]      ex. bash outils/tous_les_tests.sh dragon   (seulement test_*dragon*)
#   Variables : GODOT (exécutable), TEMPS_MAX (secondes par test, défaut 240), AVEC_FENETRE=1 (ajoute les tests qui exigent
#   une fenêtre : test_biome comparer, test_menus, test_gel_cache_persos), JOURNAUX=<dossier> (défaut captures/tests : un .log par test).
#   AVEC_BANC=1 : ajoute le banc de perf à seuils (fenêtre hors écran, ~1 h 15 à 2 h ; outils/banc_perf.sh + banc_perf.gd, docs/BANC_PERF.md).
# Verdict : code de sortie 0, aucune « SCRIPT ERROR » et aucun « ÉCHEC » (ni « ECHECS : n » avec n>0) dans la sortie.
# RELEVÉ (lot T, audit 2026-12-03) : chaque ligne du résumé porte [SE n ERR n WARN n FUITE n RID n ORPH n] = lignes « SCRIPT ERROR »,
#   « ERROR: » du moteur, « WARNING: », « ObjectDB instances leaked », « RID allocations of type … leaked », « orphan » du journal du test ;
#   même relevé dans $JOURNAUX/releve_suite.csv. Sans STRICT, le verdict est INCHANGÉ (les ERROR: et fuites sont seulement comptés).
#   STRICT=1 : un test échoue aussi sur toute « ERROR: » du moteur absente de la liste blanche outils/erreurs_moteur_connues.txt
#   (une expression régulière étendue par ligne, # = commentaire) ; STRICT=2 : en plus sur les fuites à la sortie (ObjectDB / RID).
#   (« SCRIPT ERROR » fait échouer un test dans TOUS les modes, depuis toujours.)
#   SUITE=etendue : ajoute les tests hors suite qui tournent sans fenêtre et en un seul processus (TESTS_ETENDUS) ;
#   SUITE=hors : seulement ceux-là. Les tests à 2 instances (outils/test_*.sh, test_tout_reseau.sh) et à fenêtre restent à part
#   (liste : technical_audit/lots/LOT_T.md). HORODATE=1 : journaux dans $JOURNAUX/<date_heure>/ (rien d'écrasé).
# MONDE LÉGER (lot L, technical_audit/lots/LOT_L.md) : les tests marqués « --monde=leger » ne bâtissent que le socle du monde (terrain,
#   joueur, interface, dialogue, quêtes) + les sous-systèmes de « --construire=… » ; ~20-45 s de moins chacun. N'y passer un test
#   qu'après preuve (mêmes vérifications, même verdict, échec provoqué détecté) ; jamais un test dont l'objet est le monde lui-même.
# --fixed-fps 60 : la simulation tourne aussi vite que possible (au lieu du temps réel : test_degats_sanctuaire > 240 s → ~55 s).
# Tous les lancements portent des arguments (« -- … ») : le jeu écrit alors user://sauvegarde_test_<dossier>.json (un par worktree), jamais la vraie partie.
# Code de sortie du script : nombre de tests en échec.
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -w "$ICI")"
LOGS="${JOURNAUX:-$ICI/captures/tests}"; [[ -n "${HORODATE:-}" ]] && LOGS="$LOGS/$(date +%Y%m%d_%H%M%S)"; mkdir -p "$LOGS"
LISTE_BLANCHE="$ICI/outils/erreurs_moteur_connues.txt"
# motifs actifs de la liste blanche dans un fichier temporaire (une substitution <(…) dans $(…) se lit parfois VIDE sous WSL)
LB_MOTIFS="$(mktemp)"; trap 'rm -f "$LB_MOTIFS"' EXIT
[[ -f "$LISTE_BLANCHE" ]] && grep -vE '^\s*(#|$)' "$LISTE_BLANCHE" > "$LB_MOTIFS"
CSV="$LOGS/releve_suite.csv"; [[ -f "$CSV" ]] || echo "test,statut,duree_s,script_error,error,warning,objectdb_leaked,rid_leaked,orphan,error_hors_liste" > "$CSV"
# relevé d'un journal : « se err warn fuite rid orph hors_liste »
releve_journal() {
	local f="$1" se err warn fu rid orph hl=0
	se=$(grep -ac "SCRIPT ERROR" "$f"); err=$(grep -ac "^ERROR:" "$f"); warn=$(grep -ac "^WARNING:" "$f")
	# fuites À LA SORTIE (STRICT=2) : ObjectDB, « resources still in use at exit », « Pages in use exist at exit » ; RID compté à part
	fu=$(grep -acE "ObjectDB instances leaked|resources still in use at exit|Pages in use exist at exit" "$f"); rid=$(grep -ac "RID allocations of type" "$f"); orph=$(grep -aci "orphan" "$f")
	if [[ $err -gt 0 ]]; then   # STRICT=1 : ERROR: hors liste blanche ET hors fuites de sortie (celles-ci relèvent de STRICT=2)
		local sortie_re='RID allocations of type|resources still in use at exit|Pages in use exist at exit|ObjectDB instances leaked'
		if [[ -s "$LB_MOTIFS" ]]; then
			hl=$(grep -a "^ERROR:" "$f" | grep -avE "$sortie_re" | grep -cavEf "$LB_MOTIFS")
		else hl=$(grep -a "^ERROR:" "$f" | grep -cavE "$sortie_re"); fi
	fi
	echo "$se $err $warn $fu $rid $orph $hl"
}
MOTIF="${1:-}"
# journal du moteur (godot.log, %APPDATA%\Hollowrim\logs) : copié à côté du journal du test à chaque ÉCHEC, pour garder la trace d'un plantage
# sans sortie (rc=255 / 5, shader, fil d'exécution…). Le fichier est partagé par tous les Godot de la machine : au mieux, la fin est la bonne.
JOURNAL_MOTEUR="${JOURNAL_MOTEUR:-/mnt/c/Users/${USER:-$(whoami)}/AppData/Roaming/Hollowrim/logs/godot.log}"
garder_journal_moteur() {   # $1 = nom du test
	[[ -f "$JOURNAL_MOTEUR" ]] && cp -f "$JOURNAL_MOTEUR" "$LOGS/$1.godot.log" 2>/dev/null
	return 0
}
# nom_du_test|arguments après « -- » (toujours au moins un, voir plus haut)
TESTS=(
	"test_filet|--nouvelle --monde=leger"
	"test_armes_ennemis|--nouvelle --monde=leger"   # vraies armes des ennemis (catalogue) : tirage stable, prise, jamais horizontale, stats de combat, chute au sol, butin, dépouille
	"test_terrain_sans_discard|--nouvelle"   # le sol n'a aucun discard (early-Z : ×1,9 de GPU dehors sinon)
	"test_shaders_sans_discard|--nouvelle"   # idem généralisé : aucun shader ne gagne de discard (liste dans banc_perf_reference.json)
	"test_quetes|--nouvelle"
	"test_dialogue_filtre|--nouvelle"   # étude Daggerfall : journal à index entier daté, répliques filtrées (première valide gagne)
	"test_rangs_faction|--nouvelle"   # étude Daggerfall : factions jouables, rangs, délai, exclusion, avantages
	"test_factions_vivantes|--nouvelle"   # factions vivantes : répliques de rang, quêtes de faction, crime vu -> réputation, dette
	"test_combat_guide|--nouvelle"   # premier combat guidé (bloquer → frapper → coup puissant → se soigner, une fois, sautable) + bulles vol / prime / sommeil / serrure / rang
	"test_prologue|--nouvelle --prologue --aides"   # accueil (arrivée, premier objectif, bulles d'aide), quêtes qui se répondent, répliques « après », fin du chapitre
	"test_quetes_sans_combat|--nouvelle"   # « Le grenier qui maigrit » et « L'écorce au fil rouge » : chaque fin par le vrai dialogue (choix), heure, indices, journal par issue, sauvegarde
	"test_archer|--nouvelle --monde=leger"
	"test_arc_joueur|--nouvelle"   # arc du joueur (armes/arc v7) : bander, tirer, balistique, 1re et 3e personne
	"test_patrouille|--nouvelle --monde=leger"
	"test_boss_phases|--nouvelle --monde=leger"
	"test_vegetation_biome|--nouvelle"
	"test_chemin_biome|--nouvelle --paisible"
	"test_collisions_biome|--nouvelle"
	"test_palissade|--nouvelle"
	"test_escaliers_village|--nouvelle --paisible"
	"test_accessibilite_village|--nouvelle --paisible"   # aucune poche fermée autour du village (piège du moulin, 2026-10-26)
	"test_crypte|--nouvelle"
	"test_crypte_mort|--nouvelle"
	"test_crypte_combat|--nouvelle"   # combats enchaînés dans la crypte : sons WAV, caches d'effets, arrêt sur image bref, cadavres (bug « ça rame quand je frappe »)
	"test_secousse_boss|--nouvelle"
	"test_squelette|--nouvelle"
	"test_squelette_traversees|--nouvelle"
	"test_grotte|--nouvelle"
	"test_entree_crypte|--nouvelle"
	"test_gel_exterieur|--nouvelle"
	"test_gel_distance|--nouvelle"   # audit lot G (HR-030) : draugrs de dehors gelés loin de tous les joueurs (ni visibles, ni en combat, ni marionnettes), réveil sans saut, villageois LOD 2 gelés
	"test_grotte_acces|--nouvelle"
	"test_grotte_jeu|--nouvelle"
	"test_salle_active|--nouvelle"
	"test_cycle_midi|--nouvelle"
	"test_mecanismes|--nouvelle --monde=leger"
	"test_degats_sanctuaire|--nouvelle"
	"test_dragon|--nouvelle"
	"test_dragon_monde|--nouvelle"
	"test_marche_pnj|--nouvelle"
	"test_mort_ragdoll|--nouvelle --monde=leger"
	"test_cadavres_couches|--nouvelle --monde=leger"   # cadavres debout (correctifs/cadavres_debout) : chaque draugr tué finit couché (ragdoll 3 s / 10 s, dépouille statique figée)
	"test_ragdoll|--nouvelle"
	"test_musique|--nouvelle"
	"test_villageois|--nouvelle"
	"test_pnj_village|--nouvelle"
	"test_habitants_pnj|--nouvelle"   # retours exe 6 : 10 habitants en variantes PnjNordique (os, clips, peau, apparences distinctes)
	"test_realisme_pnj|--sans-cache-persos"   # pnj/realisme_v1 : visages peints, étoffes usées, mêmes maillages / os / clips, crypte non touchée
	"test_gardes_village|--nouvelle --paisible"
	"test_gardes_maison|--nouvelle"   # gardes en armure maison (pnj/gardes_armures_maison) : ensembles de data/gardes.json, armes, variété, démembrement, butin
	"test_vie|--nouvelle --paisible"   # lot vie_pnj : planning jour/nuit, rentrée, sommeil, fuite, répliques, sauvegarde `vie`
	"test_metiers_pnj|--nouvelle --paisible"   # lot vie/metiers : gestes de métier au poste (clips existants), causeries entre PNJ (filtres, sous-titres, perf)
	"test_persos_base|--nouvelle"
	"test_journaux_bornes|--nouvelle"   # audit lot J : journaux en anneau, registres par id purgés, Palette en références faibles, sacs lâchés vidés hors sauvegarde
	"test_guerrier|--nouvelle"
	"test_mage|--nouvelle"
	"test_capuche_mage|--nouvelle"   # capuche v3 des mages : ajustée au crâne, aucune traversée en animation (persos/capuche_v3)
	"test_chasseresse|--nouvelle"
	"test_chasseresse_homme|--nouvelle"
	"test_gardien|--nouvelle"
	"test_troll|--nouvelle"
	"test_draugr|--nouvelle"
	"test_draugr_zombie|--nouvelle"   # draugr « zombie » (clips Mixamo Zombie_*) : clips continus, réveil allongé -> debout, démarche, mains nues, réaction ; draugr ordinaire inchangé
	"test_ennemis_nordiques|--nouvelle"
	"test_ennemis_tripo|--nouvelle"   # ennemis Tripo par défaut (draugr, archer, squelette mains nues, gobelin) + anciens corps sur demande (ModelesTripo)
	"test_gobelin_tripo|--nouvelle"   # gobelin Tripo en combat au guetteur de la grotte des bandits
	"test_betes_quat|--nouvelle --test"   # bêtes Quaternius (loup, cerf, araignée…)
	"test_faune|--nouvelle --test"   # faune vivante : biomes, heures, plafonds, repeuplement, domestiques du soir, husky suiveur
	"test_degats|--nouvelle --test"   # dégâts, posture, finishers, décapitation, plafonds du sang (combat/degats_gore)
	"test_troll_ia|--nouvelle --test"   # IA du troll de givre (ennemis/troll_mage)
	"test_mage_ia|--nouvelle --test"    # IA du mage nordique (ennemis/troll_mage)
	"test_persos_tous|--persos-tous"
	"test_interieurs|--nouvelle"
	"test_rondins_joints|--nouvelle"
	"test_primitives|"
	"test_epees_longues|--nouvelle"   # 5 épées longues : nœuds prise/garde/pointe, repère, échelle, matériaux
	"test_armes_catalogue|--nouvelle"   # 21 armes du catalogue (hybrides + CC0 + gourdin des ennemis) : chargement, stats famille x matériau, repères, échelles, bouclier à gauche, butin et forge
	"test_combo_ordre|--nouvelle"   # ordre du combo d'épée : 12 clics à tous rythmes (spam, pause, mur, parade, déplacement, souris) = 1,2,3,4,1,2,3,4…
	"test_combat_epee|--nouvelle"   # combat à l'épée : tracé de lame identique à 30/60/144 i/s, mur, draugr, garde, endurance (scenes/test_combat.tscn)
	"test_camera_corps|--nouvelle"   # caméra « corps » et mouvements passifs : mêmes courbes à 30/60/144 i/s, amplitudes subtiles, main gauche déphasée, options Balancement / Tête / Secousses, chute réelle de 2 m
	"test_arme_deux_mains|--nouvelle"   # armes à DEUX MAINS (claymore, hybrides) : main gauche sur la poignée, combo lourd, puissante, blocage
	"test_bouclier_deux_mains|--nouvelle"   # jamais de bouclier visible avec une arme à deux mains (1P, 3P, joueur distant), retour du bouclier ensuite (régression exe 10)
	"test_gestes_familles|--nouvelle"   # gestes par famille (combat/gestes_lourds) : haches, masse, marteaux, grand marteau — arcs, combo, mordant, main gauche
	"test_deux_mains|--nouvelle"   # deux mains (épée + torche / sort / bouclier, deux sorts, deux mains ; deux épées refusées) et profils des 5 épées
	"test_bouclier|--nouvelle"   # bouclier nordique (main gauche) : modèle, repos bas à gauche, garde au bouclier (cône 170°, coût, recul), coup de bouclier, garde brisée, épée + combo + latence, transitions de la main gauche sans saut, sauvegarde
	"test_blocage_lame|--nouvelle"   # coups_v4 : le coup part toujours dans un couloir étroit, près d'un mur, d'urnes, d'un chambranle ; rebond seulement sur un mur franc dans l'axe, à mi-course
	"test_combo_une_main|--nouvelle"   # coups_v5 : combo à une main (diagonale, revers, taille horizontale, estoc) au rythme des clics, retour au coup 1, clic maintenu = puissant
	"test_coups_tps|--nouvelle"   # tps/coups : le corps à la 3e personne joue le geste des bras FPS (combo 1-2-3-4, puissants directionnels, garde, claymore + main gauche, hache, masse, poignet borné)
	"test_collisions_lame|--nouvelle"   # collisions de la lame dans la zone de test (ZoneCollisions) : murs fins, coin, porte, serrés, poteau, 20/30/60/144 i/s
	"test_sorts_charges|--nouvelle"   # charge commune des sorts lancés (ChargeSort) : tap / pleine charge (×2 dégâts et coût, projectile plus gros), signal unique, pas de surcharge, tir vers le viseur, ralenti, mana limité, sorts hors famille inchangés
	"test_telekinesie|--nouvelle"   # télékinésie (sort esprit) : visée aidée, saisie et coût, lévitation, drain ∝ masse, chute à mana 0, refus, lancer qui touche un draugr, armes saisissables (pointe en avant, squelette touché)
	"test_sorts_esprit|--nouvelle"   # sorts de l'esprit : Répulsion (projette, coût ∝ charge, choc au mur), Lévitation (coût squelette < draugr < troll, drain, lancer, chef refuse, troll se dégage, chute à mana 0), Attraction (aspire puis relâche), IA rendue
	"test_rayon_noir|--nouvelle"   # rayon noir (sort continu des ténèbres) : coût par seconde faible, dégâts par tic, corruption, petit drain, arrêt au mur et au premier ennemi, fin au relâchement et à mana 0, double, inertie
	"test_ragdoll_esprit|--nouvelle"   # ragdoll de projection des sorts de l'esprit : vol physique, chocs, relevé capturé dos/ventre sans saut, IA < 4 s, mort en vol = cadavre, pas de traversée, plafond 6, lévitation, attraction, --sans-ragdoll-esprit
	"test_degats_ragdoll|--nouvelle"   # dégâts d'objets lancés/attirés sur les ennemis (courbe d'énergie, casse, ragdoll), ennemi lancé : budget de dégâts + relevé
	"test_magie|--nouvelle"   # magie et deux mains : compatibilité, mana, 12 sorts + soin + protection, double, réactions, interruption, épée + magie, enchantement, sauvegarde (docs/MAGIE.md)
	"test_arret_temps|--nouvelle"   # sort « Arrêt du temps » : mana pleine exigée / toute dépensée, ennemi + flèche ennemie + objets figés 5 s, lanceur et flèche du joueur libres, coup sur un figé, reprise, coop simulée (docs/ARRET_TEMPS.md)
	"test_gestes_magie|--nouvelle"   # gestes de magie capturés (Mixamo) : données, paume dans l'écran, départ et retour au repos, gestes joués par sort, main sans saut (docs/MAGIE.md)
	"test_tps_mains|--nouvelle"   # 3e personne : le corps tient ce que tient chaque main (torche seulement si équipée, vraie arme, bouclier, deux mains), effets depuis les paumes du corps, gestes d'incantation par bras (corps_mains_tps.gd)
	"test_articulations_magie|--nouvelle"   # gestes de magie : bras sans avant-bras « disloqué » (longueurs, torsion par image, plan et accélération du coude, pronation bornée, retour au repos ; deux bras, 60 et 30 i/s)
	"test_torsion_avant_bras|--nouvelle"   # os de torsion des avant-bras (TorsionAvantBras) : rig, poids, main inchangée, coude sans torsion propre, torsion répartie et continue (clips des coups)
	"test_effets_magie|--nouvelle"   # visuels de la magie (EffetsMagie / GestionMagie) : contrat, plafonds, retour au pool (docs/MAGIE_EFFETS.md)
	"test_impact_corps|--nouvelle"   # feu sur le corps (socle ImpactCorps) : points qui suivent les os (ragdoll, décapitation), rien créé par impact, plafond, extinction (docs/MAGIE_IMPACT_CORPS.md)
	"test_sons_magie|--nouvelle"   # sons de la magie (SonsMagie) : .wav PCM préchargés, chaque sort a ses sons, pools sans allocation, mage ennemi spatialisé, coût mesuré (docs/MAGIE.md)
	"test_hud_combat|--nouvelle"   # HUD de combat : vie/mana/endurance, mains, recharges, double, statuts, raccourcis, icônes
	"test_retour_combat|--nouvelle --test"   # lot L6 : nom de l'ennemi, option chiffres (coupée par défaut, persistée), gerbes de pixels et os sans allocation par coup
	"test_hud_l7|--nouvelle"   # lot L7 : police des titres (Jacquard, OFL), cadre ornementé, annonces centrées, lieux découverts, aide des touches (60 s / F1), invite + nom de l'objet
	"test_inventaire_mains|--nouvelle"   # actions du menu (InventaireMains, lot C) : équiper G / D, refus expliqués, deux mains, raccourcis 1-0 assignés, sauvegarde
	"test_menu_personnage|--nouvelle"   # RPG lot C : menu du personnage (Tab / I / K / J, signets, Équipement, Sac sans doublon, Magie, favoris, lâcher, sauvegarde)
	"test_cassables|--nouvelle"   # L5 : urnes et tonneaux cassables (crypte, grotte) : casse, éclats, butin, état pillé, rng du décor intact (scripts/cassable.gd)
	"test_butin|--nouvelle"   # tables de butin à graine fixe (data/butin/) : déterminisme, raretés, pillé sauvegardé ; potions → stats, catégorie Potions, raccourci 1-0 (docs/BUTIN.md)
	"test_defense|--nouvelle"   # défense phase 3 : garde orientée, garde brisée, anti-spam, parade parfaite (vrai draugr), contre, finisher joueur
	"test_finishers|--nouvelle"   # finishers alignés : épée plantée (lame DANS le torse), pommeau, décapitation, dos, plongé ; choix selon le contexte
	"test_esquive|--nouvelle"   # esquive du joueur (2026-11-05) : pas de côté, 0,2 s d invulnérabilité, coût, refus, annulation de la récupération, combo strict, caméra
	"test_furtivite|--nouvelle"   # furtivité (2026-11-10) : accroupi, bruit par allure, visibilité (torche, nuit), détection progressive des gardes, coup furtif sans cumul, compétence, œil du HUD
	"test_mage_bot|--n=2 --nouvelle"   # banc « bot MAGE » (2026-11-05, docs/MAGIE.md « Équilibrage ») : feu / glace / électricité / ténèbres, simple et double, contre 1 puis 2 draugrs, seuils
	"test_menace_bot|--nouvelle"   # banc « bot » de la menace des ennemis courants (2026-11-05) : spam / garde / parade / esquive contre 1 puis 2 draugrs, seuils
	"test_demembrement|--nouvelle"   # démembrement (draugr, bandit) : choix du membre selon le coup, morceaux, moignons, jets, pool, option
	"test_impacts_lances|--nouvelle"   # objets lancés (télékinésie) : épée plantée / qui traverse et se fiche au mur / rebond du plat, tonneau qui renverse, cadavre qui garde l'arme (ImpactsLances)
	"test_sang_v2|--nouvelle"   # sang v2 : sang sur la lame (accumulation, séchage, effacement), giclée qui tache un voisin, entailles qui coulent et gouttent
	"test_sang_v3|--nouvelle"   # sang v3 : API inchangée, pools plafonnés, variantes par créature, traversée, relief, neige, arme plantée (docs/SANG_V3.md)
	"test_menu_titre|--nouvelle"   # menu principal : Continuer grisé sans sauvegarde valide, parcours au clavier, mise en page
	"test_sortie|--nouvelle"   # sortie Hollowrim : migration, copie de secours, options (dossiers temporaires)
	"test_sauvegarde|ecrire;verifier"   # deux processus à la suite
	"test_autosave|--nouvelle"   # emplacements (3 manuels + 1 auto), écriture atomique, autosauvegarde (quête, maison, donjon, 10 min, hors combat)
	"test_sauvegarde_robuste|robuste"   # lot S : écriture sûre (.bak/.bak2), écriture interrompue, JSON abîmé, schéma, concurrence, version future, NaN, fermeture pendant le chargement, invité sans réponse
	"test_remappage|--nouvelle"   # touches = actions de l'InputMap, remappage et échange, aide du HUD, options graphiques (ombres)
	"test_manette|--nouvelle"   # manette (événements InputEventJoypad simulés) : InputMap, zone morte, dernière entrée et aides en boutons, déplacement, caméra, saut, esquive, épée RT / LT, menu, dialogue, remappage, Options
	"test_coffre_l1|ecrire;verifier"   # lot L1 : coffres en deux pièces, ouverture animée (S + rebond, 0,5 s), lueur brève, ouvert après rechargement, ouvert après la mort (crypte + grotte)
	"test_butin_l2|--nouvelle"   # lot L2 : pièces qui jaillissent (au sol, versées une fois à 1,5 m, aspirées, sans double), pièces du coffre versées à l'ouverture, or_tas v3
	"test_butin_corps|--nouvelle --monde=leger"   # butin des corps sauvegardé (ButinTables.corps / restes, Butin.restaurer, ancienne sauvegarde)
	"test_depouilles|--nouvelle"    # lot D : dépouilles non fouillées retirées loin/hors champ (boss et quête garantis), registre draugrs borné, gel extérieur robuste
	"test_contrat_coordonnees|--nouvelle"   # étape 1 agrandissement : EtendueMonde source unique, littéraux de bornes retirés, grille des morceaux sans borne (sans monde)
	"test_ids_migration|--nouvelle"   # étape 2 agrandissement : identifiants de données (IdsMonde), migration de draugrs_morts (sans monde)
	"test_morts_explicites|--nouvelle"   # étape 2 agrandissement : ensemble explicite des morts (vivant libéré ≠ mort), ids des draugrs du cercle, aller-retour
	"test_mode_butin|--nouvelle --test-butin --monde=leger"   # mode --test-butin (exe de test) : sac plein (armures + tomes lus dans data/), 5000 pièces, sorts appris, pas de doublon au rechargement
	"test_fenetre_butin|--nouvelle"   # lot L3 : fenêtre de butin (tri par rareté, E / R / Échap / Tab, pause, unique → pièces, objets laissés sauvegardés, corps « Fouiller », coffre « Fouiller le coffre »)
	"test_marchands|--nouvelle"   # lot L8 : marchands (achat, vente, objets de quête, stock vide, réassort 2 jours, sauvegarde, boutique en pause, dialogue « Commercer »)
	"test_economie|--nouvelle"   # gameplay/economie : receleur Bersi (objets volés), marchands honnêtes qui refusent le volé, marge minimale anti-arbitrage, leçons des maîtres (docs/ECONOMIE.md)
	"test_objets_uniques|ecrire;verifier"   # lot L9 : objets uniques posés (hache de Kolbeinn sur le trône, épées sur râteliers / chevalet), prise sauvegardée, jamais deux fois, marchand, reflet de lame, « tout disponible » préparé
	"test_potions|--nouvelle"   # potions à effet progressif (durée, délai par famille, HUD) et poids du sac limité (surcharge, butin, marchands, anciennes sauvegardes)
	"test_lacher|--nouvelle --monde=leger"   # Lâcher dans l inventaire (L, Maj+L, boutons) : sac au sol sauvegardé, uniques et quête refusés
	"test_icones_objets|--nouvelle"   # icônes dessinées depuis les modèles 3D (atlas complet, pixels nets, replis) + aperçu 3D tournant des fiches Sac / Équipement
	"test_chargement|--nouvelle"   # caches signés à jour (rues, carte de sol), grille des arbres, étals différés
	"test_chargement|--nouvelle --etale"   # villageois nés après le chargement (écran de chargement)
	"test_objets_monde|--nouvelle"   # objets physiques dans le monde : bijoux 3D, arme couchée, repli sacoche, tas, objet lâché visible, étals de Brodd et Grima
	"test_rpg_socle|--nouvelle"   # RPG lot 0 (docs/RPG.md) : registre data/objets/, catégories, Conteneur / Stockage, EquipementCorps, Progression, butin ajouté en fin de table
	"test_rpg_objets|--nouvelle"   # RPG lot A : armures / bijoux (données, icônes), EquipementCorps, formule d armure, sac 150, hache de Kolbeinn tenue, butin, Brodd
	"test_jambieres|--nouvelle"   # jambières : emplacement à part (données, butin, boutique, sauvegarde ancienne), chausses par défaut du torse remplacées / rétablies
	"test_armures_hd|--nouvelle"   # armures HD (données) : 5 ensembles par matériau, variantes enchantées, clés coup_* / resist_magie / vol_vie, butin par palier 1..5 (ButinTables.tirer_armure), Brodd, équilibrage
	"test_armure_visible|--nouvelle"   # rpg/armures_legeres : armure PORTÉE visible (pièces skinnées sur le corps, masquage de la tenue, aucune traversée sur locomotion / coups / sorts tps, gants sur les bras FPS)
	"test_periode_test_equipement|--nouvelle --test-butin --monde=leger"   # période de test de l'équipement (Jeu.PERIODE_TEST_EQUIPEMENT) : toutes les armes, armures, bijoux dans le sac, sans limite de poids
	"test_migration_v2|v1;v2"   # sauvegarde v2 : migration v1 -> v2 sur une copie d'une vraie sauvegarde (niveau recalculé, points à dépenser), relue par un 2e processus
	"test_progression|--nouvelle"   # RPG lot B : 8 compétences à l'usage, niveau (compétences + quêtes), arbre data/competences/arbre.json (achat, prérequis, réinit. Sigrún), effets des perks, sauvegarde
	"test_onglets_rpg|--nouvelle"   # RPG lot D : onglets Compétences / Personnage / Quêtes (OngletMenu, coquille d'essai), arbre lu au mieux, choix d'attribut, annonce de niveau + gains de compétence discrets (EcranNiveau)
	"test_stockage|--nouvelle"   # RPG lot E : coffre loué chez Grima (fenêtre coffre ↔ sac, quête refusée), achat de la maison, râtelier, forge +1/+2/+3, Sigrún, marchand (catégories, est_quete), sauvegarde
	"test_onglet_carte|--nouvelle"   # onglet Carte (rpg/carte) : registre Lieux (positions, découverte, cibles de quête), maquette 3D du terrain, zoom, déplacement, centrage, touches de la coquille
	"test_rythme_joueur|--nouvelle"   # retours exe 5 (2026-11-05) : coups du joueur plus lourds (JOUEUR_LENTEUR), combo strict gardé
	"test_factions|--nouvelle --test"   # retours exe 5 : table data/factions.json, aucun repaire hostile à < 15 m, bandit contre araignée, draugr et araignée neutres
	"test_cassables_partout|--nouvelle"   # cassables partout (2026-11-23) : mobilier léger physique, telekinesable, casse par choc (seuils par matière), éclats gelés, sauvegarde, sommeil
	"test_erreurs_moteur_e2|--nouvelle"   # lot E2 : erreurs moteur de la session de 8 h (axe de quaternion des ailes de chauve, looking_at vertical, casse d'un objet de décor dans son rappel de contact)
	"test_liquides|--nouvelle"   # liquides réalistes (2026-11-23) : rien en l'air, flaques à plat seulement, étagère -> sol, neige, séchage, pools, API sang (docs/LIQUIDES.md)
	"test_objets_vivants|--nouvelle"   # retours exe 5 : décor physique (chute, sommeil, lame, sort), prendre / voler, saisir / lancer, sauvegarde, réassort
	"test_crime|--nouvelle"   # retours exe 5 : témoins, prime, propriétaire, garde solidaire, amende / geôle / résistance, sauvegarde
	"test_erreurs_scripts_e1|--nouvelle --paisible"   # lot E1 (audit 2026-12-04) : SCRIPT ERROR de la session 8 h (brûlure sur villageois, goutte sur Cassable, registre draugrs modifié)
	"test_critters|--critters=corbeau,lievre,rat,phalene --critters-graine=7 --critters-densite=30"   # petites bêtes (corbeau, phalène ; rat en opt-in) : apparition, fuite, plafonds
	"test_crochetage|--nouvelle --demo-crime"   # retours exe 5 : mini-jeu de crochetage, crochets, verrous 1-4, intrusion vue
	"test_sommeil|--nouvelle --paisible"   # retours exe 5 : lits, PNJ qui se couchent et se lèvent, joueur qui dort / attend, intrusion vue
	"test_crime_sommeil|--nouvelle --paisible"   # crime x sommeil : PNJ couché frappé -> debout, combattant, corps rendu, lit libéré
	"test_fil_verrou_headless|--test"   # correctifs/rid_lit : en --headless, FilVerrou.lancer exécute les constructions de maillages en ligne (stockage factice des maillages non sûr entre fils)
	"test_disposition|--nouvelle --paisible"   # disposition : accueil et prix selon réputation / prime, arme brandie (remarque, avertissements, garde hostile), plaider, récidive
	"test_shaders_tiers|--nouvelle"   # reprises de shaders PS1 libres : fondu au noir soustractif en 32 pas, licences MIT
	"test_etats_joueur|--nouvelle"   # audit lot F (C1-C4) : mort / dialogue pendant canalisation, télékinésie, coup chargé, arc bandé -> rien ne part ; arrêt du temps + entité libérée -> les autres repartent
	"test_dragon_sous_terre|--nouvelle"   # audit lot F (W5) : joueur réfugié sous terre -> le dragon quitte le combat (autosauvegarde débloquée)
	"test_fils_construction|--nouvelle --tours=8 --grottes=1"   # audit lot F (W1-W3) : intérieur A en fil + B sur le fil principal + grotte en fil, x8 (--tours=20 --grottes=2 à la main) : collisions et nœuds identiques ; grotte d avance reprise
)
# Tests HORS de la suite de fusion (audit E §3 : 73 fichiers lancés par aucun script) qui tournent sans fenêtre, en UN processus :
# SUITE=etendue / SUITE=hors (lot T). Chaque ligne a été lancée au moins une fois par le lot T (résultat : technical_audit/lots/LOT_T.md) ;
# un test qui échoue reste listé (c'est un résultat, pas une raison de le cacher). Passage du 2026-12-03 (STRICT=1, 3 417 s) :
# 26 OK, 8 échecs propres (sauvegarde_multi, ecran_multi, eos_plugin, son, degats_projection, gardes_armes, joueur_base,
# releve_sol), 8 échecs dus à STRICT seul (ERROR: hors liste : surtout `Parameter "material" is null`).
TESTS_ETENDUS=(
	"test_determinisme_monde|--nouvelle"   # génération : mêmes hauteurs / arbres / rochers / carte de sol pour la même graine (2 systèmes, 1 processus)
	"test_relief|--nouvelle"   # relief de la neige (profondeurs, grille)
	"test_meteo|--pixelfx"   # météo : états, fondus, particules
	"test_eau|--nouvelle"   # eau : préréglages, glace, profondeur, cascade, shaders
	"test_sauvegarde_multi|--port=25735"   # sauvegarde coop en solo : v1 -> v2 dans le vrai monde, personnage invité. SANS --nouvelle (LOT_N) : monde.gd saute charger() avec « nouvelle » -> 8 faux échecs
	"test_ecran_multi|--port=25734"   # panneau Multijoueur piloté par script (port local, pas de 2e instance)
	"test_transport_choix|--nouvelle"   # sélecteur de transport, repli sans plugin EOS
	"test_eos_plugin|--nouvelle"   # plugin EOSG sans compte Epic — EXIGE l'addon EOS (.gitignore) : échoue dans un worktree sans lui (lot T 2026-12-03)
	"test_son|--nouvelle"   # mixage, pas par matériau — coupé au délai (240 s) par le lot T le 2026-12-03, sans verdict : à revoir
	"test_torche|--nouvelle"   # flamme de torche en gros pixels
	"test_feu_v2|--nouvelle"
	"test_feu_buches|--nouvelle"
	"test_foudre_v2|--nouvelle"
	"test_effets_sol|--nouvelle"   # empreintes, fonte par le feu
	"test_effets_elements|--nouvelle"
	"test_neige_pente|--nouvelle"
	"test_nuit_gfx|--nouvelle"
	"test_pixel_fx|--nouvelle"
	"test_pixel_fx_feux|--pixelfx"
	"test_pixel_fx_magie|--pixelfx"
	"test_pixel_fx_pickups|--nouvelle"
	"test_sobriete|--nouvelle"
	"test_mains_aura|--nouvelle --pixelfx"
	"test_lancer_double|--nouvelle"
	"test_arc_equipement|--nouvelle"
	"test_articulations_bras|--nouvelle"
	"test_cadavres_visibles|--nouvelle"
	"test_casse_realiste|--nouvelle"
	"test_croissance_e4|--nouvelle --cycles=120"   # lot E4 (audit) : casse ×120 d un cassable déplacé : cache CasseObjets borné, nœuds, orphelins, MEMORY_STATIC
	"test_compagnon_mort|--nouvelle"
	"test_controle_modele|--nouvelle"
	"test_degats_projection|--nouvelle"
	"test_garde_mort_repulsion|--nouvelle --paisible"
	"test_gardes_armes|--nouvelle"
	"test_joueur_base|--nouvelle"
	"test_os_mort|--nouvelle --test"
	"test_pieces_vides|--nouvelle"
	"test_pieds_opti|--nouvelle"
	"test_porte_repaire|--nouvelle"
	"test_projectiles_plantes|--nouvelle"
	"test_releve_sol|--nouvelle"
	"test_tk_camp_depart|--nouvelle --monde=leger --construire=feu"
	"test_compteur_ips|--nouvelle"
)
# tests dont le résultat dépend du pas de physique : lancés en temps réel (test_ragdoll : OK aussi en --fixed-fps depuis la correction du signe des limites de charnière, 10/10 sous charge ; gardé en temps réel par prudence)
TEMPS_REEL="test_ragdoll test_mort_ragdoll test_cadavres_couches"
nok=0; nko=0; RES=(); t_debut=$SECONDS
case "${SUITE:-}" in
	etendue) TESTS+=("${TESTS_ETENDUS[@]}");;
	hors) TESTS=("${TESTS_ETENDUS[@]}");;
	"") ;;
	*) echo "SUITE inconnue : ${SUITE} (etendue | hors)"; exit 99;;
esac
for t in "${TESTS[@]}"; do
	nom="${t%%|*}"; args="${t#*|}"; etiquette_args=""; [[ "$nom" == "test_chargement" ]] && etiquette_args="[${args// /}]"
	[[ -n "$MOTIF" && "$nom" != *"$MOTIF"* ]] && continue
	d0=$SECONDS; sortie="$LOGS/$nom.log"; note=""
	DELAI="${TEMPS_MAX:-240}"; [[ "$nom" == "test_degats_sanctuaire" && -z "${TEMPS_MAX:-}" ]] && DELAI=600   # ~245 s seul, davantage sur machine chargee
	[[ ( "$nom" == "test_menace_bot" || "$nom" == "test_mage_bot" ) && -z "${TEMPS_MAX:-}" ]] && DELAI=900   # banc de 7 séries de combats (~2-4 min seul)
	[[ "$nom" == "test_fils_construction" && -z "${TEMPS_MAX:-}" ]] && DELAI=900   # 8 tours de constructions (1 grotte + 2 intérieurs chacun), plus le W3
	[[ "$nom" == "test_interieurs" && -z "${TEMPS_MAX:-}" ]] && DELAI=900   # 18 bâtiments ouverts parcourus un à un (~315 s seul autrefois, ~685 s seul le 2026-11-09, base comprise)
	RAPIDE="--fixed-fps 60"; REEL=0; [[ " $TEMPS_REEL " == *" $nom "* ]] && { RAPIDE=""; REEL=1; }
	for essai in 1 2; do
		: > "$sortie"; rc=0
		IFS=';' read -ra ETAPES <<< "$args"   # une étape = un lancement (test_sauvegarde en a deux)
		for etape in "${ETAPES[@]}"; do
			timeout "$DELAI" "$G" --headless $RAPIDE --path "$P" --script "res://outils/$nom.gd" -- $etape >> "$sortie" 2>&1
			r=$?; [[ $r -ne 0 ]] && rc=$r
		done
		# erreurs de script VOLONTAIRES (LOT_S2 : test_sauvegarde_robuste provoque une erreur dans un importeur) : le test annonce
		# « ERREURS DE SCRIPT ATTENDUES : n » ; tolérées seulement si le journal en compte EXACTEMENT n (une de plus ou de moins = échec)
		motif_echec="SCRIPT ERROR|(^|[^0] )ÉCHEC|ECHEC([^S]|$)|ECHECS *: *[1-9]"
		se_attendues=$(grep -aoE "ERREURS DE SCRIPT ATTENDUES : [0-9]+" "$sortie" | grep -oE "[0-9]+$" | awk '{s+=$1} END {print s+0}')
		[[ $se_attendues -gt 0 && $(grep -ac "SCRIPT ERROR" "$sortie") -eq $se_attendues ]] && motif_echec="(^|[^0] )ÉCHEC|ECHEC([^S]|$)|ECHECS *: *[1-9]"
		if [[ $rc -eq 0 ]] && ! grep -qE "$motif_echec" "$sortie"; then ok=1; else ok=0; fi
		read -r r_se r_err r_warn r_fu r_rid r_orph r_hl <<< "$(releve_journal "$sortie")"
		strict_note=""
		if [[ $ok -eq 1 && "${STRICT:-0}" -ge 1 && $r_hl -gt 0 ]]; then ok=0; strict_note=", STRICT : $r_hl ERROR: hors liste"; fi
		if [[ $ok -eq 1 && "${STRICT:-0}" -ge 2 && $((r_fu + r_rid)) -gt 0 ]]; then ok=0; strict_note=", STRICT : fuites à la sortie"; fi
		[[ $ok -eq 1 || $REEL -eq 0 ]] && break
		note=", 2e essai"  # test sensible à la charge de la machine : un seul nouvel essai
	done
	if [[ $ok -eq 1 ]]; then s="OK    "; nok=$((nok+1)); else s="ÉCHEC "; nko=$((nko+1)); garder_journal_moteur "$nom"; fi
	RES+=("$s $nom ($((SECONDS-d0)) s$note$strict_note) [SE $r_se ERR $r_err WARN $r_warn FUITE $r_fu RID $r_rid ORPH $r_orph]")
	echo "$nom${etiquette_args},${s// /},$((SECONDS-d0)),$r_se,$r_err,$r_warn,$r_fu,$r_rid,$r_orph,$r_hl" >> "$CSV"
done
if [[ -n "${AVEC_FENETRE:-}" && ( -z "$MOTIF" || "test_biome" == *"$MOTIF"* ) ]]; then
	d0=$SECONDS; sortie="$LOGS/test_biome.log"
	timeout 300 "$G" --path "$P" --resolution 160x90 --script res://outils/test_biome.gd -- comparer captures/biome/ref_ancien_fenetre.sig --sans-zone --sans-cles > "$sortie" 2>&1
	if grep -q "^OK" "$sortie" && ! grep -qE "DIFF|ERREUR|SCRIPT ERROR" "$sortie"; then s="OK    "; nok=$((nok+1)); else s="ÉCHEC "; nko=$((nko+1)); garder_journal_moteur test_biome; fi
	RES+=("$s test_biome (fenêtre, $((SECONDS-d0)) s)")
fi
if [[ -n "${AVEC_FENETRE:-}" && ( -z "$MOTIF" || "test_menus" == *"$MOTIF"* ) ]]; then
	d0=$SECONDS   # titre → nouvelle partie → pause → sauvegarde (+ copie de secours) → continuer → restaurer (4 lancements à fenêtre)
	if bash "$ICI/outils/test_menus.sh" > "$LOGS/test_menus.log" 2>&1; then s="OK    "; nok=$((nok+1)); else s="ÉCHEC "; nko=$((nko+1)); garder_journal_moteur test_menus; fi
	RES+=("$s test_menus (fenêtre, $((SECONDS-d0)) s)")
fi
if [[ -n "${AVEC_FENETRE:-}" && ( -z "$MOTIF" || "test_gel_cache_persos" == *"$MOTIF"* ) ]]; then
	# gel du chargement après « Donjon : intégré » (correctifs/gel_cache_persos) : corps demandés sur le fil principal pendant le fil
	# des ennemis ; 1er lancement = cache des corps rempli (corps des ennemis compris), 2e = relu par le fil. Figé = tué au délai.
	# Fenêtre hors écran via /tmp/godot_slot.sh s'il est là (le fil des ennemis ne tourne pas en --headless).
	d0=$SECONDS; sortie="$LOGS/test_gel_cache_persos.log"; : > "$sortie"; ok=1
	LANCEUR=(timeout 320); [[ -f /tmp/godot_slot.sh ]] && LANCEUR=(env GODOT_TIMEOUT=300 bash /tmp/godot_slot.sh)
	for etape in "--nouvelle --remplir" "--nouvelle"; do
		"${LANCEUR[@]}" "$G" --path "$P" --script res://outils/test_gel_cache_persos.gd -- $etape >> "$sortie" 2>&1 || ok=0
	done
	if [[ $ok -eq 1 ]] && [[ $(grep -c "^ECHECS : 0" "$sortie") -eq 2 ]] && ! grep -qE "SCRIPT ERROR|^ECHEC " "$sortie"; then s="OK    "; nok=$((nok+1)); else s="ÉCHEC "; nko=$((nko+1)); garder_journal_moteur test_gel_cache_persos; fi
	RES+=("$s test_gel_cache_persos (fenêtre, $((SECONDS-d0)) s)")
fi
if [[ -n "${AVEC_BANC:-}" && ( -z "$MOTIF" || "banc_perf" == *"$MOTIF"* ) ]]; then
	# banc de perf (docs/BANC_PERF.md) : 6 lieux x jour/nuit x 3 répétitions en fenêtre hors écran (~25-35 min), à part du reste : AVEC_BANC=1.
	# Échec = appels/primitives hors tolérance ou GPU > +25 % sur machine CALME ; machine chargée = GPU « non concluant », pas d'échec.
	d0=$SECONDS; sortie="$LOGS/banc_perf.log"; : > "$sortie"
	bash "$ICI/outils/banc_perf.sh" "$LOGS/banc_perf_journaux" >> "$sortie" 2>&1
	timeout 120 "$G" --headless --path "$P" --script res://outils/banc_perf.gd -- --logs="$(wslpath -w "$LOGS/banc_perf_journaux")" >> "$sortie" 2>&1
	if [[ $? -eq 0 ]] && ! grep -qE "SCRIPT ERROR|ECHECS *: *[1-9]" "$sortie"; then s="OK    "; nok=$((nok+1)); else s="ÉCHEC "; nko=$((nko+1)); garder_journal_moteur banc_perf; fi
	RES+=("$s banc_perf (fenêtre, $((SECONDS-d0)) s)")
fi
echo "== Résumé des tests sans fenêtre"
printf '%s\n' "${RES[@]}"
echo "== $nok OK, $nko ÉCHEC, durée totale $((SECONDS-t_debut)) s (journaux : $LOGS)"
exit $nko
