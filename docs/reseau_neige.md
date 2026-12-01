# Neige en multijoueur : prédiction locale (net/neige_prediction)

Symptôme du playtest : traces de pas, brûlures et fonte de la neige par le feu en retard, voire absentes chez les autres joueurs.

## Cause racine
- Le masque de neige (`EffetsSol`) est PUREMENT LOCAL. Chez celui qui agit, l'effet est écrit dans la même image que l'action.
- Mais aucun message ne portait les traces de pas ni les jets canalisés (feu, électricité, ténèbres) : un avatar distant ne fait pas tourner
  `joueur.gd` (`_physics_process` sorti si `est_local` faux) et `EffetsMagie.jet` n'était jamais rejoué chez les observateurs.
  Résultat : chez l'observateur, ces effets n'apparaissaient JAMAIS.
- Les impacts de sorts (boule de feu, zone, décharge, chaîne) étaient déjà rejoués par `ReseauProjectiles` (sort_spawn / sort_fx) :
  délai observateur = demi-latence (incompressible sans horloge commune).

## Correctif
- `scripts/reseau/reseau_sol.gd` (`ReseauSol`) : évènement fiable `sol_fx` {g, de, p, ...} annoncé APRÈS l'effet local (prédiction).
  Genres : `pas`, `saut`, `atterrissage`, `jet` (point du sol déjà résolu chez l'auteur, ≤ 10 /s).
- L'hôte relaie aux autres invités (même schéma que `ReseauProjectiles._relais`).
- Pas de doublon : identifiant « pair:n » retenu par l'auteur à l'envoi (anneau de 256) ; un évènement portant mon `de` ou un identifiant déjà vu est ignoré.
- `EffetsSol` : `pas_distant`, `saut_distant`, `atterrissage_distant`, `jet_distant` (observateur) ; cœur du jet extrait dans `_jet_au_sol` (commun).
- Eau : inchangé. `EffetsSol.est_neige` (qui exclut lacs et mares) juge côté récepteur ; aucun nouvel effet sur l'eau.
- Fuite : `EffetsSol._jets` (état par main, clé = id de nœud) n'était jamais purgé ; purge toutes les 10 s des mains inactives depuis 5 s.

## Audit libération (session longue)
- Masques, relief : tableaux de taille fixe (fenêtre torique 320x320). Rien ne grandit.
- `GerbePixels` : pool fixe de GPUParticles3D (TAILLE_POOL) recyclé en tourniquet.
- Blocs de glace : `MAX_BLOCS` = 10, le plus ancien libéré ; `GlaceFondante` se libère seule en fin de fonte.
- Étincelles d'électricité : timers avec `WeakRef`, sans capture forte.
- `_marcheurs` : entrées effacées dès que le marcheur disparaît. `_jets` : corrigé (voir ci-dessus).
- `ReseauSol` : journal de test seulement ; `_vus` borné.

Test : `bash outils/test_neige_pred.sh [latence_ms] [--sans-prediction]` (2 Godot headless, ENet local, délais en images à 60 /s).
