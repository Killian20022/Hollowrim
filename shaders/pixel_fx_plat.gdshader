// PixelFX posé À PLAT (v2) : un sprite vu de dessus-en-biais (ondes, éclaboussure d'eau) remis à l'échelle sur le plan de la surface,
// pour les effets d'eau vus de loin. Filtre au plus proche, pas d'éclairage ; passe ensuite par ps1_post comme tout le monde.
// Les sprites PixelFX sont dessinés écrasés (rapport SY ~ 0,2-0,3) : `taille_m` rend la profondeur d'origine.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D planche : source_color, filter_nearest, repeat_disable;
uniform float eclat = 1.0;
instance uniform vec4 cadre = vec4(0.0, 0.0, 1.0, 1.0);   // case courante (UV de la planche)
instance uniform vec4 teinte = vec4(1.0);                  // rgb multiplie, a = opacité
instance uniform vec2 taille_m = vec2(1.0);                // taille du plan en mètres (x, z)
instance uniform vec2 pivot = vec2(0.5);                   // pivot dans le cadre (0..1, depuis le haut gauche)

void vertex() {
	vec2 q = (UV - pivot) * taille_m;
	VERTEX = vec3(q.x, 0.0, q.y);
}

void fragment() {
	vec4 t = texture(planche, UV * cadre.zw + cadre.xy);
	float a = t.a * teinte.a;
	if (a <= 0.01) {
		discard;
	}
	ALBEDO = t.rgb * teinte.rgb * eclat;
	ALPHA = a;
}
