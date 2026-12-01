// Différences de convention entre les moteurs de rendu (docs/COMPAT_GPU.md) : Mobile / Forward+ = profondeur « reverse-Z » dans [0, 1],
// Compatibility (OpenGL 3.3) = profondeur normale, espace de clip en z dans [-1, 1]. Dans les shaders Vulkan / Direct3D 12, ces
// fonctions donnent exactement le calcul d'origine.

// coordonnées normalisées (NDC) d'un point de l'écran dont la profondeur lue (hint_depth_texture) est d
vec3 ndc_profondeur(vec2 suv, float d) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return vec3(suv, d) * 2.0 - 1.0;
#else
	return vec3(suv * 2.0 - 1.0, d);
#endif
}

// z de clip (à écrire dans POSITION.z) d'un décor lointain placé « juste derrière le monde » : w = distance, sans être coupé par camera.far.
// Mobile : z_clip = w * r avec r = 0.02 / max(w, 40) (reverse-Z, r proche de 0 = loin). OpenGL (Godot 4.7 : lui aussi en reverse-Z, mais l'espace
// de clip va de -w à +w) : z_clip = w * (2 r - 1) donne la MÊME profondeur que sous Vulkan (testé : outils/test_compat_profondeur.gd).
float z_clip_lointain(float w) {
	float r = 0.02 / max(w, 40.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return w * (2.0 * r - 1.0);
#else
	return w * r;
#endif
}
