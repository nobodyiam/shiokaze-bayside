shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_test_disabled,depth_draw_never,fog_disabled,shadows_disabled;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D opaque_scene : hint_screen_texture,repeat_disable,filter_nearest;
#endif
uniform sampler2D depth_map : hint_depth_texture,repeat_disable,filter_nearest;
#include "res://shaders/harbor_shadow.gdshaderinc"
#include "res://shaders/cabin_air.gdshaderinc"
#include "res://shaders/headlamp_field.gdshaderinc"
#include "res://shaders/landfall_optics.gdshaderinc"
uniform vec3 portal;
uniform vec2 forward;
uniform float tunnel_length;
#include "res://shaders/sea_extinction.gdshaderinc"
global uniform bool port_night;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.0,1.0);
}

// Clip the ray at the portal, including from the inverted wet-road eye.
// Fog beyond the mouth is visible from the dry bore, even on the last
// few frames before the camera itself finally clears the headwall.
vec2 open_path(vec3 eye,vec3 ray,float end) {
	vec2 side = vec2(-forward.y,forward.x);
	vec2 p = eye.xz-portal.xz;
	float station = dot(forward,p);
	float slope = dot(forward,ray.xz);
	bool inside = station>=0.0 && station<tunnel_length;
	float mouth = inside ? (slope>0.0 ? tunnel_length : 0.0) : (station<0.0 ? 0.0 : tunnel_length);
	float t = abs(slope)>0.00001 ? (mouth-station)/slope : end;
	if (inside && abs(dot(side,p))<7.10 && eye.y<6.26) {
		return vec2(t,end);
	}
	if (!inside && t>0.0 && t<end && abs(dot(side,p+t*ray.xz))<7.10 && eye.y+t*ray.y<6.26) {
		return vec2(0.0,t);
	}
	return vec2(0.0,end);
}

// Average the fraction of the exposed path lit through cranes and
// warehouses. Widen the filter to the projected distance per sample
// to prevent a fast pan from picking out isolated truss members.
float shade(vec3 start,vec3 step_m) {
	vec3 scale = vec3(1.0,-1.0,1.0)/extent_m;
	vec3 p = light_coord(start);
	vec3 stride = mat3(to_light)*step_m*(scale/8.0);
	float lod = log2(max(2.4,length(stride.xy*vec2(textureSize(casters,0)))));
	float blocked = 0.0;
	for (int i=0;i<8;i++) {
		vec3 at = p+(float(i)+0.5)*stride;
		blocked += blocked_light(at,lod,port_night);
	}
	return blocked*0.125;
}

// Intersection of the view segment with the forward, finite beam envelope.
// Each half-space is expressed as clearance + t * rate >= 0 in lamp space.
void clip_beam(inout vec2 segment, float clearance, float rate) {
	if (abs(rate)<0.00001) {
		if (clearance<0.0) { segment.y = segment.x-1.0; }
	} else if (rate>0.0) {
		segment.x = max(segment.x,-clearance/rate);
	} else {
		segment.y = min(segment.y,-clearance/rate);
	}
}

