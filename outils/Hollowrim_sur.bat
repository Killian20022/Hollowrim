@echo off
rem Hollowrim en Vulkan avec le rendu en fil sequentiel (--render-thread safe). A essayer si le jeu plante au chargement d une partie.
"%~dp0Hollowrim.exe" --render-thread safe -- --pilote-fixe
