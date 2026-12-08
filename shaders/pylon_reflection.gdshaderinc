// Reflection proxies for the tapering shafts and the two haunched struts.
// Project each section into a strip perpendicular to the reflected ray.
// Convolve its width in metres with the finish, shutter and pixel footprint.
global uniform bool port_night;
uniform vec4 pylon_frames[3];
uniform vec3 pylon_levels;
// Anchorage points are in upright tower coordinates, on the graded deck.
uniform vec3 stay_feet[120];
uniform vec4 stay_heads;
uniform vec2 stay_shape; // sag coefficient and sheath radius

float girder_coverage(float off, float half_width, float blur) {
	float edge = max(0.05,0.54*length(vec2(blur,fwidth(off))));
	return smoothstep(-edge,edge,off+half_width)-smoothstep(-edge,edge,off-half_width);
}

vec4 stay_reflection(vec4 env, int tower, vec3 p, vec3 r, float shutter, float polish, float fade) {
	vec3 dx = dFdx(r), dy = dFdy(r);
	vec3 dp_x = dFdx(p), dp_y = dFdy(p);
	vec3 inv_ray = 1.0 / mix(max(abs(r),vec3(0.00001)),-max(abs(r),vec3(0.00001)),lessThan(r,vec3(0.0)));
	vec3 colour = port_night ? vec3(0.32,0.46,0.61) : vec3(0.59,0.61,0.65);
	for (int fan=0;fan<4;fan++) {
		int base = tower*40+fan*10;
		float side = fan<2 ? -1.0 : 1.0;
		float end = fan%2==0 ? -1.0 : 1.0;
		vec3 head = vec3(side*stay_heads.x,stay_heads.y,end*stay_heads.z);
		vec3 first = stay_feet[base], last = stay_feet[base+9];
		// Reject whole fans, including the curved deck's lateral offset.
		vec3 a = min(first,last);
		vec3 b = vec3(max(first.x,last.x),stay_heads.y+9.0*stay_heads.w,max(first.z,last.z));
		vec3 slab0 = (min(a,head)-vec3(0.8)-p)*inv_ray;
		vec3 slab1 = (max(b,head)+vec3(0.8)-p)*inv_ray;
		vec3 near_t = min(slab0,slab1), far_t = max(slab0,slab1);
		if (max(max(near_t.x,near_t.y),max(near_t.z,0.0))>min(min(far_t.x,far_t.y),far_t.z)) { continue; }
		for (int i=0;i<10;i++) {
			vec3 foot = stay_feet[base+i];
			vec3 span = head+vec3(0.0,float(i)*stay_heads.w,0.0)-foot;
			vec3 normal = cross(r,span);
			float u = clamp(dot(cross(r,p-foot),normal)/max(0.00001,dot(normal,normal)),0.0,1.0);
			// Intersect the same eight sagging spans as the visible ribbon.
			float start = min(floor(8.0*u),7.0)/8.0;
			float sag = stay_shape.x*span.z*span.z;
			vec3 tangent = span-vec3(0.0,sag*(0.875-2.0*start),0.0);
			vec3 centre = foot+start*span-vec3(0.0,sag*start*(1.0-start),0.0);
			normal = cross(r,tangent);
			float norm2 = max(0.00001,dot(normal,normal));
			u = clamp(start+dot(cross(r,p-centre),normal)/norm2,0.0,1.0);
			centre += (u-start)*tangent;
			float path = dot(centre-p,r);
			if (path<=0.0) { continue; }
			normal *= inversesqrt(norm2);
			float off = length(cross(centre-p,r));
			vec2 pixel = vec2(dot(dp_x+path*dx,normal),dot(dp_y+path*dy,normal));
			float edge = max(0.001,0.5*length(vec4(pixel,shutter*normal.z,polish*path)));
			float reach = u*length(span);
			float boot = 1.0-smoothstep(2.18,2.20,reach);
			float radius = stay_shape.y+0.052*boot+0.07*(1.0-smoothstep(0.55,0.62,reach));
			float alpha = clamp((radius-off)/edge*0.5+0.5,0.0,min(1.0,radius/edge));
			vec3 jacket = colour*(0.60+0.52*u*u);
			vec3 steel = colour*vec3(1.34,1.08,0.91)*0.74;
			env = mix(env,vec4(0.91*mix(jacket,steel,boot),1.0),alpha*fade);
		}
	}
	return env;
}

