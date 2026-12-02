# Météo dynamique (fx/meteo, 2026-12-01)
Code : `scripts/meteo/meteo.gd` (états, climats, réseau, lumière), `scripts/fx/pixel_fx_pluie.gd` (gouttes, impacts, bancs de brume), `pixel_fx_eclair.gd`,
`PixelFxEau.pluie(i)` (anneaux sur l'eau), `PixelFxNeige.regler`, `EnvMaison.densite_meteo`. Shaders : `pixel_fx_goutte|impact|brume|eclair.gdshader`.
États : clair, neige_legere, neige_forte, blizzard, averse, orage, brume. Fondus ~14 s ; durée d'un état 90-230 s tirée au poids du climat de l'hôte.
Climats : `Meteo.CLIMATS` (vallée, forêt, plaine, montagne) ; altitude H_VALLEE / H_MONTAGNE ou `declarer_zone(centre, rayon, climat)` (priment). Neige -> pluie si froid < 0,2-0,45 ; pluie -> neige si froid > 0,8-0,95.
Options : Affichage > « Météo dynamique » (défaut oui), `--sans-meteo`, `--meteo=<état>|auto` (+ `--meteo-net` : sans fondu). En mode outil la météo n'existe qu'avec `--meteo=`.
Réseau : `exporter()/importer()` dans le dictionnaire du monde vivant (clé "m") ; éclairs = évènement « mv_eclair » (azimut monde + graine).
Tests : `outils/test_meteo.gd`, `outils/test_pixel_fx.gd` ; captures/FPS : `outils/capture_meteo.gd` ; montage : `outils/film_meteo.py`.
