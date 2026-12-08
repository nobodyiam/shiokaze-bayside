// The fifth port map contains orthographic colour and coverage of the built
// bridge, seen from either approach and below, and of both sides of the train.
uniform vec4 railway_frame; // world XZ origin followed by local X in world XZ
global uniform float port_train_z;

vec4 rail_profile(vec4 scene, vec2 pixel, float texels, float weight) {
	float footprint = max(texels,max(length(dFdx(pixel)),length(dFdy(pixel))));
	float mip = clamp(log2(max(footprint,1.0)),0.0,4.0);
	vec4 sample_light = textureLod(port_maps,vec3(pixel/vec2(1024,512),4.0),mip);
	return mix(scene,vec4(sample_light.rgb,1.0),sample_light.a*weight);
}

vec4 railway_reflection(vec4 scene, vec3 world, vec3 ray, float polish, float shutter) {
	vec2 delta = world.xz-railway_frame.xy;
	float fade = 1.0-smoothstep(120.0,174.0,length(delta));
	if (fade<=0.0 || dot(railway_frame.zw,railway_frame.zw)<0.5 || ray.y<=0.005) { return scene; }
	vec2 right = railway_frame.zw;
	vec2 back = vec2(-right.y,right.x);
	vec3 p = vec3(dot(delta,right),world.y,dot(delta,back));
	vec3 r = vec3(dot(ray.xz,right),ray.y,dot(ray.xz,back));
	float blur = 0.008*polish;
	// Paint first sees the moving consist behind the near arch. Its cutouts
	// are from the actual empty flats, bogies and couplings.
	if (abs(r.x)>0.008) {
		float face = abs(p.x)>1.24 ? sign(p.x) : sign(r.x);
		float t = (1.24*face-p.x)/r.x;
		vec2 hit = p.yz+t*r.yz;
		float vehicle_z = hit.y-port_train_z;
		if (t>0.0 && hit.x>9.3 && hit.x<13.7 && vehicle_z>-9.0 && vehicle_z<162.0) {
			float u = face>0.0 ? 166.0-vehicle_z : vehicle_z+10.0;
			float row = face>0.0 ? 272.0 : 336.0;
			vec2 pixel = vec2(u/176.0*1024.0,row+(15.40-hit.x)/8.25*48.0);
			scene = rail_profile(scene,pixel,(blur*t+0.38*shutter)*5.82,fade);
		}
		face = abs(p.x)>3.04 ? sign(p.x) : sign(r.x);
		t = (3.04*face-p.x)/r.x;
		hit = p.yz+t*r.yz;
		if (t>0.0 && hit.x>7.72 && hit.x<27.5 && abs(hit.y)<47.8) {
			float u = face>0.0 ? 48.0-hit.y : 48.0+hit.y;
			vec2 pixel = vec2(u/96.0*512.0+(face<0.0 ? 512.0 : 0.0),(27.70-hit.x)/21.0*112.0);
			scene = rail_profile(scene,pixel,(blur*t+0.38*shutter)*5.33,fade);
		}
	}
	float t = (8.08-p.y)/r.y;
	vec2 roof = p.xz+t*r.xz;
	if (t>0.0 && abs(roof.x)<3.58 && abs(roof.y)<47.8) {
		vec2 pixel = vec2((48.0-roof.y)/96.0*1024.0,128.0+(6.0-roof.x)/12.0*128.0);
		scene = rail_profile(scene,pixel,(blur*t+0.45*shutter)*10.67,fade);
	}
	return scene;
}
