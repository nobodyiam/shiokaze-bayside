shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://shaders/hangar_projection.gdshaderinc"
varying vec3 room_pos;
varying float slab;
void vertex() {
	room_pos = VERTEX;
	slab = UV.x;
}
void fragment() {
	vec3 dir = normalize(room_pos - vec3(0., 1.65, 0.));
	float footprint = max(length(dFdx(dir)), length(dFdy(dir))) * (6144.0 / TAU);
	vec3 light_field = hangar_light(dir, max(0.0, log2(max(footprint, 1.0))));
	EMISSION = light_field * (1.0 - 0.55 * slab);
	ALBEDO = light_field * 0.55 * slab;
}
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(ATTENUATION);
	}
}
