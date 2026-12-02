# Sort « Arrêt du temps » (branche sort/arret_temps, 2026-12-02)

Sort spécial de l'école **esprit** : coûte TOUTE la mana, fige le monde ennemi 5 s. Code : `scripts/magie/arret_temps.gd` (`ArretTemps`).

## Obtenir et lancer
- **Sort de départ** : `data/magie/inventaire.json` > `sorts_depart` contient `arret_temps` (nouvelle partie = connu d'office, aussi en période de test `PERIODE_TEST_EQUIPEMENT` / `--test-butin`).
- Il se trouve dans l'écran du sac (I) > onglet Sorts, à mettre dans une main ; ou **raccourci Z** (touche physique Z du QWERTY, `Touches` > « Arrêt du temps », remappable) : met le sort en main gauche, un 2e appui rend la main d'avant. Puis clic de la main.
- Conditions : barre de mana **pleine** (sinon « Pas assez de mana : la barre doit être pleine. »), pas déjà actif, pas en recharge. Coût = toute la barre (`mana_max`, perks de coût sans effet). Recharge 65 s depuis le lancement (= 60 s après la fin). Incantation 0,45 s, récupération 1,2 s, jamais interrompu.
- `data/sorts/arret_temps.tres` (`portee_mode = 11`, nouvelle valeur `DonneesSort.Portee.ARRET_TEMPS`).

## Ce qui est figé (5 s, `ArretTemps.DUREE`) — jamais de `Engine.time_scale`
| Cible | Comment | Reprise |
|---|---|---|
| Ennemis, bêtes, faune (groupes `ennemis`, `bete_quat`, `faune`, vivants) | `process_mode = DISABLED` (IA, animation, physique, tweens, statuts), collision gardée (`disable_mode = KEEP_ACTIVE` : on peut les frapper), particules `speed_scale 0`, sons 3D en pause | modes rendus ; ceux gelés par SalleActive pendant l'arrêt gardent leur état (`_mode_avant` corrigé) |
| Projectiles ENNEMIS en vol (flèche, givre, sorts du mage : `Projectile`, `ProjectileSort.vise == "joueur"`) | `process_mode = DISABLED` | repartent où ils sont |
| Ragdolls en mouvement (`PhysicalBone3D`), objets physiques en mouvement (`RigidBody3D`, hors objet tenu en télékinésie) | passage en statique / `freeze`, vitesses mémorisées | vitesses rendues |
| Particules du monde (hors joueur, ses sorts et ses alliés), planches PixelFX en cours | `speed_scale 0` / `set_process(false)` | rendues |
| Ennemis et projectiles ennemis APPARUS pendant l'arrêt | figés à leur arrivée (`SceneTree.node_added`) | idem |

Libres : le lanceur, ses alliés (avatars), les flèches et sorts du joueur et des alliés, les objets qu'on lance pendant l'arrêt, les PNJ non hostiles, l'eau, le cycle jour / nuit.
**Coups sur un figé** (choix : le plus fiable et lisible) : les dégâts s'appliquent tout de suite (PV, chiffres, sang, mort immédiate avec ragdoll libre) ; l'élan de recul (`_recul` des draugr) reste mémorisé et les projette à la reprise ; l'animation de réaction ne se joue qu'à la reprise.

## Coop
L'hôte décide. Invité : `arret_demande` -> l'hôte valide (pair connu, pas déjà actif, 4 s mini entre deux demandes) -> diffuse `arret_debut` à TOUS (lanceur compris). Seul l'hôte peut émettre `arret_debut`. Chaque machine fige ses propres ennemis (les marionnettes de l'invité aussi) et ses copies de projectiles ennemis ; les avatars restent libres. Solo : même code sans réseau. La mana est payée chez le lanceur.

