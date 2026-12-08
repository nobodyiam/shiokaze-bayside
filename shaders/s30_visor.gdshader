shader_type spatial;
#include "res://shaders/dock_probes.gdshaderinc"
#include "res://shaders/s30_apertures.gdshaderinc"
uniform mat4 world_to_shell;
void vertex() {
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 eye = normalize(CAMERA_POSITION_WORLD-world_position);
	vec3 reflected = reflect(-eye,n);
	vec3 pos = (world_to_shell*vec4(world_position,1.0)).xyz;
	vec3 ray = mat3(world_to_shell)*reflected;
	float window = glazing_light(pos,ray);
	float s = dot(world_position.xz-portal.xz,road_forward);
	float inside = dock_enclosure(s,tunnel_length);
	vec3 scenery = vec3(0.0);
	if (window>0.001 && inside<1.0) {
		scenery = dock_probe(reflected,s,clamp(log2(max(1.0,length(fwidth(reflected))*160.0)),1.0,5.0)).rgb*(1.0-inside);
	}
	if (window>0.001 && inside>0.0) {
		scenery += inside*vault_reflection(reflected,s)+ceiling_reflection(reflected,s,0.046);
	}
	float fresnel = 0.12+0.69*pow(1.0-clamp(dot(eye,n),0.0,1.0),5.0);
	ALBEDO = vec3(0.062,0.078,0.087);
	ROUGHNESS = 0.15;
	SPECULAR = 0.46;
	EMISSION = scenery*window*fresnel*vec3(0.84,0.92,1.0);
}
