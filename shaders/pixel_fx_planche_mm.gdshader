// Planche PixelFX jouée par un MultiMesh (fx/meteo_v2, 2026-12-02) : des dizaines de sprites animés du pack (assets/fx/pixelfx, ex. eau_pas) en UN appel de dessin.
// Même rendu que pixel_fx_monde.gdshaderinc (caméra du monde, pixel de sprite = nombre entier de pixels de l'écran, nearest) mais l'image courante est calculée ICI
// depuis la date de naissance : le script n'écrit l'instance qu'une fois, à sa naissance. Planche en grille régulière (colonnes x lignes, case = taille_px).
// INSTANCE_CUSTOM = (naissance s, échelle, vitesse de lecture, miroir : impair = retourné en x ; + 2 = planche réduite de moitié). Instance morte (lecture finie) : hors écran.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D planche : source_color, filter_nearest, repeat_disable;
uniform vec2 grille = vec2(7.0, 2.0);          // colonnes, lignes
uniform float nb_images = 14.0;
uniform float ips = 24.0;
uniform vec2 taille_px = vec2(34.0, 28.0);     // case, en pixels de sprite
uniform vec2 pivot_px = vec2(17.0, 22.0);      // depuis le haut gauche de la case
uniform float m_par_px = 0.015;
uniform float maintenant = 0.0;
uniform float distance_max = 9.0;
uniform float fondu_loin = 2.0;                // m : fondu en damier avant distance_max
uniform vec3 teinte : source_color = vec3(1.0);
uniform float opacite = 1.0;

varying flat vec4 v_cadre;
varying flat float v_miroir;
varying flat float v_tram;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float age = (maintenant - INSTANCE_CUSTOM.x) * max(INSTANCE_CUSTOM.z, 0.05);
	float img = floor(age * ips);
	float dist = length(centre - INV_VIEW_MATRIX[3].xyz);
	vec4 cc = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre, 1.0));
	if (age < 0.0 || img >= nb_images || dist > distance_max || cc.w < 0.3) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float col = mod(img, grille.x);
		float lig = floor(img / grille.x);
		vec2 du = vec2(1.0) / grille;
		v_cadre = vec4(col * du.x + 0.01 / (grille.x * taille_px.x), lig * du.y + 0.01 / (grille.y * taille_px.y), du.x * (1.0 - 0.02 / taille_px.x), du.y * (1.0 - 0.02 / taille_px.y));
		v_miroir = mod(INSTANCE_CUSTOM.w, 2.0);
		v_tram = clamp((distance_max - dist) / max(fondu_loin, 0.01), 0.0, 1.0);
		vec2 vp = VIEWPORT_SIZE;
		float w = max(cc.w, 0.0001);
		vec2 pc = floor((cc.xy / w * 0.5 + 0.5) * vp + 0.5);
		float foc = abs(PROJECTION_MATRIX[1][1]) * vp.y * 0.5;
		float s = m_par_px * INSTANCE_CUSTOM.y * foc / w;
		s = s >= 1.0 ? floor(s + 0.5) : 1.0;   // jamais de sous-pixel : la planche reste nette (le fondu de loin la retire avant qu'elle ne soit trop grosse)
		s = min(s, 6.0);
		if (INSTANCE_CUSTOM.w > 1.5) {
			s = s > 1.5 ? floor(s * 0.5 + 0.5) : 0.5;   // planche RÉDUITE (passe 2, éclaboussure sous les gouttes de toit) : un texel sur deux, toujours au plus proche
		}
		vec2 off = (VERTEX.xy + 0.5) * taille_px - vec2(pivot_px.x, taille_px.y - pivot_px.y);
		off.y *= (PROJECTION_MATRIX[1][1] < 0.0 ? -1.0 : 1.0);
		vec2 p = pc + off * s;
		// profondeur avancée vers l'œil : la moitié proche de l'anneau ne passe pas sous la surface de l'eau
		vec3 vers_cam = normalize(INV_VIEW_MATRIX[3].xyz - centre);
		vec4 cz = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre + vers_cam * 0.35 * INSTANCE_CUSTOM.y, 1.0));
		POSITION = vec4((p / vp * 2.0 - 1.0) * cc.w, cz.z / max(cz.w, 0.0001) * cc.w, cc.w);
	}
}

void fragment() {
	vec2 uv = UV;
	if (v_miroir > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec4 t = texture(planche, uv * v_cadre.zw + v_cadre.xy);
	if (t.a < 0.5) {
		discard;
	}
	if (v_tram < 1.0) {
		vec2 q = floor(FRAGCOORD.xy);
		if (fract((q.x + 2.0 * q.y) * 0.25) + 0.125 > v_tram) {
			discard;   // fondu de loin en tramage ordonné, net
		}
	}
	ALBEDO = t.rgb * teinte;
	ALPHA = opacite;
}
