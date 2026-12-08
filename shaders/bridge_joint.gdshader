shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	// Steel fingers mesh across an elastomer gap. UVs span the full carriageway.
	float finger = abs(fract(UV.x*72.0)-0.5)*2.0;
	float edge = abs(UV.y-0.5);
	float aa = max(fwidth(finger),0.025);
	float slot = (1.0-smoothstep(0.045,0.045+aa,abs(finger-0.5))) * (1.0-smoothstep(0.18,0.24,edge));
	slot += (1.0-smoothstep(0.033,0.07,abs(UV.y-mix(0.31,0.69,step(0.5,finger)))));
	float header = smoothstep(0.27,0.32,edge);
	ALBEDO = mix(mix(vec3(0.35,0.36,0.36),vec3(0.035),clamp(slot,0.0,1.0)),vec3(0.105,0.115,0.12),header);
	METALLIC = (1.0-header)*(1.0-clamp(slot,0.0,1.0))*0.83;
	ROUGHNESS = mix(0.32,0.79,header);
	EMISSION += s30_surface(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,ALBEDO,0.0);
	cloud_surface_specular = 0.5;
}
