// Flocons de la météo (scripts/fx/pixel_fx_neige.gd, PixelFX monde passe 2) : chaque flocon est un CARRÉ de 1 à 2 pixels de l'écran, ou une CROIX de
// 3 pixels près de l'œil, accroché à la grille des pixels (même accroche que gerbe_pixels.gdshaderinc : aucun scintillement de demi-pixel).
// Deux tons (blanc bleuté / bleu-gris) tirés par flocon : le blanc se lit sur les sapins et la nuit, le bleu-gris sur la neige et le ciel clair de jour.
// Un flocon plus petit qu'un demi-pixel (loin) n'est pas dessiné : la densité à l'écran reste régulière. Fondu en tramage à moins de 1,5 m de l'œil.
// Pas de texture, pas de lecture d'écran : compatible Mobile et Compatibility. Passe ensuite par ps1_post comme le reste du monde.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 clair : source_color = vec3(0.94, 0.97, 1.0);
uniform vec3 ombre : source_color = vec3(0.60, 0.69, 0.82);
uniform float part_ombre = 0.5;      // part des flocons dans le ton bleu-gris
uniform float px_max = 3.0;          // taille maximale à l'écran (pixels)
uniform float seuil_loin = 0.55;     // en dessous (px réels), le flocon n'est pas dessiné

varying float v_ton;
varying float v_dist;
varying float v_px;
varying vec2 v_uv;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	vec4 centre = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3, 1.0));
	float s = length(MODEL_MATRIX[0].xyz);
	vec2 vp = VIEWPORT_SIZE;
	float w = max(centre.w, 0.0001);
	float reel = s * abs(PROJECTION_MATRIX[1][1]) / w * vp.y * 0.5;   // pixels de l'écran que le flocon couvrirait
	float h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	v_ton = h;
	v_dist = length(c3 - INV_VIEW_MATRIX[3].xyz);
	float px = clamp(floor(reel + 0.5), 1.0, px_max);
	v_px = px;
	if (reel < seuil_loin * (0.75 + 0.5 * h) || s < 0.000001) {
		px = 0.0;
	}
	vec2 p = (centre.xy / w * 0.5 + 0.5) * vp;
	p = mod(px, 2.0) > 0.5 ? floor(p) + 0.5 : floor(p + 0.5);
	p += VERTEX.xy * px;
	v_uv = VERTEX.xy;
	POSITION = vec4((p / vp * 2.0 - 1.0) * centre.w, centre.z, centre.w);
}

void fragment() {
	// près de l'œil : tramage (jamais un gros carré collé à l'objectif)
	float k = smoothstep(0.4, 1.5, v_dist);
	float bruit = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (bruit > k) {
		discard;
	}
	// croix de 3 pixels : les coins sont retirés
	if (v_px > 2.5 && abs(v_uv.x) > 0.17 && abs(v_uv.y) > 0.17) {
		discard;
	}
	vec3 c = v_ton < part_ombre ? ombre : clair;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));   // sRVB -> linéaire
	ALBEDO = c;
	ALPHA = 1.0;
}
