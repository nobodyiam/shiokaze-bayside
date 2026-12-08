shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/diffuse_light.gdshaderinc"
uniform sampler2D cement : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float travel_m;
varying flat vec4 finish;
varying vec3 panel;
varying float cap;
varying flat float lens_face;

#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	vec4 position_m = MODEL_MATRIX*vec4(VERTEX,1.0);
	s30_lamp_space = (s30_world_to_beam*position_m).xyz;
	finish = INSTANCE_CUSTOM;
	// Pour joints and staining belong on the long, low roadside parapet.
	float length_m = length(MODEL_MATRIX[2].xyz);
	if (finish.a==1.0 && (length_m<8.0 || abs(length(MODEL_MATRIX[1].xyz)-0.50)>0.015)) {
		finish.a = 0.0;
	}
	panel = vec3((VERTEX.z+0.5)*length_m,position_m.y,MODEL_MATRIX[3].z);
	if (finish.a==1.0) { panel.y = 0.27+0.50*VERTEX.y; }
	cap = abs(NORMAL.y);
	lens_face = step(0.95,NORMAL.z);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = finish.r;
	ROUGHNESS = finish.g;
	float glow = finish.b;
	float beads = 0.0;
	if (finish.a==1.0) {
		float scan = texture(cement,vec2(panel.x+panel.z,panel.y)*0.55).r;
		float foot = 1.0-smoothstep(0.08,0.28+0.16*scan,panel.y);
		float seam = abs(mod(panel.x+2.0,4.0)-2.0);
		// Average the 28 mm gap over the same exposure as the road paint.
		float span = clamp(length(vec2(fwidth(panel.x),travel_m)),0.016,4.0);
		float joint = max(0.0,min(min(span,0.028),0.014+span*0.5-seam))/span;
		ALBEDO *= (0.56+0.75*scan)*(1.0-0.39*foot-0.31*joint);
		ROUGHNESS = mix(0.73,0.38,cap);
	} else if (finish.a==2.0 && panel.y<0.72) {
		// Low markers are retroreflectors. The overhead bulbs share their
		// colour but have their own light source.
		beads = 0.92;
		glow *= 0.15;
	} else if (finish.a==3.0) {
		ALBEDO = mix(vec3(0.12,0.13,0.13),COLOR.rgb,lens_face);
		beads = 58.0*lens_face;
	}
	EMISSION = portal_diffuse(ALBEDO*glow,ALBEDO,s30_irradiance(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,beads));
	cloud_surface_specular = 0.5;
}
