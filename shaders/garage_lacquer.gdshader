shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/hangar_projection.gdshaderinc"
uniform vec3 bay_center;
varying vec3 in_room;
void vertex() {
	in_room = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz - bay_center;
}
void fragment() {
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.)).xyz);
	vec3 ray = mix(vec3(0.0001), r, greaterThan(abs(r), vec3(0.0001)));
	vec3 bounds = mix(vec3(-11.8, -0.058, -22.5), vec3(11.8, 8.7, 22.5), greaterThan(ray, vec3(0.)));
	vec3 distances = (bounds - in_room) / ray;
	float travel = min(distances.x, min(distances.y, distances.z));
	vec3 probe = in_room + travel * ray - vec3(0., 1.65, 0.);
	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0., 1.), 5.0);
	// The broader base material supplies its own rough reflection. Keep
	// only the tighter reflection of the transparent lacquer on top.
	vec3 direction = normalize(probe);
	float footprint = max(length(dFdx(direction)), length(dFdy(direction))) * (6144.0 / TAU);
	float lod = max(4.0, log2(max(footprint, 1.0)));
	vec3 radiance = hangar_light(direction, lod);
	ALBEDO = radiance * (0.032 + 0.40 * grazing);
	ALPHA = 1.0;
}
