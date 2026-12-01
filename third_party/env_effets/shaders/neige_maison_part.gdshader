// Neige « maison » portée par le vent du monde (chantier env/maison_v2, 2026-12-01). Un seul shader de particules, trois usages (uniform `mode`) :
//   0 flocons qui tombent, inclinés par le vent ; 1 poudrerie rasante en rideaux (bandes qui avancent avec le vent) ;
//   2 bouffées de neige soufflées des branches des arbres proches (positions lues dans la texture `arbres`).
// Dérivé de neige_vent.gdshader (lui-même dérivé de « Wind Driven Falling Particles », Profesor Shader, CC0/MIT, voir THIRD_PARTY.md).
// Vitesse (vent_monde = FeuFixe.vent, le MÊME vent que le son et les flammes) écrite dans CUSTOM.xyz : le shader de dessin
// (neige_maison_trait.gdshader) étire chaque carré le long de son déplacement.
shader_type particles;

global uniform vec3 vent_monde;

uniform int mode = 0;
uniform vec3 boite = vec3(56.0, 2.0, 56.0);
uniform float vie = 9.0;
uniform float chute = 1.5;
uniform float chute_var = 0.3;
uniform float vent_gain = 4.5;
uniform float vent_puissance = 1.5;
uniform float flottement = 0.25;
uniform float soulevement = 0.35;
uniform float echelle_min = 0.6;
uniform float echelle_max = 1.6;
// rideaux (mode 1)
uniform float bande_vitesse = 7.0;       // m/s : les rideaux avancent
uniform float bande_pas = 0.075;         // rad/m le long du vent
// bouffées (mode 2)
uniform sampler2D arbres : filter_nearest;   // RGBAF, une ligne : xyz = centre de la couronne (monde), w = rayon
uniform int nb_arbres = 0;
uniform float gravite = 3.0;

uint hash(uint x) {
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = ((x >> uint(16)) ^ x) * uint(73244475);
	x = (x >> uint(16)) ^ x;
	return x;
}

float rand_from_seed(inout uint seed) {
	int k;
	int s = int(seed);
	if (s == 0) {
		s = 305420679;
	}
	k = s / 127773;
	s = 16807 * (s - k * 127773) - 2836 * k;
	if (s < 0) {
		s += 2147483647;
	}
	seed = uint(s);
	return float(seed % uint(65536)) / 65535.0;
}

float force_vent() {
	return length(vent_monde.xz);
}

void start() {
	uint alt_seed = hash(NUMBER + uint(1) + RANDOM_SEED);
	float s = mix(echelle_min, echelle_max, rand_from_seed(alt_seed));
	float rx = rand_from_seed(alt_seed);
	float ry = rand_from_seed(alt_seed);
	float rz = rand_from_seed(alt_seed);
	float r4 = rand_from_seed(alt_seed);
	float r5 = rand_from_seed(alt_seed);
	vec3 p = vec3((rx - 0.5) * boite.x, (ry - 0.5) * boite.y, (rz - 0.5) * boite.z);
	if (mode == 1) {
		p.y = (ry * ry) * boite.y;      // plus dense tout contre le sol
	}
	vec3 monde_p = (EMISSION_TRANSFORM * vec4(p, 1.0)).xyz;
	if (mode == 2) {
		float f = force_vent();
		// une bouffée n'est lâchée que dans une rafale : la porte s'ouvre entre 0,5 et 0,85 de force
		float porte = smoothstep(0.5, 0.85, f);
		if (nb_arbres > 0) {
			int idx = min(int(r4 * float(nb_arbres)), nb_arbres - 1);
			vec4 t = texelFetch(arbres, ivec2(idx, 0), 0);
			float ang = rx * 6.2831853;
			float rr = t.w * (0.35 + 0.8 * rz);
			monde_p = t.xyz + vec3(cos(ang) * rr, (ry - 0.5) * 2.4 * t.w, sin(ang) * rr);
		} else {
			s = 0.0;
		}
		if (r5 > porte) {
			s = 0.0;
		}
	}
	TRANSFORM = mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(monde_p, 1.0));
	USERDATA1 = vec4(0.0, rand_from_seed(alt_seed), rand_from_seed(alt_seed), rand_from_seed(alt_seed) * 6.2831853);
	USERDATA2 = vec4(s, 0.0, 0.0, 0.0);
	COLOR = vec4(rand_from_seed(alt_seed), 1.0, 1.0, 1.0);
	CUSTOM = vec4(0.0);
	VELOCITY = vec3(0.0);
}

void process() {
	float age = USERDATA1.x + DELTA;
	USERDATA1.x = age;
	float t = TIME + USERDATA1.w;
	vec2 w = vent_monde.xz;
	float force = length(w);
	vec2 dir = force > 0.0001 ? w / force : vec2(1.0, 0.0);
	float k = mix(0.6, 1.0, USERDATA1.y);
	vec3 vel;
	float s0 = USERDATA2.x;
	float s = s0;
	if (mode == 0) {
		vec2 vh = dir * pow(force, vent_puissance) * vent_gain * k;
		vh += vec2(sin(t * 0.9), cos(t * 0.73)) * flottement;
		float vy = -chute * (1.0 - chute_var + 2.0 * chute_var * USERDATA1.z);
		vy += sin(t * 1.7 + USERDATA1.z * 9.0) * soulevement * force;
		vel = vec3(vh.x, vy, vh.y);
	} else if (mode == 1) {
		vec2 pos = TRANSFORM[3].xz;
		vec2 perp = vec2(-dir.y, dir.x);
		float along = dot(pos, dir);
		float cross_ = dot(pos, perp);
		// rideaux : bandes obliques qui avancent avec le vent, déformées dans la largeur ; plus larges et plus nombreuses dans les rafales
		float m = 0.5 + 0.5 * sin((along - TIME * bande_vitesse) * bande_pas + sin(cross_ * 0.09 + TIME * 0.4) * 1.7 + cross_ * 0.03);
		float seuil = mix(0.78, 0.30, smoothstep(0.3, 0.9, force));
		float vis = smoothstep(seuil, seuil + 0.12, m);
		float fond = smoothstep(0.45, 0.9, force) * 0.35;      // dans la grosse rafale, un voile continu entre les rideaux
		s = s0 * max(vis, fond) * smoothstep(0.0, 0.25, age) * (1.0 - smoothstep(0.75, 1.0, age / vie));
		vec2 vh = dir * pow(force, vent_puissance) * vent_gain * k;
		vh += vec2(sin(t * 2.3), cos(t * 1.9)) * flottement;
		float vy = sin(t * 2.1 + USERDATA1.z * 9.0) * soulevement * (0.4 + force) - 0.1;
		vel = vec3(vh.x, vy, vh.y);
	} else {
		float apparition = smoothstep(0.0, 0.15, age);
		float h = smoothstep(0.0, 0.7, age);
		vec2 vh = dir * pow(force, vent_puissance) * vent_gain * k * h;
		vh += vec2(sin(t * 3.1), cos(t * 2.7)) * flottement;
		float vy = -0.3 - gravite * age * (0.7 + 0.6 * USERDATA1.z);
		vel = vec3(vh.x, vy, vh.y);
		s = s0 * apparition * (1.0 - smoothstep(0.65, 1.0, age / vie));
	}
	vec3 p = TRANSFORM[3].xyz + vel * DELTA;
	TRANSFORM = mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(p, 1.0));
	CUSTOM = vec4(vel, 0.0);
	VELOCITY = vec3(0.0);
}
