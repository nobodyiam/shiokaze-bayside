#include "res://shaders/fleet_visibility.gdshaderinc"

// A moving beam lights the S30 as well as the deck beneath it. Evaluate
// both cutoff lines separately so the hot spots can slip off a curved
// quarter panel while a specular highlight travels along the bumper.
vec3 following_beam(vec3 at, vec3 n, vec3 eye, vec3 tint, float gloss) {
	vec3 value = vec3(0);
	for (int i=0;i<fleet_size;i++) {
		vec4 frame = fleet_frame[i];
		vec4 lamp = fleet_optics[i];
		vec2 back = vec2(-frame.w,frame.z);
		vec2 rel = at.xz-frame.xy;
		vec2 p = vec2(dot(frame.zw,rel),dot(back,rel));
		float reach = -p.y-lamp.x;
		if (reach<0.18 || reach>42.0 || abs(p.x)>0.83*reach+lamp.y) { continue; }
		vec2 sx = (p.x-vec2(lamp.y,-lamp.y))/reach;
		float sy = (at.y-lamp.z)/reach;
		vec2 cut = -0.011+clamp((-sx-0.01)*0.26,vec2(0),vec2(0.046));
		float lens = 0.006+0.052/reach;
		vec2 beam = 1.0-smoothstep(cut-lens,cut+lens,vec2(sy));
		beam *= 1.0-smoothstep(vec2(0.48),vec2(0.82),abs(sx));
		beam *= 0.12+0.88/(1.0+24.0*sx*sx+88.0*sy*sy);
		if (max(beam.x,beam.y)<0.0001) { continue; }
		// The first additional footprint after the emitters is the
		// player. Ignore it on his own exterior, but keep other cars.
		vec4 player = fleet_frame[fleet_size];
		float lateral = fleet_hull[fleet_size].z+dot(at.xz-player.xy,player.zw);
		beam *= fleet_clearance(i,at.xz,lateral,p,reach,lamp.y,1<<fleet_size);
		for (int side=0;side<2;side++) {
			vec2 xz = back-frame.zw*sx[side];
			vec3 source = normalize(vec3(xz.x,-sy,xz.y));
			float facing = max(dot(n,source),0.0);
			float flux = facing*beam[side]*78.0*(1.0-smoothstep(31.0,42.0,reach))/(8.0+reach*reach);
			// Integrate over the unresolved curvature on a narrow trim
			// piece. Avoid an isolated white pixel flickering at speed.
			float spread = 0.013+min(0.19,dot(fwidth(n),fwidth(n)));
			float miss = max(0.0,1.0-dot(source,reflect(-eye,n)));
			float shine = 0.024*spread/((spread+miss)*(spread+miss));
			value += flux*(tint+gloss*shine);
		}
	}
	return vec3(1.0,0.868,0.680)*value/(1.0+1.2*max(value.r,max(value.g,value.b)));
}
