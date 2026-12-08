#include "res://shaders/dock_probes.gdshaderinc"
vec3 varnish(vec3 ray, float polish, bool window) {
	float s = dot(world_position.xz-portal.xz,road_forward);
	float cover = dock_enclosure(s,tunnel_length);
	vec3 light = vec3(0);
	if (cover<1.0) {
		light = dock_probe(ray,s,window ? 0.93 : 2.44).rgb*(1.0-cover);
	}
	if (cover>0.0) {
		light += cover*vault_reflection(ray,s)+ceiling_reflection(ray,s,polish);
	}
	return light;
}
