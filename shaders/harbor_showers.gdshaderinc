#ifndef HARBOR_SHOWERS
#define HARBOR_SHOWERS
global uniform vec2 shower_clock;
global uniform sampler2D shower_field : repeat_enable,filter_linear_mipmap;
const vec2 STORM_WIND = vec2(0.8,0.6);
const vec2 STORM_CROSS = vec2(-0.6,0.8);
const float CLOUD_BASE = 320.0;
const float CLOUD_TOP = 960.0;

vec2 shower_uv(vec2 xz) {
	return vec2(dot(STORM_WIND,xz)/8192.0-shower_clock.x,dot(STORM_CROSS,xz)/6144.0);
}
vec2 opening_cells(vec2 xz) {
	vec2 strip = vec2((xz.y+0.28*xz.x+824.0)/239.0,(xz.y-0.53*xz.x+1890.0)/174.0);
	return exp(-strip*strip);
}
float opening_rate(vec2 cells,float strength) {
	return strength*min(1.10,0.18+dot(cells,vec2(0.94,0.88)));
}
vec2 cloud_base_uv(vec3 at,vec3 ray) {
	vec2 hit = at.xz+ray.xz*((CLOUD_BASE-at.y)/max(0.021,ray.y));
	return shower_uv(hit+STORM_WIND*(CLOUD_BASE*0.32));
}
float shower_transmit(vec2 uv,bool night,float lod) {
	vec4 field = textureLod(shower_field,uv,lod);
	return night ? field.a : field.b;
}
float falling_rain(vec3 at,float lod) {
	float h = max(0.0,at.y);
	vec2 uv = shower_uv(at.xz+STORM_WIND*(0.32*h));
	return textureLod(shower_field,uv,lod).r*(1.0-smoothstep(415.0,620.0,h));
}
// The far skyline is drawn in the sky pass. Stop rain there, or at the
// opaque depth buffer for actual port structures and vehicles.
float skyline_distance(vec3 eye,vec3 ray) {
	vec2 local = eye.xz-vec2(330.0,-1750.0);
	float b = dot(local,ray.xz);
	float a = dot(ray.xz,ray.xz);
	float disc = b*b+a*(2900.0*2900.0-dot(local,local));
	if (disc<=0.0 || a<0.0001) { return 4800.0; }
	float t = (sqrt(disc)-b)/a;
	return t>0.0 ? min(t,4800.0) : 4800.0;
}
vec4 rain_column(vec3 start,vec3 ray,float near_m,float far_m,vec3 key,bool night) {
	vec4 layer = vec4(0.0,0.0,0.0,1.0); // premultiplied in-scatter, transmission
	if (shower_clock.y<=0.0 || far_m<=near_m) { return layer; }
	if (ray.y>0.001) { far_m = min(far_m,(620.0-start.y)/ray.y); }
	float step_m = max(0.0,far_m-near_m)/10.0;
	if (step_m<0.1) { return layer; }
	float lod = max(0.0,log2(max(step_m*length(ray.xz)/38.0,1.0)));
	float cosine_key = max(0.0,dot(ray,key));
	vec3 diffuse = night ? vec3(0.013,0.021,0.037) : vec3(0.080,0.099,0.140);
	vec3 sun = night ? vec3(0.058,0.067,0.084) : vec3(0.39,0.244,0.109);
	sun *= 0.19+0.68*pow(cosine_key,4.0)+1.50*pow(cosine_key,24.0);
	for (int i=0;i<10;i++) {
		vec3 at = start+ray*(near_m+(float(i)+0.5)*step_m);
		float rate = falling_rain(at,lod);
		if (rate<0.002) { continue; }
		float transmit = exp(-0.00112*rate*step_m*shower_clock.y);
		float lit = shower_transmit(cloud_base_uv(at,key),night,lod)*exp(-0.43*rate);
		layer.rgb += layer.a*(1.0-transmit)*(diffuse+sun*lit);
		layer.a *= transmit;
	}
	return layer;
}
#endif
