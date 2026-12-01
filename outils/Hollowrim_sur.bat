@echo off
rem Hollowrim en Vulkan, mode sur : rendu en fil sequentiel et chargement sans fils de travail (plus lent). A essayer si le jeu plante au chargement.
"%~dp0Hollowrim.exe" --render-thread safe -- --pilote-fixe --sans-fils
