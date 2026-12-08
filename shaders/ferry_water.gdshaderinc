// Planar position and yaw of the live vessel, followed by six stern positions
// sampled five seconds apart. All distances in this shader are in metres.
uniform vec4 ferry_pose;
uniform vec2 ferry_trail[6];
uniform sampler2D ferry_atlas : source_color, filter_linear_mipmap, repeat_disable;

vec4 ferry_elevation(vec3 p, vec3 d, int view, out float path_sum) {
	path_sum = 0.0;
	if (view == 1) { p = vec3(-p.z,p.y,p.x); d = vec3(-d.z,d.y,d.x); }
	else if (view == 2) { p.xz = -p.xz; d.xz = -d.xz; }
	else if (view == 3) { p = vec3(p.z,p.y,-p.x); d = vec3(d.z,d.y,-d.x); }
	vec4 ink = vec4(0.0);
	for (int i=0; i<3; i++) {
		float depth = float(1-i)*(view%2==0 ? 7.8 : 32.5);
		float t = (depth-p.z)/min(-0.001,d.z);
		vec2 h = p.xy+t*d.xy;
		vec2 uv = vec2(0.5)+(h-vec2(0.0,11.5))/vec2(112.0,-28.0);
		if (t>=0.0 && all(greaterThan(uv,vec2(0.0))) && all(lessThan(uv,vec2(1.0)))) {
			vec4 slice = textureLod(ferry_atlas,vec2(uv.x,(float(view*3+i)+uv.y)/12.0),
				clamp(log2(max(1.0,0.004*t)),0.0,3.0));
			float coverage = (1.0-ink.a)*slice.a;
			ink += vec4(slice.rgb*coverage,coverage);
			path_sum += t*coverage;
		}
	}
	return ink;
}

vec4 passing_ferry(vec3 source, vec3 reflected_ray, out float path) {
	path = 0.0;
	vec2 x = ferry_pose.zw;
	vec2 z = vec2(-x.y,x.x);
	vec2 gap = source.xz-ferry_pose.xy;
	vec3 p = vec3(dot(gap,x),source.y+4.05,dot(gap,z));
	vec3 d = vec3(dot(reflected_ray.xz,x),reflected_ray.y,dot(reflected_ray.xz,z));
	float closest = max(0.0,-dot(p.xz,d.xz)/max(0.01,dot(d.xz,d.xz)));
	if (length(p.xz+closest*d.xz)>49.0 || p.y+closest*d.y>30.0) { return vec4(0.0); }
	float broad = smoothstep(0.26,0.46,abs(d.z));
	vec4 side = vec4(0.0);
	vec4 end = vec4(0.0);
	float side_path = 0.0, end_path = 0.0;
	if (broad>0.0) { side = ferry_elevation(p,d,d.z<0.0 ? 0 : 2,side_path); }
	if (broad<1.0) { end = ferry_elevation(p,d,d.x<0.0 ? 1 : 3,end_path); }
	vec4 ink = mix(end,side,broad);
	path = mix(end_path,side_path,broad)/max(0.0001,ink.a);
	return ink;
}

// Resolve both wash shoulders from their nearest point on the historic stern
// track. This keeps the old wake in the bend when the bow is already straight.
vec2 ferry_wash(vec2 position_m, float swell, float pixel_m) {
	vec2 strip = vec2(0.0);
	float lateral = 10000.0;
	for (int i=0; i<5; i++) {
		vec2 section = ferry_trail[i+1]-ferry_trail[i];
		float u = dot(position_m-ferry_trail[i],section)/max(dot(section,section),0.01);
		if ((i==0 && u<0.0) || (i==4 && u>1.0)) { continue; }
		float t = clamp(u,0.0,1.0);
		vec2 delta = position_m-ferry_trail[i]-section*t;
		float dist = length(delta);
		if (dist<lateral) {
			lateral = dist;
			strip = vec2(float(i)+t,dot(delta,normalize(vec2(-section.y,section.x))));
		}
	}
	float run = strip.x*23.25;
	float side = abs(strip.y);
	if (lateral>9.0+0.38*run || lateral>50.0) { return vec2(0.0); }
	float fade = (1.0-smoothstep(78.0,116.25,run))*smoothstep(0.0,5.5,run);
	float crest = side-5.8-0.24*run;
	float shoulders = exp(-0.13*crest*crest)*fade;
	float propeller = exp(-side*side/(7.0+0.65*run))*exp(-run*0.032)*fade;
	float chop = sin(run*0.80-side*1.9+2.8*swell);
	chop *= 1.0-smoothstep(0.45,3.6,pixel_m);
	return vec2(shoulders*(0.6+0.4*chop),propeller*(0.65+0.28*swell)+0.40*shoulders*max(chop,0.0));
}
