@echo off
rem Hollowrim en mode compatibilite : rendu OpenGL 3.3 (au lieu de Vulkan / Direct3D 12) et rendu en fil sequentiel.
rem A utiliser si le jeu plante au lancement ou au chargement d une partie (pilote graphique Intel, vieille carte).
rem Meme jeu, un peu moins de details (voir docs/COMPAT_GPU.md). A garder a cote de Hollowrim.exe.
"%~dp0Hollowrim.exe" --rendering-method gl_compatibility --rendering-driver opengl3 --render-thread safe -- --pilote-fixe
