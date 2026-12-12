shader_type spatial;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/sun_surface.gdshaderinc"
#include "res://shaders/s30_dipped.gdshaderinc"
global uniform bool port_night;
uniform sampler2D patina : repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool lit;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = VERTEX;
	n = NORMAL;
	vec4 world = MODEL_MATRIX*vec4(VERTEX,1.0);
	sun_path_uv = cloud_coordinates(world.xyz,port_key_fraction.y>0.5);
	s30_lamp_space = (s30_world_to_beam*world).xyz;
}

void fragment() {
	vec2 uv = abs(n.y)>0.7 ? p.xz : (abs(n.x)>abs(n.z) ? p.zy : p.xy);
	float grain = texture(patina,uv*vec2(0.20,0.37)).g;
	ALBEDO = port_swatch(COLOR.rgb)*(0.82+0.32*grain);
	ROUGHNESS = 0.34+0.24*grain;
	METALLIC = 0.26;
	cloud_surface_specular = 0.42;
	SPECULAR = cloud_surface_specular;
	vec3 beam = s30_irradiance(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,0.0);
	EMISSION = ALBEDO*(beam+(lit ? (port_night ? 3.2 : 1.8) : 0.0));
}
