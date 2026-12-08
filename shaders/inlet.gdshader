shader_type spatial;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/sun_surface.gdshaderinc"
global uniform bool port_night;
uniform sampler2D cladding : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D revetment : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform vec3 wharf_lamps[6];
varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
}
void fragment() {
	vec3 n = normalize(face);
	int finish = int(round(UV2.x));
	vec3 pigment = port_swatch(COLOR.rgb);
	ROUGHNESS = 0.81;
	if (finish < 4) {
		vec2 tile = vec2(float(finish%2),float(finish/2));
		// Mirror each swatch at its boundary; derivatives stay continuous through the mip chain.
		vec2 folded = 1.0-abs(2.0*fract(0.5*UV)-1.0);
		vec3 sample_color = textureGrad(cladding,(tile+mix(vec2(0.01),vec2(0.99),folded))*0.5,
			dFdx(UV)*0.49,dFdy(UV)*0.49).rgb;
		pigment *= sample_color;
		ROUGHNESS = finish==1 ? 0.49 : (finish==2 ? 0.61 : 0.84);
	}
	if (finish==4) {
		pigment *= texture(revetment,UV).rgb;
		float splash = smoothstep(-3.85,-1.7,local.y);
		pigment *= mix(vec3(0.32,0.42,0.36),vec3(1),splash);
		ROUGHNESS = mix(0.32,0.93,splash);
	}
	float wet = smoothstep(0.30,0.86,port_front.w)*max(0.0,n.y);
	if (finish<=5) { ROUGHNESS *= 1.0-0.42*wet; }
	ALBEDO = pigment;
	cloud_surface_specular = finish==6 ? 0.65 : 0.30;
	SPECULAR = cloud_surface_specular;
	vec3 lamps = vec3(0.0);
	for (int i=0;i<6;i++) {
		vec3 offset = wharf_lamps[i]-local;
		float r2 = max(dot(offset,offset),0.04);
		vec3 toward = offset*inversesqrt(r2);
		float beam = smoothstep(-0.02,0.41,toward.y);
		lamps += vec3(1.0,0.64,0.35)*max(0.0,dot(n,toward))*beam*48.0/(0.6+r2);
	}
	EMISSION = pigment*lamps*(port_night ? 1.9 : 0.34);
	if (finish==6) {
		// The dark mullions are separate geometry. Shades fall inside individual panes.
		float shade = 0.85+0.15*smoothstep(0.22,0.86,UV.y);
		EMISSION += pigment*UV2.y*shade*(port_night ? 3.3 : 0.88);
		ROUGHNESS = 0.32;
	}
}
