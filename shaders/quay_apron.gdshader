shader_type spatial;
render_mode cull_disabled;
uniform vec3 berth_origin;
uniform vec2 along;
varying vec3 world;
#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
float cell_hash(vec2 p) { return fract(sin(dot(p,vec2(21.7,77.3)))*4517.18); }
void fragment() {
	vec2 offset = world.xz-berth_origin.xz;
	vec2 metres = vec2(dot(offset,vec2(-along.y,along.x)),dot(offset,along));
	vec2 slab = metres/vec2(6.2,7.8);
	vec2 joint = abs(fract(slab+0.5)-0.5)*vec2(6.2,7.8);
	float d = min(joint.x,joint.y);
	float groove = 1.0-smoothstep(0.024,0.024+max(0.016,fwidth(d)),d);
	float grit = cell_hash(floor(metres*16.0));
	float grit_lod = 1.0-smoothstep(0.024,0.09,max(fwidth(metres).x,fwidth(metres).y));
	float tone = 0.31+0.075*cell_hash(floor(slab))+0.045*(grit-0.5)*grit_lod;
	vec3 concrete = vec3(1.02,1.00,0.94)*tone*(1.0-0.42*groove);
	float wheelway = min(abs(metres.x-29.5),abs(metres.x-50.5));
	float rail = 1.0-smoothstep(0.07,0.07+max(0.02,fwidth(wheelway)),wheelway);
	float lane = 1.0-smoothstep(0.075,0.075+max(0.02,fwidth(metres.x)),abs(wheelway-1.75));
	ALBEDO = mix(mix(concrete,vec3(0.55,0.43,0.22),lane*0.78),vec3(0.24,0.26,0.27),rail);
	ROUGHNESS = mix(0.81,0.34,rail);
	METALLIC = rail*0.62;
	cloud_surface_specular = 0.5;
}
