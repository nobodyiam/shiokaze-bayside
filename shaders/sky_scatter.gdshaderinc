#include "res://shaders/sunbreak.gdshaderinc"

global uniform bool port_sunny;

// Extra source radiance is added in linear light to photographic sky swatches.
vec3 sky_add(vec3 background,vec3 light) {
	vec3 linear = mix(background/12.92,pow((background+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),background)) + light;
	return mix(linear*12.92,1.055*pow(linear,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),linear));
}

vec3 daylight_sky(vec3 ray,float blur) {
	// Matches the port's directional light at 42 degrees elevation.
	vec3 sun = vec3(-0.29635,0.66913,-0.68151);
	float angle = length(ray-sun);
	float radius = max(0.00465,blur);
	float edge = clamp(fwidth(angle)*0.56,0.00055,0.008);
	float disc = (1.0-smoothstep(radius-edge,radius+edge,angle))*pow(0.00465/radius,2.0);
	float altitude = pow(clamp(ray.y,0.0,1.0),0.46);
	vec3 sky = mix(vec3(0.82,0.91,0.96),vec3(0.29,0.56,0.87),altitude);
	return sky_add(sky,vec3(1.0,0.93,0.78)*(7.0*disc+0.28*exp(-angle*angle/0.009)));
}

vec3 sky_source(vec3 color,vec3 ray,bool night,float blur) {
	vec3 key = night ? BAY_MOON : BAY_SUN;
	float angle = length(ray-key);
	if (angle>0.17 || port_front.z<0.01) { return color; }
	float radius = night ? 0.00454 : 0.00465;
	float edge = max(0.00055,min(0.008,0.56*fwidth(angle)));
	float width = max(radius,blur);
	float disc = (1.0-smoothstep(width-edge,width+edge,angle))*radius*radius/(width*width);
	float corona = exp(-angle*angle/0.00035)+0.23*exp(-angle*angle/0.0031);
	vec3 peak = night ? vec3(1.35,1.48,1.65) : vec3(7.5,4.7,2.3);
	vec3 aureole = night ? vec3(0.014,0.020,0.030) : vec3(0.36,0.19,0.074);
	return sky_add(color,port_front.z*(disc*peak+aureole*corona));
}

// Integrate marine haze between the local mist and the far shore. Each
// sample tests an independent ray through the same bank as the visible source.
vec3 air_shafts(vec3 color,vec3 eye,vec3 ray,bool night) {
	vec3 key = night ? BAY_MOON : BAY_SUN;
	float cosine = dot(ray,key);
	if (cosine<0.72 || ray.y< -0.02 || port_front.z<0.01) { return color; }
	float scattering = 0.0;
	for (int i=0;i<6;i++) {
		float distance_m = 310.0+(float(i)+0.5)*460.0;
		vec3 sample_p = eye+ray*distance_m;
		float density = exp(-max(0.0,sample_p.y)/380.0-distance_m*0.00022);
		scattering += cloud_transmission(sample_p,night)*density;
	}
	float phase = pow(max(0.0,cosine),19.0)*smoothstep(0.72,0.88,cosine);
	vec3 radiance = night ? vec3(0.006,0.009,0.014) : vec3(0.109,0.068,0.034);
	return sky_add(color,port_front.z*radiance*(scattering/6.0)*phase);
}
