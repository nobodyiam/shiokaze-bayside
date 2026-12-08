shader_type spatial;
#include "res://shaders/tire_deflection.gdshaderinc"
#include "res://shaders/tire_mold.gdshaderinc"
#include "res://shaders/brake_surface.gdshaderinc"
uniform vec4 rubber : source_color;
uniform vec4 alloy : source_color;
uniform vec4 lip : source_color;
uniform vec4 iron : source_color;
uniform vec4 cap : source_color;
uniform int spokes;
uniform float sweep;
varying vec2 rotor;
void vertex() {
	tire_point = VERTEX;
	rotor = VERTEX.yz;
	if (UV2.x<0.5) {
		shape_tire(VERTEX,NORMAL,vec3(MODEL_MATRIX[0].y,MODEL_MATRIX[1].y,MODEL_MATRIX[2].y));
	}
}
#include "res://shaders/spoke_exposure.gdshaderinc"
void fragment() {
	float r = UV.x;
	float part = UV2.x;
	if (part<0.5) {
		float tread = min(abs(abs(UV.y)-0.46),abs(abs(UV.y)-0.17));
		float groove = 1.0-smoothstep(0.012,0.028+fwidth(UV.y),tread);
		ALBEDO = rubber.rgb*(1.0-0.44*groove);
		ROUGHNESS = 0.72;
		finish_tire(VERTEX,NORMAL,ALBEDO,ROUGHNESS);
	} else if (part<1.5) {
		ALBEDO = lip.rgb;
		METALLIC = 0.89;
		ROUGHNESS = 0.25;
	} else if (part<2.5) {
		rotor_surface(length(rotor),rim,iron.rgb,ALBEDO,METALLIC,ROUGHNESS);
	} else {
		float bolts = spokes==8 ? 4.0 : 5.0;
		float angle = atan(rotor.x,-rotor.y+1e-7)/TAU;
		float nuts = coverage(angle*bolts,sweep*bolts/float(spokes),0.056*bolts);
		float ring = 1.0-smoothstep(0.004,0.010+fwidth(r),abs(r-0.048));
		ALBEDO = mix(mix(alloy.rgb,lip.rgb,ring*nuts),cap.rgb,1.0-smoothstep(0.030,0.034,r));
		METALLIC = 0.74;
		ROUGHNESS = 0.32;
	}
}
