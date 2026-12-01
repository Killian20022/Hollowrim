@echo off
rem Hollowrim en mode compatibilite : OpenGL 3.3, rendu en fil sequentiel, chargement sans fils de travail.
rem A utiliser si Hollowrim_sur.bat plante aussi. Meme jeu, un peu moins de details (docs/COMPAT_GPU.md).
"%~dp0Hollowrim.exe" --rendering-method gl_compatibility --rendering-driver opengl3 --render-thread safe -- --pilote-fixe --sans-fils