float lamp_air(vec3 start, vec3 ray, float reach) {
	if (s30_dipped_power<=0.0) { return 0.0; }
	vec3 origin = (s30_world_to_beam*vec4(start,1.0)).xyz;
	vec3 dir = mat3(s30_world_to_beam)*ray;
	float ahead = -origin.z;
	float rate = -dir.z;
	float far_m = mix(86.0,s30_depth_far,s30_main_beam);
	vec2 segment = vec2(0.0,reach);
	clip_beam(segment,ahead-0.18,rate);
	clip_beam(segment,far_m-ahead,-rate);
	float half_width = 0.83*ahead+s30_lamp_span;
	clip_beam(segment,half_width-origin.x,0.83*rate-dir.x);
	clip_beam(segment,half_width+origin.x,0.83*rate+dir.x);
	float top = mix(0.042,0.39,s30_main_beam);
	clip_beam(segment,top*ahead-origin.y,top*rate-dir.y);
	clip_beam(segment,0.43*ahead+origin.y,0.43*rate+dir.y);
	if (segment.y<=segment.x) { return 0.0; }

	// The arctangent is the exact primitive of the lamp's softened inverse
	// square falloff along this ray. Equal-energy samples resolve the near
	// field even when the headlight illuminates more than 100 m of road.
	float closest = -dot(origin,dir);
	vec3 perpendicular = origin+closest*dir;
	float scale = sqrt(14.0+dot(perpendicular,perpendicular));
	vec2 angle = atan((segment-closest)/scale);
	float mid_m = closest+scale*tan(0.5*(angle.x+angle.y));
	float density = medium(start+mid_m*ray);
	float energy = 0.0;
	for (int i=0;i<6;i++) {
		float t = closest+scale*tan(mix(angle.x,angle.y,(float(i)+0.5)/6.0));
		vec3 p = origin+t*dir;
		float flux = s30_optic(p+vec3(s30_lamp_span,0,0),s30_left_depth)
			+s30_optic(p-vec3(s30_lamp_span,0,0),s30_right_depth);
		// A forward aerosol lobe with a broad return from the smaller
		// droplets. The same warm filaments light the paint and wet asphalt.
		float cos_angle = -dot(normalize(p),dir);
		float phase = 0.055+0.12*pow(1.40-1.26*cos_angle,-1.5);
		energy += flux*phase*(1.0-smoothstep(0.71*far_m,far_m,-p.z));
	}
	float transmission = exp(-density*(mid_m+length(origin+mid_m*dir)));
	return energy*(angle.y-angle.x)/(6.0*scale)*s30_dipped_power*density*transmission;
}

// Integrate each panel only along the visible part of its expanding beam.
float signal_air(vec3 start, vec3 ray, float reach) {
	if (west_light.w<0.5 || distance(start.xz,west_light.xz)>940.0) { return 0.0; }
	vec3 origin = optic_frame(start-west_light.xyz);
	vec3 dir = optic_frame(ray);
	float closest = -dot(origin,dir);
	vec3 near_point = origin+closest*dir;
	float scale = sqrt(25.0+dot(near_point,near_point));
	float sum = 0.0;
	for (int panel=0;panel<2;panel++) {
		float side = panel==0 ? 1.0 : -1.0;
		float z = origin.z*side;
		float dz = dir.z*side;
		vec2 seg = vec2(0.0,reach);
		clip_beam(seg,z-0.8,dz);
		clip_beam(seg,500.0-z,-dz);
		vec2 width = 3.0*(vec2(0.42,0.56)+SIGNAL_SLOPE*z);
		vec2 growth = 3.0*SIGNAL_SLOPE*dz;
		vec2 off = origin.xy+vec2(0.0,0.020*z);
		vec2 slope = dir.xy+vec2(0.0,0.020*dz);
		clip_beam(seg,width.x-off.x,growth.x-slope.x);
		clip_beam(seg,width.x+off.x,growth.x+slope.x);
		clip_beam(seg,width.y-off.y,growth.y-slope.y);
		clip_beam(seg,width.y+off.y,growth.y+slope.y);
		if (seg.y<=seg.x) { continue; }
		vec2 angles = atan((seg-closest)/scale);
		float mid = closest+scale*tan(0.5*(angles.x+angles.y));
		vec3 scatter_at = start+mid*ray;
		float air = medium(scatter_at);
		float energy = 0.0;
		for (int i=0;i<5;i++) {
			float t = closest+scale*tan(mix(angles.x,angles.y,(float(i)+0.5)/5.0));
			vec3 q = origin+t*dir;
			float phase = 0.11+0.12*pow(1.40+1.26*dot(normalize(q),dir),-1.5);
			energy += optic_gain(q)*phase*(1.0-smoothstep(320.0,500.0,abs(q.z)));
		}
		float transmit = exp(-path_depth(west_light.xyz,scatter_at)-path_depth(scatter_at,start));
		sum += 86000.0*air*transmit*energy*(angles.y-angles.x)/(5.0*scale);
	}
	return sum;
}

