// Jets d'écume et bruine d'une cascade en CARRÉS PIXEL (fx/eau_v2) : un MultiMesh de carrés face caméra calés sur les pixels de l'écran
// (même rendu que eau_gouttes.gdshader : cœur + liseré, jamais d'alpha), dont la position est calculée ICI à partir du temps : aucun CPU.
// Repère local du nœud : x = sortie de l'eau, y = hauteur au-dessus de la surface du bassin, z = largeur de la nappe.
// mode 0 : jets d'écume (balistiques, blancs, par salves) ; mode 1 : bruine (lente, monte et se dissout pixel par pixel).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform int mode = 0;
uniform float larg = 4.0;
uniform float lum = 1.0;
uniform float temps_force = -1.0;
uniform vec3 c_blanc : source_color = vec3(0.93, 0.97, 1.0);
uniform vec3 c_clair : source_color = vec3(0.60, 0.80, 0.96);
uniform vec2 oeil = vec2(0.5, 1.2);

varying flat float v_quad;
varying flat float v_op;
varying flat float v_ton;
varying float v_fondu;

float h11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

void vertex() {
	float id = float(INSTANCE_ID);
	float r1 = h11(id), r2 = h11(id + 17.0), r3 = h11(id + 41.0), r4 = h11(id + 83.0), r5 = h11(id + 127.0);
	float T = floor((temps_force >= 0.0 ? temps_force : TIME) * 24.0) / 24.0;
	vec3 p = vec3(0.0);
	float taille = 0.04;
	float op = 1.0;
	bool cache = false;
	float z0 = (h11(id + 211.0) - 0.5) * larg * 1.05;
	if (mode == 0) {
		float vy = mix(1.4, 3.3, r2);
		float vx = mix(0.30, 1.35, r3);
		float vz = (r4 - 0.5) * 1.1;
		float tl = 2.0 * vy / 7.5;
		float per = tl + mix(0.25, 1.1, r5);
		float age = fract(T / per + r1) * per;
		if (age > tl) {
			cache = true;
		}
		p = vec3(0.34 + 0.2 * r3 + vx * age, vy * age - 3.75 * age * age, z0 + vz * age);
		taille = mix(0.038, 0.066, r5);
		v_ton = r4 > 0.35 ? 1.0 : 0.0;
	} else {
		float vie = 2.6;
		float ph = fract(T / vie + r1);
		float age = ph * vie;
		p = vec3(0.30 + (0.3 + 0.7 * r3) * age * 0.55, 0.10 + age * mix(0.22, 0.62, r4), z0 + (r5 - 0.5) * 0.55 * age);
		taille = 0.042 + 0.02 * r2;
		op = 1.0 - smoothstep(0.30, 1.0, ph);
		v_ton = 0.0;
	}
	vec3 centre = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec4 cc = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre, 1.0));
	vec2 vp = VIEWPORT_SIZE;
	float w = max(cc.w, 0.0001);
	vec2 pc = (cc.xy / w * 0.5 + 0.5) * vp;
	float foc = abs(PROJECTION_MATRIX[1][1]) * vp.y * 0.5;
	float coeur = min(max(1.0, floor(taille * foc / w + 0.5)), 6.0);
	float quad = coeur + 2.0;
	vec2 c = (mod(quad, 2.0) > 0.5) ? floor(pc) + 0.5 : floor(pc + 0.5);
	vec2 pp = c + VERTEX.xy * quad;
	vec3 vers_cam = normalize(INV_VIEW_MATRIX[3].xyz - centre);
	vec4 cz = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre + vers_cam * 0.25, 1.0));
	POSITION = vec4((pp / vp * 2.0 - 1.0) * cc.w, cz.z / max(cz.w, 0.0001) * cc.w, cc.w);
	if (cache) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	}
	v_quad = quad;
	v_op = op;
	v_fondu = smoothstep(oeil.x, oeil.y, length(centre - INV_VIEW_MATRIX[3].xyz));
}

void fragment() {
	if (v_fondu < 0.5) {
		discard;
	}
	float q = v_quad;
	vec2 ij = clamp(floor(UV * q), vec2(0.0), vec2(q - 1.0));
	bool bx = ij.x < 0.5 || ij.x > q - 1.5;
	bool by = ij.y < 0.5 || ij.y > q - 1.5;
	if ((bx && by) || (mode == 1 && (bx || by))) {
		discard;   // coins coupés ; la bruine n'est que le cœur (carrés nus)
	}
	if (v_op < 0.999) {
		float h = fract(sin(dot(ij + q, vec2(12.9898, 78.233)) + v_op * 3.0) * 43758.5453);
		if (h > v_op) {
			discard;
		}
	}
	vec3 col = (bx || by) ? c_clair : ((v_ton > 0.5 || mode == 1) ? c_blanc : c_clair);
	ALBEDO = col * lum;
	ALPHA = 1.0;
}
