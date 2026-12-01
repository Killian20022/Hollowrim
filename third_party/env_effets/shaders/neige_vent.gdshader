// Particules portées par le vent du monde (neige qui tombe, poudrerie rasante, cendre des feux), un seul shader de particules.
// Dérivé de « Wind Driven Falling Particles » de Profesor Shader :
//   https://godotshaders.com/shader/wind-driven-falling-particles-leaves-petals-feathers/  (page : CC0)
//   https://github.com/profesorshader/shader-wind-driven-falling-leaves-petals-feathers   (LICENSE du dépôt : MIT, (c) 2026 Profesor Shader)
// Les deux sont permissives ; on applique la plus exigeante (MIT : avis de copyright conservé, voir THIRD_PARTY.md et
// LICENSE_profesorshader_MIT.txt). Repris de l'original : le générateur pseudo-aléatoire, l'init par émetteur (boîte), la vitesse de vent
// qui varie entre un min et un max par le produit de deux sinus lents, la phase propre à chaque particule. Changé : le vent n'est plus un
// uniforme local mais l'uniforme GLOBAL `vent_monde` du jeu (mêmes rafales que le son du vent et les flammes, monde.gd) ; plus de vortex ni
// de rotation 3D (les particules sont des carrés de pixels face caméra) ; position intégrée ici.
shader_type particles;

global uniform vec3 vent_monde;

uniform vec3 boite = vec3(56.0, 2.0, 56.0);     // dimensions de la boîte d'émission (m)
uniform float chute = 1.1;                      // m/s vers le bas (négatif = monte : cendre)
uniform float chute_var = 0.35;                 // fraction de variation par particule
uniform float vent_gain = 6.0;                  // m/s à force de vent 1 (courbe en puissance : un petit vent ne pousse presque pas)
uniform float vent_puissance = 2.0;
uniform float flottement = 0.25;                // m/s : balancement latéral lent propre à chaque particule
uniform float soulevement = 0.35;               // m/s verticaux gagnés dans une rafale (flocons brassés)
uniform float echelle_min = 0.6;
uniform float echelle_max = 1.6;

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

void start() {
	uint alt_seed = hash(NUMBER + uint(1) + RANDOM_SEED);
	if (RESTART_POSITION) {
		float x = (rand_from_seed(alt_seed) - 0.5) * boite.x;
		float y = (rand_from_seed(alt_seed) - 0.5) * boite.y;
		float z = (rand_from_seed(alt_seed) - 0.5) * boite.z;
		float s = mix(echelle_min, echelle_max, rand_from_seed(alt_seed));
		TRANSFORM = mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(x, y, z, 1.0));
		TRANSFORM = EMISSION_TRANSFORM * TRANSFORM;
	}
	USERDATA1 = vec4(0.0, rand_from_seed(alt_seed), rand_from_seed(alt_seed), rand_from_seed(alt_seed) * 6.2831853);
	VELOCITY = vec3(0.0);
}

void process() {
	float t = TIME + USERDATA1.w;
	vec2 w = vent_monde.xz;
	float force = length(w);
	vec2 dir = force > 0.0001 ? w / force : vec2(0.0);
	// chaque particule ne ressent pas la rafale pareil (0,6 à 1) : le panache s'étire au lieu d'un bloc
	float k = mix(0.6, 1.0, USERDATA1.y);
	vec2 vh = dir * pow(force, vent_puissance) * vent_gain * k;
	vh += vec2(sin(t * 0.9), cos(t * 0.73)) * flottement;
	float vy = -chute * (1.0 - chute_var + 2.0 * chute_var * USERDATA1.z);
	vy += sin(t * 1.7 + USERDATA1.z * 9.0) * soulevement * force;
	TRANSFORM[3].xyz += vec3(vh.x, vy, vh.y) * DELTA;
	VELOCITY = vec3(0.0);
}
