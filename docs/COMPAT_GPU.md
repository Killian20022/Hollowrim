# Compatibilité graphique : « n'importe quel PC, n'importe quelle carte »

Chantier tech/compat_gpu (2026-12-01). Le rendu par défaut ne change pas : moteur **Mobile**, Vulkan (direction artistique validée).
Ce qui s'ajoute : un repli automatique, un mode OpenGL 3.3 (Compatibility) et un mode sûr après plantage.

## 1. Les trois pilotes

| Pilote | Moteur de rendu | Quand |
|---|---|---|
| Vulkan (défaut) | Mobile | tout PC dont le pilote gère Vulkan 1.0+ |
| Direct3D 12 | Mobile | repli du moteur si Vulkan est absent ; manuel dans les Options. **Non livrable en l'état** : voir § 6 |
| OpenGL 3.3 | Compatibility | cartes sans Vulkan/D3D12 ; mode de secours ; `outils/Hollowrim_compat.bat` |

Réglages de `project.godot` (section `[rendering]`, noms vérifiés dans la référence ProjectSettings de Godot) :

- `rendering_device/driver.windows="vulkan"`, puis `rendering_device/fallback_to_vulkan`, `fallback_to_d3d12`, `fallback_to_opengl3` (tous `true`,
  c'est aussi le défaut du moteur : on les écrit pour que ce soit une décision visible). Chaîne du moteur : Vulkan → Direct3D 12 → OpenGL 3.
  Ce repli ne joue que si le pilote **ne s'initialise pas** (carte sans Vulkan). Un plantage en cours de route n'est pas rattrapé par lui : voir § 2.
- `gl_compatibility/driver="opengl3"`, `fallback_to_angle`, `fallback_to_native` (OpenGL natif d'abord, ANGLE seulement si les DLL sont livrées : ce n'est pas le cas).
- Ligne de commande : `--rendering-method <mobile|gl_compatibility|forward_plus>` et `--rendering-driver <vulkan|d3d12|opengl3>`.
  **Piège** : `--rendering-driver` seul prend **Forward+**, pas le moteur du projet. Toujours donner aussi `--rendering-method mobile`
  (c'est ce que font `PiloteGraphique.arguments_profil` et les outils de capture) ; pour OpenGL : `--rendering-method gl_compatibility --rendering-driver opengl3`.

## 2. Repli après plantage (mode sûr)

Code : `scripts/pilote_graphique.gd` (règles, statique), `scripts/pilote_lancement.gd` (autoload `PiloteLancement`, premier de la liste),
`scripts/diag_charge.gd` (journal).

- Au démarrage, le jeu pose `user://lancement_en_cours.cfg` (pilote + niveau de repli). Il le retire 6 s après la fin du chargement du monde
  (`PiloteGraphique.monde_pret()`, appelé par `Monde._ready`), à la sortie normale, ou au bout de 180 s (resté au titre).
- Si le marqueur est encore là au lancement suivant, le précédent a **planté**. Niveau de repli +1, mémorisé dans `user://pilote_graphique.cfg`
  (`repli`) et appliqué en **relançant le jeu une fois** avec les bons arguments (`--pilote-relance` empêche toute boucle) :
  1. niveau 1 : même pilote, rendu en **fil séquentiel** (`--render-thread safe`) ;
  2. niveau 2 : **OpenGL 3.3** + fil séquentiel.
- Choisir un pilote dans les Options remet le repli à zéro. `PiloteGraphique.NIVEAU_MAX = 2` : jamais de boucle infinie.
- Limite : un plantage **avant le premier script** (ouverture du pilote lui-même) ne laisse pas de marqueur. Pour ce cas : `Hollowrim_sur.bat`
  (Vulkan, fil séquentiel) et `Hollowrim_compat.bat` (OpenGL), livrés à côté de l'exe.
- Sans effet dans l'éditeur, en `--headless`, pendant les tests/captures (arguments utilisateur), sauf `--pilote-actif`.
  Quand le jeu est lancé avec `--rendering-driver` explicite (les .bat), le jeu ne relance rien.

### Journal de diagnostic

`user://logs/diagnostic_chargement.log` (`%APPDATA%\Hollowrim\logs\`), une ligne vidée sur disque à chaque étape lourde : pilote et carte au lancement,
chaque étape de `Monde._ready` (`_chrono`), début et fin de la préparation des ennemis en fil, attente des travaux de fond, préchauffage du rendu, couche de neige,
« Monde prêt », « Lancement validé ». Au lancement suivant, le journal précédent devient `diagnostic_chargement_precedent.log` :
**c'est ce fichier qu'il faut demander à un testeur après un plantage** (sa dernière ligne = dernière étape atteinte).

## 3. Cause du plantage au chargement (analyse des minidumps Windows)

`%LOCALAPPDATA%\CrashDumps` contenait 10 minidumps (5 de l'exe du 24/11, 5 de l'éditeur). Lecture avec `/tmp/dmp_tools/mdinfo.py`
(analyseur écrit pour l'occasion : exception, noms de fils, modules, pile) :

- **Les 10 plantages sont dans un fil du `WorkerThreadPool`** (« WorkerThread 0 » ou « 6 »), jamais dans le fil principal ni dans le fil de rendu.
- 4 dumps de l'exe : même adresse (`Hollowrim.exe+0x25050e7`), lecture à l'adresse 0x78 (déréférencement de pointeur nul) ; 1 dump : `igvk64.dll+0x144310`
  (pilote Vulkan Intel, lecture en 0x168, aussi un pointeur nul), pile d'un fil de travail ; 5 dumps de l'éditeur : même adresse, aussi un fil de travail.
- Le jeu fait tourner au chargement, dans le `WorkerThreadPool`, des constructions qui créent des maillages, des matériaux et des shaders
  (donjon, grotte, village, **préparation des ennemis**, peintures de textures : `FilVerrou`) pendant que le rendu est en fil séparé
  (`rendering/driver/threads/thread_model=2`, ajouté le 20/11 ; le moteur le qualifie lui-même d'« expérimental, risque de plantages »).
- Non reproduit ici : 6 « nouvelle partie » de l'exe 9 en A/B (défaut / `thread_model=1`) sur l'Iris Xe, 0 plantage dans les deux séries
  (voir § 7). La cause racine n'est donc **pas prouvée par un test avant/après** ; ce qui est établi : fil de travail + pilote Intel.
- Mesures prises : (1) journal de diagnostic, (2) repli automatique en fil séquentiel puis OpenGL, (3) `Hollowrim_sur.bat`. Piste de correctif
  de fond si le journal de l'ami confirme « Ennemis : … préparation commence » comme dernière ligne : faire bâtir les gabarits d'ennemis sur le
  fil principal, un par image, derrière l'écran de chargement (coût estimé : quelques secondes de chargement en plus, à mesurer).

## 4. Options > Affichage > « Pilote graphique »

Auto / Vulkan / Direct3D 12 / OpenGL (compatibilité). Prend effet au **redémarrage** (le jeu se relance seul au prochain lancement avec
`--rendering-method/--rendering-driver`). La 3e colonne indique le pilote en cours et un éventuel mode sûr. En OpenGL, « Détail des sorts » est forcé sur Rétro.

## 5. Ce qui change en OpenGL (Compatibility)

Limites officielles du moteur Compatibility (docs.godotengine.org, « Renderers » et « System requirements ») : pas de SSR/SSIL/SDFGI/brouillard
volumétrique/VoxelGI, pas d'occlusion de lumière par contact, pas de compute shader ni de `RenderingDevice`, 8 omni + 8 spot par maillage,
pas de DoF ni de traînées de particules, pas de TAA/FXAA, couleur RGBA8 LDR.

Adaptations faites dans le code (le rendu Vulkan reste identique : tout est sous `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY`) :

| Sujet | Cause | Traitement |
|---|---|---|
| Décor lointain (montagnes, château) recouvrait le monde | OpenGL : espace de clip z de −w à +w, Vulkan de 0 à w (les deux en reverse-Z) | `shaders/compat_gpu.gdshaderinc : z_clip_lointain` ; testé par `outils/test_compat_profondeur.gd` |
| Eau, rayons de lumière : profondeur lue de travers | NDC z différents | `ndc_profondeur()` (même fichier) |
| Plus de 256 instances à `instance uniform` | le tampon OpenGL est limité à 4096 emplacements, 16 par instance (Vulkan : 16 384) | flash de touche (`eclair`) en `uniform` simple sur ps1, ps1_bati, ps1_interieur, crypte, ps1_draugr, ps1_perso : plus de flash de touche par instance sur ces corps et décors |
| Couche fine de la magie (détail Moyen/Élevé) | demande `RenderingDevice` (compute + Compositor) | indisponible : Rétro (déjà prévu par `CoucheMagie.possible()`) |

`outils/audit_instances_uniformes.gd` compte les instances (avant : 4 081 ; après, en OpenGL : 490 matériaux, dont 298 de `ps1_perso` encore décomptés par
le script faute de pouvoir évaluer les `#if` dans chaque cas).

## 6. Direct3D 12 : ce qui manque

L'export Windows ne livre ni `D3D12Core.dll` (Agility SDK) ni les DLL ANGLE : `application/export_d3d12` et `export_angle` sont à « Auto »
(le plugin d'export ne copie ces DLL que si elles sont à côté du modèle d'export, ce qui n'est pas le cas des modèles personnalisés d'ici).
Constat de cette session : malgré cela, Direct3D 12 (12_0) démarre et charge sur l'Iris Xe, dans l'éditeur et dans l'exe 9 (1/1). Les « 4 plantages sur 4 » notés avant ce chantier restent inexpliqués. Il reste un choix manuel ; il n'est pas dans la chaîne de repli après plantage.

## 7. Mesures et tests (Iris Xe i5-1145G7, PC partagé avec d'autres agents : chiffres indicatifs)

- Rendus comparés : `Jeux/rendus/compat_gpu_2026-12-01/planche_monde.png` (village jour/nuit, camp, crypte ; Vulkan | Direct3D 12 | OpenGL) et
  `planche_magie.png` (Direct3D 12 | OpenGL ; la série Vulkan a été interrompue). Les 3 pilotes affichent le monde ; différences OpenGL : halos additifs plus faibles,
  montagnes de nuit plus sombres, flamme de torche un peu différente, pas de flash de touche sur les corps/décors (§ 5), « Détail des sorts » forcé en Rétro.
- Jeu exporté (exe 9 + 4d1507bf), « nouvelle partie » via `--test-titre=nouvelle` : OpenGL 1/1 OK, Vulkan 1/1 OK, Direct3D 12 1/2 OK (le 2e tué par la pause demandée, pas un plantage).
- A/B plantage : exe 9 défaut 3/3 OK + fil séquentiel 3/3 OK + 2 lancements de base OK : le plantage n'a pas été reproduit.
- Banc FPS de l'éditeur (`outils/captures_compat_gpu.sh … fps`, 15 s, jour, charge de la machine non maîtrisée) : Vulkan crypte 37 / combat 48 i/s ; Direct3D 12 témoin 32, crypte 35, combat 39 i/s ;
  OpenGL témoin 13 i/s (1 seule mesure, 2 autres jeux actifs : à refaire au calme). **Pas de conclusion chiffrée fiable sur OpenGL** : mesure à refaire quand la machine est libre.
- Repli : essai réel (APPDATA isolé) marqueur « niveau 0 » posé à la main → au lancement suivant journal « ne s'est pas terminé normalement », niveau 1 enregistré, relance avec `--render-thread safe`
  (le fils reçoit `--pilote-niveau=1 --pilote-relance`, aucune boucle).
- Piège trouvé pendant les essais : `OS.get_cmdline_args()` **ne rend pas** les arguments que le moteur consomme (`--render-thread`, `--rendering-driver`, `--path`…). Le niveau de relance voyage donc
  en argument utilisateur (`--pilote-niveau=N`, `--pilote-relance`, `--pilote-fixe` des .bat), tous admis par `Jeu.mode_outil` (sinon le jeu relancé se croirait en mode test).
- `test_combat_coop` : ÉCHEC sur l'invité (« barrière connectes ») avec une SCRIPT ERROR dans `outils/test_combat_coop.gd:181` côté hôte, fichier non touché par ce chantier ;
  pas comparé à la base faute de temps : à vérifier sur 4d1507bf.

## 8. Configuration annoncée

Sources : docs.godotengine.org, « System requirements ».

- Minimale : Windows 10/11 64 bits ; carte graphique compatible **OpenGL 3.3** (ex. Intel HD Graphics 2500 / AMD Radeon R5) pour le mode OpenGL,
  ou **Vulkan 1.0** / Direct3D 12 niveau 12_0 (ex. Intel HD 510, Skylake) pour le rendu normal ; 8 Go de mémoire ; ~1 Go d'espace disque.
- Recommandée : Vulkan 1.2 (ex. GTX 1050, RX 460) ; 60 images/s mesurées sur Intel Iris Xe en Vulkan (voir § 7).
- Le mode OpenGL est plus lent et un peu moins détaillé : annoncer « fonctionne » et non « identique ».

## 9. Intel Arc / Iris Xe

- Pilote : mettre à jour le pilote graphique Intel (Intel Driver & Support Assistant, intel.com) avant tout ; les plantages relevés sont dans `igvk64.dll` (pilote Vulkan Intel).
- Un ami qui installe DXVK (traducteur DirectX → Vulkan, pour d'autres jeux Steam) ne change rien au rendu de Hollowrim : DXVK vit dans le dossier de chaque jeu ; Hollowrim utilise le Vulkan du pilote directement.
- Si le jeu plante au lancement d'une partie : relancer (le repli se fait seul), sinon double-cliquer sur `Hollowrim_sur.bat` puis, si ça replante, `Hollowrim_compat.bat`.
- Envoyer `%APPDATA%\Hollowrim\logs\diagnostic_chargement_precedent.log` : la dernière ligne dit où le chargement s'est arrêté.

## 10. Correctif de fond : plus de construction de rendu dans les fils (2026-12-01, 2e passe)

- `FilVerrou.lancer` exécute désormais les constructions tout de suite sur le fil appelant (comme en `--headless`) ; `--fils` rétablit les vrais fils (A/B).
  Sites déplacés sur le fil principal : donjon de la crypte (`tertre.gd`), extérieur et intérieur de la grotte (`grotte_acces.gd` ×3), intérieurs du village
  et fil paresseux (`village.gd` ×2), préparation des ennemis (`ennemis_nordiques.gd`, via `FilVerrou.lancer`).
  Restés en fil (calcul pur, aucun objet moteur) : `arriere_plan._calculer`, `casse_objets` (découpe en tableaux), `crypte_decor._peindre` et `grotte_decor._peindre_g`
  (Image), sauvegarde automatique (écriture de fichier). `Prechargement` / `Sons.precharger` passent par le chargeur du moteur (`ResourceLoader.load_threaded_request`).
- Pas de découpage « un gabarit par image » : chaque construction reste d'un bloc (le moteur ne dessine plus pendant ~2 à 9 s par bloc : l'écran de chargement s'anime moins).
- Temps de chargement (éditeur, `--test-titre=nouvelle`, 3 paires alternées, machine partagée) : avec fils 52,0 / 48,5 / 44,5 s (moy. 48,3) ; sans fils 64,1 / 79,5 / 54,7 s (moy. 66,1) : **+37 %, au-dessus des 20 % visés**.
  Où ça coûte (journal) : donjon 5 à 9 s, grotte 3 à 4 s, ennemis 2 s, intérieurs du village : ces blocs, avant en parallèle du fil principal, s'additionnent maintenant. L'exe exporté mesure 31 à 61 s (médiane ~40 s) sur 10 lancements.
- Exe exporté, 10 « nouvelle partie » de suite (APPDATA isolé) : 10/10 OK, 0 marqueur de plantage restant (`Jeux/rendus/compat_gpu_2026-12-01/exe10/`). Le plantage Intel n'a jamais été reproduit sur l'Iris Xe, avant comme après : ce résultat ne prouve pas la correction.
- `thread_model` 2 (fil séparé) contre 1 (séquentiel), banc FPS de l'éditeur, jour, 2 répétitions, machine partagée (2 à 4 autres jeux actifs) :
  mode séquentiel : témoin 59 / 62 i/s, combat 86 / 62 ; mode séparé : témoin 47 / 35, combat 47 / 53 ; à-coups > 33 ms : 0, 0, 0, 4 contre 6, 15, 75, 12.
  Aucun gain visible pour le fil séparé dans ces mesures (bruitées). Proposition : repasser `rendering/driver/threads/thread_model` à 1 (le moteur qualifie 2 d'expérimental). Non appliqué sans accord.