vec4 pylon_reflection(vec4 env, vec3 world, vec3 ray, float shutter, float lod) {
	int tower = 1;
	if (abs(world.z-pylon_frames[0].y)<abs(world.z-pylon_frames[tower].y)) { tower = 0; }
	if (abs(world.z-pylon_frames[2].y)<abs(world.z-pylon_frames[tower].y)) { tower = 2; }
	vec4 frame = pylon_frames[tower];
	vec2 back = vec2(-frame.w,frame.z);
	vec2 delta = world.xz-frame.xy;
	vec3 p = vec3(dot(delta,frame.zw),world.y-pylon_levels[tower],dot(delta,back));
	float weight = 1.0-smoothstep(99.0,145.0,abs(p.z));
	float fan_weight = 1.0-smoothstep(136.0,161.0,abs(p.z));
	if (fan_weight<0.001 || abs(p.x)>32.0) { return env; }
	vec3 r = vec3(dot(ray.xz,frame.zw),ray.y,dot(ray.xz,back));
	float polish = 0.031*lod;
	env = stay_reflection(env,tower,p,r,shutter,polish*0.58,fan_weight);
	if (weight<0.001) { return env; }
	vec3 white = port_night ? vec3(0.81,1.28,1.85) : vec3(0.51,0.59,0.71);
	vec2 axis = r.yz/max(length(r.yz),0.001);
	vec2 lateral = vec2(-axis.y,axis.x);
	for (int i=0; i<2; i++) {
		float level = i==0 ? 55.0 : 24.0;
		vec2 to_beam = vec2(level,0)-p.yz;
		float path = dot(to_beam,axis)/max(length(r.yz),0.001);
		float x = p.x+r.x*path;
		float blur = shutter*abs(lateral.y)+polish*abs(path);
		float offset = dot(to_beam,lateral);
		float mask = girder_coverage(offset,dot(abs(lateral),vec2(1.06,1.58)),blur);
		mask *= step(0.0,path)*girder_coverage(x,i==0 ? 8.85 : 10.0,blur)*weight;
		vec3 tint = white*(0.22+0.35*smoothstep(2.0,8.2,abs(x)));
		if (i==1) {
			float lamp = girder_coverage(offset-1.31*lateral.x,0.25*abs(lateral.y),blur);
			lamp *= girder_coverage(abs(x)-2.12,1.72,blur);
			tint += vec3(4.7,2.88,1.15)*lamp;
		}
		env = mix(env,vec4(tint,1.0),mask);
	}
	float side = sign(r.x);
	axis = r.xz/max(length(r.xz),0.001);
	lateral = vec2(-axis.y,axis.x);
	vec2 to_leg = vec2(side*10.0,0)-p.xz;
	float path = dot(to_leg,axis)/max(length(r.xz),0.001);
	float y = p.y+path*r.y;
	float taper = clamp((y-6.2)/32.8,0.0,1.0);
	to_leg.x = side*mix(11.4,8.85,taper)-p.x;
	float width = dot(abs(lateral),mix(vec2(1.81,2.58),vec2(1.24,1.86),taper));
	float blur = shutter*abs(lateral.y)+polish*abs(path);
	float mask = girder_coverage(dot(to_leg,lateral),width,blur);
	mask *= step(0.0,path)*girder_coverage(y-31.3,28.8,blur)*weight;
	vec3 upright_color = white*(1.0-0.44*taper)*(0.34+0.66*abs(axis.y));
	return mix(env,vec4(upright_color,1.0),mask);
}
