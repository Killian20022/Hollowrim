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
  1. niveau 1 : même pilote, **chargement sûr** (aucune construction de rendu dans un fil de travail : `FilVerrou.sans_fil`) ;
  2. niveau 2 : **OpenGL 3.3** + chargement sûr.
  (Le rendu est désormais en fil séquentiel par défaut : `thread_model=1`, voir § 10.)
- Choisir un pilote dans les Options remet le repli à zéro. `PiloteGraphique.NIVEAU_MAX = 2` : jamais de boucle infinie.
- Limite : un plantage **avant le premier script** (ouverture du pilote lui-même) ne laisse pas de marqueur. Pour ce cas : `Hollowrim_sur.bat`
  (Vulkan, chargement sûr) et `Hollowrim_compat.bat` (OpenGL), livrés à côté de l'exe.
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

## 10. Correctif de fond (2026-12-01, 2e passe) : état final

Constat : les 10 minidumps sont dans des fils du `WorkerThreadPool` ; le rendu était en fil séparé (`thread_model=2`) pendant que ces fils créaient maillages et matériaux.
Décisions :

1. **`rendering/driver/threads/thread_model=1`** (séquentiel) par défaut. Banc FPS de l'éditeur (jour, 2 répétitions, machine partagée) : séquentiel témoin 59 / 62 i/s, combat 86 / 62 ;
   séparé témoin 47 / 35, combat 47 / 53 ; images > 33 ms : 0, 0, 0, 4 contre 6, 15, 75, 12. Pas de gain visible du fil séparé ; le moteur le déclare expérimental.
2. **Vrais fils par défaut** pour les constructions (chargement rapide). **« Chargement sûr »** = `FilVerrou.sans_fil` : les constructions s'exécutent tout de suite sur le fil appelant. Actif avec :
   l'argument `--sans-fils`, la case Options > Affichage > « Chargement sûr (plus lent) » (`user://pilote_graphique.cfg`, `chargement_sur`), le niveau ≥ 1 du repli après plantage, et `Hollowrim_sur.bat` / `Hollowrim_compat.bat`.
   Sites concernés : donjon (`tertre.gd`), grotte (`grotte_acces.gd` ×3), village (`village.gd` ×2), ennemis (`ennemis_nordiques.gd`). Restent toujours en fil (calcul pur) :
   `arriere_plan._calculer`, `casse_objets`, `crypte_decor._peindre`, `grotte_decor._peindre_g`, sauvegarde automatique.
3. Coût du chargement sûr, mesuré en passe 1 (éditeur, 3 paires) : avec fils 48,3 s en moyenne, sans fils 66,1 s (+37 %) ; donjon 5 à 9 s, grotte 3 à 4 s, ennemis 2 s, intérieurs du village.
4. Mesures de l'exe exporté : voir § 11.

## 11. Mesures de l'exe exporté (config par défaut) et conduite à tenir pour l'ami

Exe exporté (commit de cette passe), « nouvelle partie » via `--test-titre=nouvelle`, APPDATA isolé, Iris Xe, machine partagée (`Jeux/rendus/compat_gpu_2026-12-01/exe_defaut/`) :

- **Configuration par défaut** (thread_model 1 + vrais fils) : 5/5 OK, temps de chargement du monde 42,1 / 32,2 / 24,9 / 29,3 / 47,5 s (médiane 32,2 s).
- **`--sans-fils`** : 2/2 OK, 49,2 / 42,5 s (même machine, mesures bruitées ; compter environ +30 à +40 % d'après la passe 1).
- Aucun marqueur de plantage resté. Le plantage Intel n'a jamais été reproduit sur l'Iris Xe : ces essais ne prouvent pas la correction.

### Ce que l'ami doit essayer, dans l'ordre
1. Lancer `Hollowrim.exe` normalement (pilote du moteur, Vulkan sur Arc/Iris).
2. Si le jeu plante au chargement d'une partie : **le relancer**. Le plantage est détecté au lancement suivant ; le jeu se relance seul en **mode sûr** (chargement sûr, puis OpenGL si ça replante).
3. Si ça replante encore ou si rien ne se relance : double-cliquer sur `Hollowrim_sur.bat` (Vulkan, rendu séquentiel, chargement sûr).
4. Sinon : `Hollowrim_compat.bat` (OpenGL 3.3, rendu séquentiel, chargement sûr).
5. Dans tous les cas, envoyer le fichier **`%APPDATA%\Hollowrim\logs\diagnostic_chargement_precedent.log`** (le lancement qui a planté ; sa dernière ligne = dernière étape atteinte) et, si possible, `%APPDATA%\Hollowrim\logs\godot.log`. Si le jeu a tourné normalement après le plantage, c'est `diagnostic_chargement_precedent.log` qui garde le plantage ; sinon `diagnostic_chargement.log`.
