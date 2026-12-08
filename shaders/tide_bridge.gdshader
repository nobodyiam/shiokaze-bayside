shader_type spatial;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/sun_surface.gdshaderinc"
#include "res://shaders/s30_dipped.gdshaderinc"
global uniform bool port_night;
uniform sampler2D patina : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float span;
uniform vec4 lamp_heights;
uniform bool lens;
varying vec3 p;
varying vec3 plate_normal;

void vertex() {
	p = VERTEX;
	plate_normal = NORMAL;
	vec4 world = MODEL_MATRIX*vec4(VERTEX,1.0);
	sun_path_uv = cloud_coordinates(world.xyz,port_key_fraction.y>0.5);
	s30_lamp_space = (s30_world_to_beam*world).xyz;
}

void fragment() {
	vec3 n = normalize(plate_normal);
	vec2 uv = abs(n.y)>0.7 ? p.xz : (abs(n.x)>abs(n.z) ? p.zy : p.xy);
	vec3 grain = texture(patina,uv*vec2(0.19,0.28)).rgb;
	float lower = 1.0-smoothstep(-1.5,2.4,p.y);
	ALBEDO = port_swatch(COLOR.rgb)*(0.83+0.22*grain.r)*(1.0-0.23*lower*grain.g);
	ROUGHNESS = 0.40+0.25*grain.r+0.09*lower;
	METALLIC = 0.22;
	cloud_surface_specular = 0.48;
	SPECULAR = cloud_surface_specular;
	vec3 light = s30_irradiance(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,0.0);
	// Four pairs of shielded floodlights graze the ribs from the deck.
	// Retain the dark back of each plate, even against the night sky.
	float wash = 0.0;
	for (int j=0;j<4;j++) {
		float z = span*(0.375-float(j)*0.25);
		vec3 lamp = vec3(sign(p.x)*8.15,lamp_heights[j],z);
		vec3 delta = p-lamp;
		float dist2 = max(0.1,dot(delta,delta));
		vec3 ray = delta*inversesqrt(dist2);
		float aperture = smoothstep(0.31,0.83,ray.y);
		wash += aperture*(0.24+0.76*max(0.0,dot(n,-ray)))*460.0/(16.0+dist2);
	}
	EMISSION = ALBEDO*(light+wash*vec3(1.0,0.74,0.53)*(port_night ? 3.0 : 0.30));
	if (lens) { EMISSION += vec3(1.0,0.79,0.56)*(port_night ? 3.8 : 0.9); }
}
