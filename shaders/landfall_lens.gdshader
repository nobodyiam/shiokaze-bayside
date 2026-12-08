shader_type spatial;
#include "res://shaders/landfall_optics.gdshaderinc"
varying vec3 radial;
varying float height;
void vertex() { radial = mat3(MODEL_MATRIX)*vec3(VERTEX.x,0.0,VERTEX.z); height = VERTEX.y; }
void fragment() {
	vec3 frame = optic_frame(radial);
	float a = atan(frame.x,abs(frame.z)+0.001);
	float rings = length(vec2(a*0.76,height))*13.5;
	float tooth = mix(0.5+0.5*cos(TAU*rings),0.5,smoothstep(0.17,0.7,fwidth(rings)));
	float copper = smoothstep(0.72,0.77,abs(height))+smoothstep(1.44,1.55,abs(a));
	ALBEDO = mix(vec3(0.075,0.20,0.145)*(0.48+0.75*tooth),vec3(0.30,0.21,0.09),min(1.0,copper));
	METALLIC = 0.33;
	ROUGHNESS = mix(0.13,0.33,min(1.0,copper));
	float pulse = optic_gain(optic_frame(CAMERA_POSITION_WORLD-west_light.xyz));
	EMISSION = SIGNAL_GREEN*(0.27+7.0*pulse)*(0.46+0.55*tooth)*(1.0-min(1.0,copper));
}
