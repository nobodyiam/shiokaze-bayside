// Orthographic survey of the same two cliff meshes. Red is height in metres,
// green is the photographed rock value, blue is signed distance to the waterline.
uniform mat4 world_to_cape;
uniform sampler2D cape_shoal : filter_linear, repeat_disable;
const vec2 CAPE_CORNER = vec2(-120.0,-250.0);
const vec2 CAPE_SIZE = vec2(260.0,430.0);

vec2 cape_uv(vec2 local) { return (local-CAPE_CORNER)/CAPE_SIZE; }
float cape_height(vec2 at) { return textureLod(cape_shoal,cape_uv(at),0.0).r*64.0-9.0; }

vec4 headland_reflection(vec3 at, vec3 ray, bool night, out float reach) {
	reach = 0.0;
	vec3 dir = mat3(world_to_cape)*ray;
	vec2 reciprocal = 1.0 / mix(dir.xz,vec2(0.00001),lessThan(abs(dir.xz),vec2(0.00001)));
	vec2 edge0 = (CAPE_CORNER-at.xz)*reciprocal;
	vec2 edge1 = (CAPE_CORNER+CAPE_SIZE-at.xz)*reciprocal;
	vec2 entry = min(edge0,edge1), exit_m = max(edge0,edge1);
	float start = max(0.05,max(entry.x,entry.y));
	float end = min(min(exit_m.x,exit_m.y),min(1600.0,58.0/max(0.0001,dir.y)));
	if (end<=start || at.y+start*dir.y>48.0) { return vec4(0.0); }
	float step_m = max(0.5,(end-start)/52.0);
	float hit = start;
	for (int i=0;i<53;i++) {
		vec3 sample_p = at+dir*hit;
		if (cape_height(sample_p.xz)>sample_p.y) {
			float lo = max(start,hit-step_m), hi = hit;
			for (int j=0;j<4;j++) {
				float mid = 0.5*(lo+hi);
				vec3 q = at+dir*mid;
				if (cape_height(q.xz)>q.y) { hi=mid; } else { lo=mid; }
			}
			reach = hi;
			vec2 p = at.xz+dir.xz*reach;
			vec3 n = normalize(vec3(cape_height(p-vec2(1,0))-cape_height(p+vec2(1,0)),2.0,
				cape_height(p-vec2(0,1))-cape_height(p+vec2(0,1))));
			float tone = textureLod(cape_shoal,cape_uv(p),0.0).g;
			vec3 key = mat3(world_to_cape)*(night ? BAY_MOON : BAY_SUN);
			float light = max(dot(n,key),0.0);
			vec3 rock = port_swatch(vec3(tone))*(night ? vec3(0.07,0.09,0.14) : vec3(0.38,0.43,0.48));
			rock += port_swatch(vec3(tone))*(night ? vec3(0.18,0.20,0.27) : vec3(0.92,0.65,0.42))*light;
			vec3 haze = port_swatch(night ? vec3(0.157,0.20,0.294) : vec3(0.271,0.341,0.435))*0.64;
			return vec4(mix(haze,rock,exp(-0.00188*reach)),1.0);
		}
		hit += step_m;
	}
	return vec4(0.0);
}

float shore_break(vec2 p,float wave,float footprint) {
	vec2 uv = cape_uv(p);
	if (any(lessThan(uv,vec2(0.0))) || any(greaterThan(uv,vec2(1.0)))) { return 0.0; }
	float shore = (textureLod(cape_shoal,uv,0.0).b-0.5)*32.0;
	float phase = shore*1.17+TIME*1.45+1.15*sin(dot(p,vec2(0.045,0.074)));
	float comb = 0.5+0.5*sin(phase);
	float breakup = 0.48+0.24*sin(0.91*p.x-0.45*p.y)+0.23*wave;
	return (1.0-smoothstep(0.5,8.0,shore))*smoothstep(-2.5,0.1,shore)
		*mix(smoothstep(0.42,0.90,comb+breakup*0.25),0.46,smoothstep(0.5,3.8,footprint))*clamp(breakup,0.12,0.88);
}
