// Ruisselets au sol (fx/meteo_v2, passe 2 ; scripts/fx/pixel_fx_ruisseau.gd) : un filet d'eau d'UN pixel qui serpente (±1 px) le long de la pente,
// couleur de l'eau du projet (shaders/eau : c_peu / c_moyen), et deux reflets clairs (c_clair) qui GLISSENT vers le bas. Instance fixe par ruisselet
// (le script ne la réécrit que quand la liste change) : origine = départ au sol, colonne 0 de la base = trajet complet (3D, vers le bas).
// INSTANCE_CUSTOM = (graine, vitesse des reflets, 0, 0). `mouille` 0..1 : le filet apparaît depuis le haut quand le sol se trempe.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 eau : source_color = vec3(0.30, 0.52, 0.60);
uniform vec3 eau_sombre : source_color = vec3(0.16, 0.32, 0.50);
uniform vec3 reflet : source_color = vec3(0.62, 0.78, 0.88);
uniform float maintenant = 0.0;
uniform float mouille = 0.0;
uniform float distance_max = 15.0;

varying flat vec2 v_a;
varying flat vec2 v_b;
varying flat float v_graine;
varying flat float v_vit;
varying flat float v_lpx;
varying flat float v_tram;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	vec3 tr = MODEL_MATRIX[0].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float dist = length(c3 + tr * 0.5 - cam);
	float m = clamp(mouille * 1.8 - 0.45, 0.0, 1.0);   // longueur mouillée : 0 sous 25 %, tout le trajet à 80 %
	vec3 fin = c3 + tr * m;
	vec4 ca = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3 + normalize(cam - c3) * 0.10, 1.0));
	vec4 cb = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(fin + normalize(cam - fin) * 0.10, 1.0));
	if (m < 0.05 || dist > distance_max || ca.w < 0.2 || cb.w < 0.2) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec2 vp = VIEWPORT_SIZE;
		vec2 a = floor((ca.xy / ca.w * 0.5 + 0.5) * vp) + 0.5;
		vec2 b = floor((cb.xy / cb.w * 0.5 + 0.5) * vp) + 0.5;
		v_a = a;
		v_b = b;
		v_graine = INSTANCE_CUSTOM.x;
		v_vit = INSTANCE_CUSTOM.y;
		v_lpx = max(length(b - a), 1.0);
		v_tram = clamp((distance_max - dist) / 3.0, 0.0, 1.0);
		vec2 mid = (a + b) * 0.5;
		vec2 demi = abs(a - b) * 0.5 + vec2(3.0);
		vec2 p = mid + sign(VERTEX.xy) * demi;
		vec4 cz = (ca + cb) * 0.5;
		POSITION = vec4((p / vp * 2.0 - 1.0) * cz.w, cz.z, cz.w);
	}
}

void fragment() {
	vec2 q = floor(FRAGCOORD.xy) + 0.5;
	vec2 ab = v_b - v_a;
	float l2 = max(dot(ab, ab), 0.0001);
	float t = clamp(dot(q - v_a, ab) / l2, 0.0, 1.0);
	// méandre : décalage perpendiculaire de -1, 0 ou +1 pixel, par marches de 6 pixels (lit en escalier, pas de trait à la règle)
	vec2 nrm = normalize(vec2(-ab.y, ab.x) + vec2(0.0001));
	// méandre doux : le lit ne quitte sa ligne que d'un pixel, par longs paliers de 10 px (une fissure zigzague, l'eau non)
	float k = floor(t * v_lpx / 10.0 + v_graine * 3.0);
	float hk = fract(sin(k * 12.9898 + v_graine * 78.233) * 43758.5453);
	float off = hk < 0.35 ? 1.0 : 0.0;
	vec2 proche = v_a + ab * t + nrm * off;
	vec2 e = abs(q - floor(proche) - 0.5);
	if (max(e.x, e.y) > 0.5) {
		discard;
	}
	// trous rares (l'eau perle) et fondu de loin en tramage
	float h = fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453);
	if (h < 0.04 || (v_tram < 1.0 && h > v_tram)) {
		discard;
	}
	float px = t * v_lpx;
	vec3 c = (fract(sin(floor(px / 7.0) * 7.13 + v_graine * 51.0) * 43758.5453) < 0.25) ? eau_sombre : eau;
	// trois reflets clairs qui glissent vers le bas (t croissant), 3 pixels : tête blanche, corps eau claire
	for (int i = 0; i < 3; i++) {
		float s = fract(maintenant * v_vit / max(v_lpx, 8.0) * 6.0 + v_graine + float(i) * 0.333) * (v_lpx + 6.0) - 3.0;
		if (px > s - 2.5 && px < s + 0.5) {
			c = px > s - 0.5 ? reflet : mix(eau, reflet, 0.55);
		}
	}
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
