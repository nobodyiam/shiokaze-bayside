#include "res://shaders/fleet_visibility.gdshaderinc"
// The coupes have different front and rear overhangs. W marks the two
// real depth-projected player lamps: add their reflections, never a
// second pool of direct light on top of the dipped beam.
uniform vec4 fleet_tail[14];

#include "res://shaders/lamp_aperture.gdshaderinc"
uniform vec4 fleet_lens[14]; // front width/height, rear width/height in metres

// Project a vertical lens into water-normal slope space. du and dv are
// independent at grazing incidence: a tall wagon stop lamp and a wide
// coupe lamp do not paint the same reflection.
float lens_return(vec3 arm,vec3 view,vec2 right,vec2 lens,vec2 tilt,float sigma,vec2 pixel_x,vec2 pixel_y,float view_inv) {
	float inv = inversesqrt(dot(arm,arm));
	vec3 l = arm*inv;
	float bottom = max(0.012,l.y+view.y);
	vec2 slope = (l.xz+view.xz)/bottom;
	vec2 offset = slope-tilt;
	vec2 ll = l.xz-l.y*slope;
	vec2 vv = view.xz-view.y*slope;
	vec2 du = lens.x*inv/bottom*(right-dot(l.xz,right)*ll);
	vec2 dv = lens.y*inv/bottom*(-slope-l.y*ll);
	// The receiver's pixel area also subtends a range of half vectors.
	vec2 dx = ((ll*dot(l.xz,pixel_x)-pixel_x)*inv+(vv*dot(view.xz,pixel_x)-pixel_x)*view_inv)/bottom;
	vec2 dy = ((ll*dot(l.xz,pixel_y)-pixel_y)*inv+(vv*dot(view.xz,pixel_y)-pixel_y)*view_inv)/bottom;
	float width = sqrt(sigma*sigma+(dot(dx,dx)+dot(dy,dy))/24.0);
	if (any(greaterThan(abs(offset),0.5*(abs(du)+abs(dv))+4.5*width))) { return 0.0; }
	float nh = inversesqrt(1.0+dot(slope,slope));
	float vh = clamp((dot(view.xz,slope)+view.y)*nh,0.0,1.0);
	float visible = min(2.0,vh/(max(0.012,view.y)*nh));
	return wet_lamp(offset,du,dv,width)*water_fresnel(vh)*visible;
}

vec3 fleet_sheen(vec3 eye,vec3 ground,float road_x,vec3 pigment,vec2 tilt,float sigma,float covered,vec2 pixel_x,vec2 pixel_y) {
	vec3 light = vec3(0);
	float view_inv = inversesqrt(max(0.0001,dot(eye-ground,eye-ground)));
	vec3 toward = (eye-ground)*view_inv;
	for (int i=0;i<fleet_size;i++) {
		vec4 frame = fleet_frame[i];
		vec2 rel = ground.xz-frame.xy;
		if (dot(rel,rel)>2704.0) { continue; }
		vec4 optic = fleet_optics[i];
		vec2 across = frame.zw;
		vec2 back = vec2(-across.y,across.x);
		vec2 p = vec2(dot(rel,across),dot(rel,back));
		bool front = p.y<0.0;
		vec4 tail = fleet_tail[i];
		float reach = abs(p.y)-(front ? optic.x : tail.z);
		if (reach<0.12) { continue; }
		float span = front ? optic.y : tail.x;
		float height = (front ? optic.z : tail.y)-ground.y;
		float range = 1.0-smoothstep(front ? 34.0 : 30.0,front ? 47.0 : 46.0,reach);
		float axial = dot(toward.xz,back)*sign(p.y);
		bool direct = front && tail.w<0.5;
		if (!direct && (axial<0.05 || covered<0.006)) { continue; }
		float width = front ? 0.62*reach : 1.23*reach;
		if (range<0.001 || abs(p.x)>span+width) { continue; }
		vec2 bulbs = vec2(span,-span)-p.x;
		vec2 mask = (1.0-smoothstep(vec2(0.27*reach),vec2(width),abs(bulbs)))*range;
		vec3 hue = front ? vec3(1.0,0.73,0.49) : vec3(1.0,0.0040,0.0018);
		vec2 wash = vec2(0);
		if (front) {
			mask *= smoothstep(2.45*height,5.95*height,reach);
			if (direct) {
				float tight = reach*reach;
				vec2 optical = 0.16+0.84*tight/(tight+26.0*bulbs*bulbs+23.0);
				wash = optical*(252.0*height/(reach*(16.0+tight)));
			}
		}
		vec2 reflection = vec2(0);
		if (axial>=0.05 && covered>=0.006) {
			vec2 dimensions = front ? fleet_lens[i].xy : fleet_lens[i].zw;
			vec2 line = -back*(sign(p.y)*reach);
			for (int side=0;side<2;side++) {
				vec2 pos = line+across*bulbs[side];
				reflection[side] = lens_return(vec3(pos.x,height,pos.y),toward,across,dimensions,tilt,sigma,pixel_x,pixel_y,view_inv);
			}
		}
		if (max(reflection.x+wash.x,reflection.y+wash.y)<=0.0) { continue; }
		mask *= fleet_clearance(i,ground.xz,road_x,p,reach,span,0);
		if (direct) {
			vec3 albedo = OUTPUT_IS_SRGB ? wet_energy(pigment) : pigment;
			light += hue*albedo*min(1.36,dot(wash,mask));
		}
		// The planar image already carries the visible housing and lens.
		// Add the directional emission above its display-range reflection.
		float emission = front ? 10.0 : mix(2.8,8.0,optic.w);
		light += hue*((emission-1.0)*covered*dot(mask,reflection));
	}
	return light;
}