## Visuel et sons
- Planche PixelFX `assets/fx/pixelfx/arret_temps.*` (pack, `arcane/time-stop`, palette froide + or, `outils/pixelfx/config_arret_temps.json`) : l'horloge qui s'ouvre, ralentit, se fige, se fêle, éclate, à 3,4 m devant l'œil. Coupée par l'option PixelFX / `--sans-pixelfx` (l'effet de jeu reste).
- Post-traitement (`shaders/ps1_post.gdshader`, uniforms `arret_gel`, `arret_onde`, `arret_inv`, `arret_flash`) : inversion 0,32 s au déclenchement, onde qui part du centre de l'écran (0,85 s) et laisse derrière elle un monde gris-bleu à contraste relevé, anneau lumineux au front ; reprise : retrait du gris puis flash blanc 0,3 s. Compte à rebours « TEMPS ARRÊTÉ 4,3 s » en haut de l'écran du lanceur.
- Sons `assets/sons/arret_temps/` (générés par `outils/gen_sons_arret_temps.py`) : `lancement`, `bourdon` (5 s, bourdon + tic-tac), `reprise`.
- **CRI** : `cri_arret_temps.ogg` (ou `.wav`) déposé dans `assets/sons/arret_temps/` est joué au lancement ; sinon `cri_arret_temps_provisoire.wav` (voix de synthèse). Texte prévu : « TÍMI… STÖÐVAAA ! » (surtout pas la réplique protégée « ZA WARUDO »). Après dépôt : `godot --headless --path . --import`.

## Tests
- `outils/test_arret_temps.gd` (dans `tous_les_tests.sh`) : refus mana non pleine, coût total, recharge, ennemi / flèche ennemie / objet physique / particules figés 5 s, lanceur et flèche du joueur libres, coup sur un figé, reprise (modes rendus), recast refusé, coop simulée (début accepté seulement de l'hôte, demande d'un pair inconnu refusée), ennemi apparu pendant l'arrêt.
- Coop réelle : `bash outils/test_arret_temps_coop.sh` (hôte + invité). Sorts identiques hôte / invité : `bash outils/test_sorts_hote.sh`.
- Film : `outils/video_arret_temps.gd` (`--decor=jour|crypte`, **`--sans-hud`** sinon le compteur IPS revient si l'option est cochée ; voir l'en-tête). Le jeu rend en 640x360 : agrandir ×2 au plus proche (`scale=1280:720:flags=neighbor`).
- Références : `Jeux/references/arret_temps/` (Dishonored, Quantum Break, Superhot ; `references.png`, `NOTES.txt`).

## Rendu pendant l'arrêt (passe 2)
- Créatures figées : `shaders/fige_temps.gdshader` posé en `material_overlay` (si vide) — liseré de givre net bleu-gris + rares paillettes, accroche ps1 ; retiré à la reprise.
- Mains/arme en couleur : SubViewport « masque » (calque 1<<15 posé sur les GeometryInstance3D de `joueur.mains`, caméra recopiée chaque image) lu par `ps1_post` (`arret_masque`) pour exclure ces pixels du gris.
- Sang gardé rouge dans le gris (accent) ; particules nées pendant l'arrêt figées après 0,12 s (gerbes suspendues au lieu de bouillie).
- Texte « TEMPS ARRÊTÉ x s » : police pixel ×2, contour, centré en haut. Flash de reprise 0,8 sur 0,35 s.
- Film : décor de jour garni d'épicéas/arbre mort/rochers existants (`_decor_jour`).

## Limites connues
- Les `await get_tree().create_timer()` d'un ennemi (coroutines) ne sont pas suspendus par `process_mode` ; les shaders animés par `TIME` (fourrure, eau) continuent.
- Un ragdoll créé par une mort PENDANT l'arrêt reste libre (voulu : le coup final se voit).
- Pas de capteur « barre pleine » dans le HUD : le refus s'affiche comme les autres refus de mana.
- **Cri** : la voix Gemini n'a pas pu être générée le 2026-12-02 (crédits Gemini épuisés, HTTP 402) ; le cri joué est encore `cri_arret_temps_provisoire.wav`. Pour le remplacer : `cd <dossier vide> && bun --env-file=<.env avec GEMINI_API_KEY> ~/hollowrim-voix/cri.ts`, choisir une prise, la déposer en `assets/sons/arret_temps/cri_arret_temps.wav`, puis `--import`. Aucune voix existante (ni extraite, ni imitée) : création originale seulement.
- `test_sons_magie` échoue sur « aucun nœud créé par sort » : échec DÉJÀ présent sur la base d0742f2a (vérifié), sans lien avec ce sort.