void fragment() {
	float z = textureLod(depth_map,SCREEN_UV,0.0).r;
	vec3 ndc = vec3(SCREEN_UV*2.0-1.0,z);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z = z*2.0-1.0;
#endif
	vec4 q = INV_PROJECTION_MATRIX*vec4(ndc,1.0);
	float radius = length(q.xyz);
	vec3 ray = mat3(INV_VIEW_MATRIX)*(q.xyz/radius);
	float distance_m = z<0.0000001 ? 2000.0 : radius/max(q.w,0.00001);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec2 path = open_path(eye,ray,distance_m);
	if (seated_eye && (CAMERA_VISIBLE_LAYERS & 16u)!=0u) {
		path.x = max(path.x,glass_distance(SCREEN_UV)*radius/max(0.00001,-q.z));
	}
	float reach = min(path.y-path.x,310.0);
	if (reach<0.1) { discard; }
	vec3 start = eye+ray*path.x;
	vec3 step_m = ray*reach;
	// Over short, near-horizontal paths the midpoint already resolves
	// the change in density. Retain three samples into the distance.
	float air = medium(start+0.5*step_m);
	if (reach>27.0 || abs(step_m.y)>4.0) {
		air = air*0.44444+(medium(start+0.11270*step_m)+medium(start+0.88730*step_m))*0.27778;
	}
	float opacity = 1.0-exp(-reach*air);
	float phase = max((mat3(to_light)*ray).z,0.0);
	vec3 color = port_night ? vec3(0.121,0.192,0.308) : vec3(0.44,0.47,0.58);
	vec3 key = port_night ? vec3(0.31,0.34,0.39) : vec3(0.91,0.51,0.14);
	if (phase>0.70 && opacity>0.008) {
		float occlusion = shade(start,step_m);
		float source = 0.60*pow(phase,12.0)+0.88*pow(phase,84.0);
		float veil = (cloud_transmission(start+step_m*0.15,port_night)
			+2.0*cloud_transmission(start+step_m*0.50,port_night)
			+cloud_transmission(start+step_m*0.85,port_night))*0.25;
		color += key*source*(1.0-0.92*occlusion)*veil;
	}
	float scattered = lamp_air(start,ray,reach);
	float signal = signal_air(start,ray,min(path.y-path.x,650.0));
	vec3 inscatter = color*opacity+vec3(1.0,0.85,0.65)*scattered+SIGNAL_GREEN*signal;
	if (shower_clock.y>0.0 && reach>=310.0) {
		float end = min(path.y-path.x,4800.0);
		if (z<0.0000001) { end = skyline_distance(start,ray); }
		vec4 distant = rain_column(start,ray,reach,end,port_night ? BAY_MOON : BAY_SUN,port_night);
		inscatter += (1.0-opacity)*distant.rgb;
		opacity += (1.0-opacity)*(1.0-distant.a);
	}
	float coverage = opacity*port_front.z;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// This is the first transparent layer. The GL target blends display
	// values, so derive the premultiplied term from the opaque scene in
	// linear light. This also keeps extinction over bright skies correct.
	vec3 back = textureLod(opaque_scene,SCREEN_UV,0.0).rgb;
	vec3 linear_back = mix(back/12.92,pow((back+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),back));
	vec3 radiance = linear_back*(1.0-coverage)+inscatter*port_front.z;
	vec3 display = mix(12.92*radiance,1.055*pow(radiance,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),radiance));
	// The GL source is limited to display white before the hardware blend.
	// Supply enough coverage to carry even a bright beam through thin air.
	vec3 rise = (min(display,vec3(1.0))-back)/max(vec3(0.00001),1.0-back);
	coverage = max(coverage,max(rise.r,max(rise.g,rise.b)));
	ALBEDO = max(display-back*(1.0-coverage),vec3(0.0))/max(coverage,0.00001);
#else
	ALBEDO = inscatter/max(opacity,0.00001);
#endif
	ALPHA = coverage;
}
