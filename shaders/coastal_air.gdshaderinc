// XY is wind displacement at the interpolated display time. Z gates
// weather during static probe capture. W is regional precipitation.
#include "res://shaders/sky_scatter.gdshaderinc"
global uniform sampler2D shower_cloud : repeat_disable,filter_linear_mipmap;
uniform sampler2D squall : repeat_enable,filter_linear_mipmap;

// All receivers use world metres, the same azimuth and mean sea level.
vec3 shore_hit(vec3 p,vec3 d,vec2 centre,float radius) {
	vec2 o = (p.xz-centre)/radius;
	float along = dot(d.xz,d.xz);
	float v = dot(o,d.xz);
	float r = (sqrt(max(v*v+along*(1.0-dot(o,o)),0.0))-v)/max(along,0.01);
	vec2 wall = o+d.xz*r;
	return vec3(0.5+atan(wall.x,-wall.y)/TAU,(p.y+4.05)/radius+d.y*r,r*radius);
}

vec3 storm_wall(vec3 eye,vec3 ray) {
	return shore_hit(eye,ray,vec2(130,-1500)+offshore_drift(),3850.0);
}

vec3 opening_bank(vec2 uv,vec3 d) {
	if (d.y>0.91 || d.y< -0.055 || port_front.z<0.01) { return vec3(0.0); }
	uv.y = (2750.0-uv.y*3850.0)/2850.0;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= floor(dx.x+0.5);
	dy.x -= floor(dy.x+0.5);
	float ends = smoothstep(0.03,0.09,uv.y)*(1.0-smoothstep(0.975,1.0,uv.y));
	uv.y = clamp(uv.y,0.02,0.98);
	return ends*textureGrad(squall,uv,dx,dy).rgb;
}

// Each slice integrates 40 vertical metres of extinction and illumination.
// A 16-texel wrapped border keeps all five filter levels inside their slice.
vec3 cloud_slab(vec3 at,int layer,float lod) {
	vec2 cell = vec2(float(layer%8),float(layer/8))*vec2(288.0,224.0);
	vec2 uv = fract(shower_uv(at.xz+STORM_WIND*(at.y*0.32)));
	return textureLod(shower_cloud,(cell+vec2(16.0)+uv*vec2(256.0,192.0))/vec2(2304.0,448.0),lod).rgb;
}

vec3 front_sample_to(vec3 eye,vec3 d,bool night,float limit,vec3 wall) {
	vec3 offshore = opening_bank(wall.xy,d);
	if (limit<wall.z) { offshore=vec3(0.0); }
	float end_m=min(14900.0,limit);
	if (shower_clock.y<=0.0 || port_front.z<0.01) { return offshore; }
	offshore.b *= 1.0-shower_clock.y;
	if (d.y<0.022) { return offshore; }
	float bottom_m = (CLOUD_BASE-eye.y)/d.y;
	float full_step = (CLOUD_TOP-CLOUD_BASE)/(16.0*d.y);
	float trans = 1.0;
	float light = 0.0;
	for (int i=0;i<16;i++) {
		float near_m = max(0.0,bottom_m+float(i)*full_step);
		float far_m = min(end_m,bottom_m+float(i+1)*full_step);
		if (near_m>=end_m) { break; }
		float stride = far_m-near_m;
		if (stride<=0.0) { continue; }
		float t = (near_m+far_m)*0.5;
		// An oblique path can travel hundreds of horizontal metres within one slice.
		// Integrate along its footprint before exponentiating optical depth.
		float length_xz = stride*length(d.xz);
		float lod = clamp(log2(max(1.0,length_xz/92.0)),0.0,4.0);
		vec3 sample_cloud;
		if (length_xz>135.0) {
			vec3 delta = d*(0.288675*stride);
			sample_cloud = 0.5*(cloud_slab(eye+t*d-delta,i,lod)+cloud_slab(eye+t*d+delta,i,lod));
		} else {
			sample_cloud = cloud_slab(eye+t*d,i,lod);
		}
		float density = sample_cloud.r*(1.0-smoothstep(12100.0,14900.0,t));
		float scatter = 1.0-exp(-0.0039*density*stride);
		light += trans*scatter*(night ? sample_cloud.b : sample_cloud.g)/max(0.001,sample_cloud.r);
		trans *= 1.0-scatter;
		if (trans<0.008) { break; }
	}
	float detail = smoothstep(0.025,0.10,d.y)*shower_clock.y;
	float cover = (1.0-trans)*detail;
	return vec3(cover+(1.0-cover)*offshore.r,
		light*detail+(1.0-cover)*offshore.g,(1.0-cover)*offshore.b);
}

vec3 front_sample(vec3 eye,vec3 d,bool night) {
	return front_sample_to(eye,d,night,100000.0,storm_wall(eye,d));
}

vec3 cloud_light(vec3 background,vec3 air,vec3 d,bool night) {
	float west = max(dot(d,vec3(-0.39,0.167,-0.905)),0.0);
	float phase = 0.43+0.50*west*west+0.76*pow(west,18.0);
	vec3 shade = night ? vec3(0.040,0.065,0.11) : vec3(0.22,0.24,0.315);
	vec3 key = night ? vec3(0.24,0.30,0.37) : vec3(0.82,0.48,0.27);
	float apron = 1.0-smoothstep(0.0,0.19,d.y);
	shade += (night ? vec3(0.061,0.056,0.052) : vec3(0.17,0.125,0.11))*apron;
	// G is premultiplied by coverage when integrating the volume.
	vec3 bank = shade*air.r + key*phase*air.g;
	// Near the source, thick cloud extinguishes the bright core completely.
	float forward = smoothstep(0.94,0.998,dot(d,night ? BAY_MOON : BAY_SUN));
	return background + (bank-background*air.r)*mix(night ? 0.80 : 0.91,1.0,forward);
}

vec3 rain_curtain(vec3 background,vec3 air,vec3 d,bool night) {
	float sun = pow(max(dot(d,vec3(-0.39,0.094,-0.916)),0.0),13.0);
	vec3 veil = night ? vec3(0.135,0.165,0.22) : vec3(0.41,0.395,0.475);
	veil += sun*(night ? vec3(0.10,0.09,0.09) : vec3(0.53,0.28,0.084));
	float depth = air.b*(1.0-air.r)*(night ? 1.15 : 2.3)*(0.65+0.55*port_front.w);
	return mix(veil,background,exp(-depth));
}
