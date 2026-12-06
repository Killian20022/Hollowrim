# LOT CORR E — petites erreurs de la session 8 h (s8h_42e1ccba_g7)

Branche `corr/erreurs_1206`, base 42e1ccba. Godot 4.7.2 headless via godot_slot.sh.

## 1. ERROR ×6 « Failed to apply central/torque impulse … without a physics space » (Vivant_q_bouteille_2_0)
**Cause** : `ObjetVivant.veiller()` applique l'élan en attente (`elan`/`couple`, posé par frapper/souffle/pousser) au pas de physique
suivant. Un objet PRIS (ou brisé) a `process_mode = DISABLED` : son corps est retiré de l'espace physique de Jolt. `reveiller()` et
`frapper()` ne refusaient pas ces objets (seul le test `is_inside_tree()` existait) : un coup/souffle/poussée mettait un élan en attente,
puis l'impulsion partait sur un corps sans espace.
**Correctif** (scripts/objet_vivant.gd) : `reveiller()` refuse un objet brisé, pris ou DISABLED ; `frapper()` ignore un objet pris ;
`veiller()` abandonne un élan en attente si le corps est sorti de l'arbre/de l'espace (et renvoie vrai : l'objet se rendort).
**Test** : outils/test_objets_vivants.gd (3 vérifications après la prise de la chope). SANS correctif : 2 ECHEC (« objet pris : ni réveil ni
élan », « élan en attente abandonné ») ; AVEC : `RESULTAT OK (33 vérifications)`.
Limite : le journal de la session n'a pas de backtrace du SETTER de l'élan (seulement veiller:188) ; la cause ci-dessus est la seule
voie trouvée par lecture du code qui mène à ce message, et le test reproduit la précondition.

## 2. ERROR ×1 « Lambda capture at index 0 was freed » (ramasser_jeter)
**Cause** : lambdas de minuteries/signaux qui capturent un nœud (`n`, `o`, `self`, `moi`, `crime`) : si le nœud est libéré avant l'appel,
le moteur journalise l'erreur à l'appel, MÊME si le corps de la lambda teste `is_instance_valid`. Le journal de la session n'a pas de backtrace ;
je n'ai pas pu isoler LA lambda, j'ai donc passé en `weakref` (convention déjà utilisée dans butin.gd et effets_sol.gd) toutes celles du chemin
casse/lâcher : cassable.gd (minuterie 0,18 s de la caisse empilée, réclamation coop du butin), casse_objets.gd (minuterie 4 s des éclats, deux
minuteries de flaque), objet_vivant.gd (signalement du vol à l'image suivante).
**Test** : scénario A3 de outils/test_cassables.gd (caisse du dessus libérée avant sa minuterie). SANS correctif : `ERROR: Lambda capture at
index 0 was freed` au journal ; AVEC : plus aucune (ERR 43 -> 42, 0 « Lambda » au journal). Suite : test_cassables et test_cassables_partout OK.
Limite : la lambda exacte de la session n'est pas prouvée ; le scénario A3 reproduit le même message pour la caisse empilée.

## 3. WARNING « composition de grotte refusée partout : T2 pq_rack_armes »
**Diagnostic** (`--compos-debug`) : camp de bandits T2 dense (tables, deux râteliers fixes, sacs) : côté +1 refus « voie » (couloir), côté -1
refus « pose » (chevauchement 0,0-1,7). La grande composition (râtelier + caisse de fer + bouclier + épée) n'avait de place nulle part :
vrai défaut de conception (pas de version étroite, contrairement à G_GUET).
**Correctif** (scripts/grotte_modules.gd) : `G_RATELIER_ETROIT` (râtelier + 3 armes) passé en `repli` de `differer`. Résultat sur test_grotte :
« composition de grotte posée T2 s=15.6 … (pq_rack_armes) », plus de WARNING ; test_grotte `TOUT OK`.

## 4. Isolation des tests
- ISO-1 (test_sortie) : réglé par le lot I (Sauvegardes.suffixe_test + PID) ; vérifié dans le code et test_sortie OK.
- ISO-2 (test_retour_combat / options.cfg) : réglé par le lot I (Jeu.utiliser_options_de_test) ; test_retour_combat OK, options.cfg réel non touché.
- test_ecran_multi / eos.cfg : `ReseauTransportEOS.cfg_force` (static, vide par défaut) remplace tout chemin de réglages ; le test le règle sur
  `user://eos_test_p<PID>.cfg` (écrit puis supprimé) : le vrai `user://eos.cfg` n'est plus lu ni écrit. Test hors suite
  (`--script outils/test_ecran_multi.gd`) : RESULTAT OK ; aucun eos.cfg créé dans %APPDATA%\Hollowrim.
  Limite : plugin Epic absent dans ce worktree, la branche « cfg complet » n'a pas été exécutée.

## Fichiers
scripts/objet_vivant.gd, scripts/cassable.gd, scripts/casse_objets.gd, scripts/grotte_modules.gd, scripts/reseau/reseau_transport_eos.gd,
outils/test_objets_vivants.gd, outils/test_cassables.gd, outils/test_ecran_multi.gd.
Note : les ERROR « addons/epic-online-services-godot … File not found » des journaux viennent du worktree (addon non versionné absent), pas du lot.
