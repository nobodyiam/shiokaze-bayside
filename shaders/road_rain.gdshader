shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec2 rain_band; // full-strength prefix, weight of the last batch
uniform float clock_s;
uniform float exposure = 0.0083333333;
uniform float pupil_diameter = 0.0033;
uniform vec3 motion;
uniform vec3 eye_spin;
uniform vec3 portal;
uniform vec2 forward;
uniform float tunnel_length;
uniform bool near_tunnel;
uniform sampler2D shells : filter_linear, repeat_disable;
uniform mat4 world_to_player;
uniform mat4 world_to_rival;
// Velocity in world space, coachwork atlas row in W. A negative row disables the volume.
uniform vec4 player = vec4(0.0,0.0,0.0,-1.0);
uniform vec4 rival = vec4(0.0,0.0,0.0,-1.0);
#include "res://shaders/water_lighting.gdshaderinc"
varying vec3 player_point;
varying vec3 rival_point;
varying vec3 rain_point;
varying float strength;
varying float end_fraction;
varying vec3 radiance;

float outdoor(vec3 p, float row) {
	vec2 uv = p.xz/vec2(2.4,5.2)+0.5;
	if (row<0.0 || p.y<0.0 || p.y>1.65 || any(lessThan(uv,vec2(0.0))) || any(greaterThan(uv,vec2(1.0)))) {
		return 1.0;
	}
	vec3 encoded = texture(shells,vec2(uv.x,(uv.y+row)*512.0/float(textureSize(shells,0).y))).rgb;
	// Linear filtering commutes with the two-byte height reconstruction.
	vec2 heights = vec2(dot(encoded.rg,vec2(256.0,1.0)/257.0),encoded.b)*1.65;
	float gap = max(p.y-heights.x,heights.y-p.y);
	return smoothstep(-0.003,0.006,gap);
}

void vertex() {
	vec3 extent = vec3(22.0,8.0,22.0);
	float size_seed = fract(dot(INSTANCE_CUSTOM.xyz,vec3(7.71,23.91,43.85)));
	float diameter_mm = mix(0.8,2.7,size_seed*size_seed);
	// Terminal fall speed in still air (Atlas et al.), diameter in millimetres.
	vec3 fall = vec3(3.12,-9.65+10.3*exp(-0.6*diameter_mm),2.46);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 centre = eye+mod(INSTANCE_CUSTOM.xyz*extent+fall*clock_s-eye+0.5*extent,extent)-0.5*extent;
	vec3 view_point = (VIEW_MATRIX*vec4(centre,1.0)).xyz;
	vec3 apparent = fall-motion-cross(eye_spin,centre-eye);
	vec3 travel = mat3(VIEW_MATRIX)*apparent*exposure;
	vec3 first = view_point-0.5*travel;
	vec3 last = view_point+0.5*travel;
	// Clip the shutter interval in front of the lens before dividing by depth.
	float clip_z = -0.055;
	float crosses = (clip_z-first.z)/(abs(travel.z)>0.00001 ? travel.z : 0.00001);
	float lo = first.z>clip_z ? clamp(crosses,0.0,1.0) : 0.0;
	float hi = last.z>clip_z ? clamp(crosses,0.0,1.0) : 1.0;
	float open = max(0.0,hi-lo)*step(min(first.z,last.z),clip_z);
	first = view_point+(lo-0.5)*travel;
	last = view_point+(hi-0.5)*travel;
	vec2 segment = last.xy/max(-last.z,0.055)-first.xy/max(-first.z,0.055);
	float angle = length(segment);
	vec2 along = angle>0.000001 ? segment/angle : vec2(0.0,1.0);
	float t = VERTEX.y+0.5;
	vec3 tip = mix(first,last,t);
	float depth = max(-tip.z,0.055);
	float diameter = diameter_mm*0.001;
	// Entrance pupil focused down the road, combined with one pixel's footprint.
	float defocus = pupil_diameter*abs(1.0-depth/21.0);
	float pixel = (2.0*depth)/(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	float width = sqrt(diameter*diameter+defocus*defocus+pixel*pixel);
	tip.xy += (along*VERTEX.y+vec2(-along.y,along.x)*VERTEX.x)*width;
	POSITION = PROJECTION_MATRIX*vec4(tip,1.0);
	if (open<=0.0) POSITION = vec4(2.0,2.0,2.0,1.0);
	float length_m = angle*depth;
	end_fraction = width/(length_m+width);
	// Spreading a drop over more pixels reduces peak contrast. The source area
	// remains proportional to diameter squared at every apparent velocity.
	strength = min(0.85,34.0*diameter*diameter/(width*(length_m+width)));
	float density = float(INSTANCE_ID)<rain_band.x ? 1.0 : rain_band.y;
	strength *= open*density*(1.0-smoothstep(8.0,11.0,distance(eye,centre)));
	strength *= 1.0-smoothstep(3.35,4.0,abs(eye.y-centre.y));
	float offset = (mix(lo,hi,t)-0.5)*exposure;
	rain_point = centre+fall*offset;
	player_point = (world_to_player*vec4(rain_point-player.xyz*offset,1.0)).xyz;
	rival_point = (world_to_rival*vec4(rain_point-rival.xyz*offset,1.0)).xyz;
	radiance = water_light(centre,(centre-eye)/max(distance(centre,eye),0.0001));
}

void fragment() {
	vec2 p = abs(UV*2.0-1.0);
	float cap = max(0.0,(p.y-1.0+end_fraction)/max(end_fraction,0.00001));
	float coverage = max(0.0,1.0-p.x*p.x-cap*cap);
	float station = dot(rain_point.xz-portal.xz,forward);
	float roof = near_tunnel ? smoothstep(-0.4,0.3,station)*(1.0-smoothstep(tunnel_length-0.3,tunnel_length+0.4,station)) : 0.0;
	ALBEDO = radiance;
	ALPHA = strength*coverage*(1.0-roof)*smoothstep(0.03,0.12,rain_point.y)*outdoor(player_point,player.w)*outdoor(rival_point,rival.w);
}
