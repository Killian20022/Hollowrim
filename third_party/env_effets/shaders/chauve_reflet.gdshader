// Chauve-souris de la crypte : corps et membranes presque noirs, bord des ailes (et contour du corps) accroché par la lumière chaude des
// torches (reflet de Fresnel), un souffle de bleu froid venant de la lueur de la nuée. Double face. Écrit pour ce chantier (env/maison_v2).
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec3 corps : source_color = vec3(0.04, 0.036, 0.048);
uniform vec3 reflet_chaud : source_color = vec3(1.0, 0.55, 0.25);
uniform float force_reflet = 0.63;
uniform float puissance = 2.2;

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	float f = pow(1.0 - clamp(abs(dot(n, normalize(VIEW))), 0.0, 1.0), puissance);
	ALBEDO = corps;
	ROUGHNESS = 0.8;
	EMISSION = reflet_chaud * f * force_reflet + vec3(0.012, 0.015, 0.025);
}
