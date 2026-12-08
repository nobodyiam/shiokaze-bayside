shader_type spatial;
uniform sampler2D cliff_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cliff_normal : filter_linear_mipmap, repeat_disable;
#include "res://shaders/sun_surface.gdshaderinc"
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	sun_path_uv = cloud_coordinates(world,port_key_fraction.y>0.5);
}

void fragment() {
	vec3 stone = texture(cliff_color,UV).rgb;
	vec3 face = normalize(texture(cliff_normal,UV).rgb*2.0-1.0);
	NORMAL = normalize(mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*face);
	float swash = 0.19*sin(0.56*world.x+0.38*world.z);
	float tide = 1.0-smoothstep(-3.9,-2.1,world.y+swash);
	ALBEDO = stone*mix(vec3(1.0),vec3(0.40,0.46,0.43),tide);
	ROUGHNESS = mix(0.88,0.38,tide);
	cloud_surface_specular = mix(0.28,0.44,tide);
	SPECULAR = cloud_surface_specular;
}
