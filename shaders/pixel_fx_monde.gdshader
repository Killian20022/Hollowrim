// Billboard PixelFX du combat, mélange alpha, dessiné par la caméra du monde (voir pixel_fx_monde.gdshaderinc).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/pixel_fx_monde.gdshaderinc"

void fragment() {
	vec4 t = texture(planche, UV * cadre.zw + cadre.xy);
	float a = t.a * teinte.a * v_fondu;
	if (haut_max > 0.0) {
		a *= 1.0 - smoothstep(haut_max - 0.2, haut_max, v_haut);
	}
	if (a <= 0.004) {
		discard;
	}
	ALBEDO = t.rgb * teinte.rgb * eclat;
	ALPHA = clamp(a, 0.0, 1.0);
}
