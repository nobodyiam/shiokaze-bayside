#ifndef PORT_SUNBREAK
#define PORT_SUNBREAK
#include "res://shaders/harbor_showers.gdshaderinc"
global uniform vec4 port_front;
global uniform sampler2D port_cloud_paths : repeat_disable,filter_linear;
const vec3 BAY_SUN = vec3(-0.396708,0.101056,-0.912365);
const vec3 BAY_MOON = vec3(-0.41042,0.23853,-0.88013);

vec2 offshore_drift() {
	float bank_distance = length(port_front.xy);
	if (bank_distance<430.0) { return port_front.xy; }
	return port_front.xy*((430.0+260.0*(1.0-exp(-(bank_distance-430.0)/260.0)))/bank_distance);
}
vec4 cloud_coordinates(vec3 at,bool night) {
	vec3 key = night ? BAY_MOON : BAY_SUN;
	vec3 right = normalize(cross(key,vec3(0,1,0)));
	vec3 up = cross(right,key);
	vec2 drift = offshore_drift();
	vec3 relative_m = at-vec3(130.0+drift.x,-4.05,-1500.0+drift.y);
	return vec4(0.5+dot(right,relative_m)/8100.0,(dot(up,relative_m)+1100.0)/4000.0,cloud_base_uv(at,key));
}

float cloud_beam(vec4 uv,bool night) {
	vec2 offshore = textureLod(port_cloud_paths,uv.xy,0.0).rg;
	float beam = night ? offshore.g : offshore.r;
	if (shower_clock.y>0.0) {
		beam *= mix(1.0,shower_transmit(uv.zw,night,0.0),shower_clock.y);
	}
	return mix(1.0,beam,port_front.z);
}

float cloud_transmission(vec3 at,bool night) {
	return cloud_beam(cloud_coordinates(at,night),night);
}
#endif
