global uniform sampler2D portal_light_field : filter_linear,repeat_disable;
global uniform vec3 portal_direct;
global uniform vec2 portal_beam;

vec4 portal_irradiance(float station,float bore_length,float face,float along_face) {
	float depth = min(station,bore_length-station);
	if (depth<0.0 || depth>=96.0) { return vec4(0.0); }
	vec2 size = vec2(textureSize(portal_light_field,0));
	float column = 0.5+sqrt(depth/96.0)*(size.x-1.0);
	float row = face*16.0+clamp(along_face*16.0,0.5,15.5);
	row += station>0.5*bore_length ? size.y*0.5 : 0.0;
	vec4 encoded = textureLod(portal_light_field,vec2(column,row)/size,0.0);
	float beam = station>0.5*bore_length ? portal_beam.y : portal_beam.x;
	return vec4(encoded.rgb*encoded.rgb,encoded.a*beam)*(1.0-smoothstep(84.0,96.0,depth));
}

#include "res://shaders/diffuse_light.gdshaderinc"
