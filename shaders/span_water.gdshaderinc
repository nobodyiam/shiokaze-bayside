// Threaded bounds and measured material colours of the built bridge.
// Both the planar body mirrors and the driver's eye trace their own waves.
uniform highp sampler2D span_geometry : filter_nearest, repeat_disable;

vec4 span_word(int address) {
	return texelFetch(span_geometry,ivec2(address%512,address/512),0);
}
vec3 unpack_span_light(float packed_light) {
	int rgb = int(packed_light);
	return vec3(float((rgb>>16)&255),float((rgb>>8)&255),float(rgb&255))/255.0;
}
vec2 span_interval(vec3 p, vec3 inverse_ray, vec3 low, vec3 high) {
	vec3 a=(low-p)*inverse_ray, b=(high-p)*inverse_ray;
	vec3 lo=min(a,b), hi=max(a,b);
	return vec2(max(0.0,max(lo.x,max(lo.y,lo.z))),min(hi.x,min(hi.y,hi.z)));
}

// pixel.x is the eye-to-water path, pixel.y the angular pixel width. The
// subpixel coverage of a sheath is integrated perpendicular to its tangent.
vec4 bridge_waterfront(vec3 origin,vec3 ray,vec2 pixel,bool night,out float distance_m) {
	distance_m=0.0;
	if (ray.y<=0.0 || textureSize(span_geometry,0).x!=512) { return vec4(0.0); }
	vec3 inverse_ray=mix(vec3(1),vec3(-1),lessThan(ray,vec3(0)))/max(abs(ray),vec3(0.000001));
	vec4 roots=span_word(0);
	int wire_root=int(roots.x);
	int finish=int(roots.y);
	vec2 bounds=span_interval(origin,inverse_ray,span_word(1).xyz-3.0,span_word(2).xyz+3.0);
	if (bounds.y<bounds.x) { return vec4(0.0); }
	float depth=bounds.y+0.01;
	float surface_light=-1.0;
	int cursor=1;
	while (cursor<wire_root) {
		vec4 low=span_word(cursor), high=span_word(cursor+1);
		vec2 times=span_interval(origin,inverse_ray,low.xyz,high.xyz);
		if (times.y<times.x || times.x>=depth) { cursor=int(low.w); continue; }
		cursor+=2;
		for (int k=0;k<int(high.w);k++) {
			vec4 a=span_word(cursor);
			if (a.w<0.0) {
				mat3 axes=mat3(span_word(cursor+1).xyz,span_word(cursor+2).xyz,span_word(cursor+3).xyz);
				vec3 p=(origin-a.xyz)*axes, dir=ray*axes;
				vec3 inv=mix(vec3(1),vec3(-1),lessThan(dir,vec3(0)))/max(abs(dir),vec3(0.000001));
				vec3 near_m=-p*inv-abs(inv), far_m=-p*inv+abs(inv);
				float entry=max(near_m.x,max(near_m.y,near_m.z));
				float exit_m=min(far_m.x,min(far_m.y,far_m.z));
				float t=entry>=0.0 ? entry : exit_m;
				if (entry<=exit_m && t>=0.0 && t<depth) {
					vec3 contact=p+dir*t;
					vec3 edge=abs(contact);
					int face=edge.x>=edge.y && edge.x>=edge.z ? 0 : (edge.y>=edge.z ? 1 : 2);
					vec4 light=span_word(cursor+4+face);
					surface_light=light[(contact[face]>0.0 ? 2 : 0)+(night ? 1 : 0)];
					depth=t;
				}
				cursor+=7;
				continue;
			}
			vec4 edge=span_word(cursor+1);
			vec3 e2=span_word(cursor+2).xyz;
			cursor+=3;
			vec3 perp=cross(ray,e2);
			float det=dot(edge.xyz,perp);
			if (abs(det)<0.000001) { continue; }
			vec3 from_a=origin-a.xyz;
			float u=dot(from_a,perp)/det;
			if (u<0.0 || u>1.0) { continue; }
			vec3 q=cross(from_a,edge.xyz);
			float v=dot(ray,q)/det;
			if (v<0.0 || u+v>1.0) { continue; }
			float t=dot(e2,q)/det;
			if (t<0.0 || t>=depth) { continue; }
			depth=t;
			surface_light=night ? edge.w : a.w;
		}
	}
	float wire_alpha=0.0;
	float wire_path=0.0;
	vec3 wire_light=vec3(0);
	float margin=clamp(0.6*pixel.y*(pixel.x+depth),0.015,3.0);
	cursor=wire_root;
	while (cursor<finish) {
		vec4 low=span_word(cursor), high=span_word(cursor+1);
		vec2 times=span_interval(origin,inverse_ray,low.xyz-margin,high.xyz+margin);
		if (times.y<times.x || times.x>=depth) { cursor=int(low.w); continue; }
		cursor+=2;
		for (int k=0;k<int(high.w);k++) {
			vec4 start=span_word(cursor), strand=span_word(cursor+1);
			cursor+=2;
			vec3 across=cross(ray,strand.xyz);
			float norm2=dot(across,across);
			float u=dot(cross(ray,origin-start.xyz),across)/max(0.000001,norm2);
			if (u<0.0 || u>1.0) { continue; }
			vec3 to_wire=start.xyz+u*strand.xyz-origin;
			float t=dot(to_wire,ray);
			if (t<=0.0 || t>=depth) { continue; }
			float off=abs(dot(to_wire,across))*inversesqrt(max(0.000001,norm2));
			float width=clamp(pixel.y*(pixel.x+t),0.01,6.0);
			float radius=start.w;
			float alpha=clamp((off+radius)/width+0.5,0.0,1.0)-clamp((off-radius)/width+0.5,0.0,1.0);
			float coverage=(1.0-wire_alpha)*alpha;
			vec3 jacket=night ? vec3(0.32,0.46,0.61) : vec3(0.59,0.61,0.65);
			vec3 light=0.91*jacket*(0.6+0.52*strand.w*strand.w);
			// The visible stay shader emits this jacket colour in scene space.
			wire_light+=coverage*light;
			wire_path+=coverage*t;
			wire_alpha+=coverage;
		}
	}
	float solid=surface_light>=0.0 ? 1.0-wire_alpha : 0.0;
	distance_m=(wire_path+solid*depth)/max(0.0001,wire_alpha+solid);
	return vec4(wire_light+solid*port_swatch(unpack_span_light(max(0.0,surface_light))),wire_alpha+solid);
}
