#include "res://shaders/s30_screen.gdshaderinc"

uniform vec4 driver_wipe;
uniform vec4 passenger_wipe;
uniform vec4 stroke_rain;

// Recover the point and phase on the moving rubber from a point on
// the pane. The arm pivots below the glass, offset from the blade line.
float rain_age(vec2 p, vec4 blade, float pixel) {
	vec2 d = p-vec2(blade.x,COWL_Y);
	float r = sqrt(max(0.00001,dot(d,d)-blade.y*blade.y));
	float edge = min(r-blade.z,blade.w-r);
	if (edge<=-pixel) { return 1.0; }
	// Rotate out the tangential blade offset before taking its angle.
	float a = atan(d.y*r+d.x*blade.y,-d.x*r+d.y*blade.y);
	edge = min(edge,r*min(a-STROKE_RAD.x,STROKE_RAD.y-a));
	if (edge<=-pixel) { return 1.0; }
	float t = clamp((a-STROKE_RAD.x)/(STROKE_RAD.y-STROKE_RAD.x),0.0,1.0);
	float phase = acos(1.0-2.0*t)/PI;
	// Rain since the rubber last passed. Integrating rain instead of time
	// keeps the swept area dry under a roof even with the motor parked.
	float then = mix(stroke_rain.w,stroke_rain.z,phase);
	if (wipe.x>0.0 && phase<=wipe.x) {
		if (wipe.x<=1.0) {
			then = mix(stroke_rain.x,wipe.y,phase/wipe.x);
		} else if (2.0-phase<=wipe.x) {
			then = mix(stroke_rain.y,wipe.y,(1.0-phase)/(wipe.x-1.0));
		} else {
			then = mix(stroke_rain.x,stroke_rain.y,phase);
		}
	}
	// Within a full-coverage stroke the incident rain is already in the
	// units used to grow the droplets. Only the feathered edge needs a log.
	float age = max(wipe.y-then,0.0);
	if (edge<pixel) { age -= log(max(0.00001,smoothstep(-pixel,pixel,edge)))/0.60; }
	return age;
}

uniform sampler2D screen_drops : filter_linear,repeat_disable;
uniform vec4 drop_chart;
uniform sampler2D side_drops : filter_linear,repeat_disable;
uniform vec4 side_chart;
uniform vec2 side_film;

bool door_pane(vec3 at, vec3 n) {
	return side_chart.z>0.0 && abs(n.x)>0.68 && abs(at.x)>0.4;
}

vec2 door_chart(vec3 at) {
	return at.zy+vec2(0.0,at.x>0.0 ? 0.5/side_chart.w : 0.0);
}

vec2 pane_chart(vec3 at) {
	return vec2(at.x*screen_hand,dot(at-screen_origin,screen_rise));
}

uniform sampler2D pinned_beads : filter_linear_mipmap,repeat_disable;

// The atlas was baked at a fixed metric density. Fold it at the boundary
// on longer panes and reflect its surface normals with the image.
vec2 bead_tile(vec2 p) {
	return mod((p-vec2(-0.74,-0.05))/vec2(1.48,0.68),2.0);
}
vec2 bead_uv(vec2 tile) {
	return 1.0-abs(tile-1.0);
}

// First and second slope moments keep a sub-pupil lens optically rough
// even when opposite sides of its spherical cap average to zero.
vec4 pane_water(vec2 p, float film, float incident, float lod, bool fine_near, bool large_near, bool door) {
	vec2 tile = bead_tile(p);
	vec4 fine = fine_near ? textureLod(pinned_beads,bead_uv(tile),lod) : vec4(vec2(128.0/255.0),0,128.0/255.0);
	vec2 fine_slope = (fine.rg-vec2(128.0/255.0))*2.70*(1.0-2.0*step(vec2(1.0),tile));
	float phase = clamp(0.5+(fine.a-128.0/255.0)/max(fine.b,0.008),0.015,0.985);
	float formed = smoothstep(phase*0.84,phase*0.84+0.12,incident)*smoothstep(phase*0.72,phase*0.72+0.18,film);
	vec4 cap = vec4(0.0);
	if (large_near) {
		cap = door ? texture(side_drops,(p-side_chart.xy)*side_chart.zw) : texture(screen_drops,(p-drop_chart.xy)*drop_chart.zw);
	}
	float small = formed*(1.0-cap.a);
	float cover = cap.a+fine.b*small;
	vec2 mean = ((cap.rg-cap.aa*0.5)*2.70+small*fine_slope)/max(0.002,cover);
	float fine_square = dot(fine_slope,fine_slope)/max(0.004,fine.b)
		+0.23*fine.b*smoothstep(0.25,1.9,lod);
	vec2 mobile_slope = (cap.rg-cap.aa*0.5)*2.70;
	float mobile_square = dot(mobile_slope,mobile_slope)/max(0.002,cap.a)+0.085*cap.a*(1.0-cap.a);
	float square = (mobile_square+small*fine_square)/max(0.002,cover);
	return vec4(mean,cover,max(dot(mean,mean),square));
}

vec4 front_water(vec3 at, float film) {
	vec2 p = pane_chart(at);
	float pixel = max(0.0007,length(fwidth(p))*0.53);
	float since = min(rain_age(p,driver_wipe,pixel),rain_age(p,passenger_wipe,pixel));
	vec4 water = pane_water(p,film,since,max(0.0,log2(pixel*2075.0)),true,true,false);
	return vec4(water.xyz,film);
}
