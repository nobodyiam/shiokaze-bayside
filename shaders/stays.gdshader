shader_type spatial;
render_mode cull_disabled,blend_mix,depth_draw_never,unshaded,shadows_disabled;
global uniform bool port_night;
uniform float travel_m;
varying float across;
varying float projected_motion;
uniform float cable_radius = 0.092;

void vertex() {
	// A strip carrying the cable tangent. Widen it to include the
	// fractional-pixel footprint and the swept width during the exposure.
	vec3 eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
	vec3 side = normalize(cross(eye-VERTEX,NORMAL)+vec3(0.00001));
	float mpp = length(eye-VERTEX)*2.0/(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]));
	projected_motion = travel_m*abs(side.z);
	// Reserve room for a socket and elastomer boot in the first segment.
	across = UV.x*((UV.y<=0.125 ? 0.225 : cable_radius)+mpp+0.5*projected_motion);
	VERTEX += across*side;
}

void fragment() {
	float width = max(length(vec2(fwidth(across),projected_motion)),0.002);
	float reach = UV2.x;
	float blur = max(0.02,0.5*max(fwidth(reach),travel_m*0.65));
	float boot = 1.0-smoothstep(2.18-blur,2.20+blur,reach);
	float socket = 1.0-smoothstep(0.55-blur,0.62+blur,reach);
	float bead = min(1.0,0.06/blur)*(1.0-smoothstep(0.04,0.07+blur,abs(reach-2.09)));
	float radius = cable_radius+0.052*boot+0.07*socket+0.03*bead;
	float a = clamp((across+radius)/width+0.5,0.0,1.0);
	float b = clamp((across-radius)/width+0.5,0.0,1.0);
	ALPHA = max(a-b,0.0);
	float rim = smoothstep(-0.8,0.1,across/radius)*(1.0-smoothstep(0.56,0.99,across/radius));
	float sheen = mix(0.74+0.35*rim,0.91,smoothstep(0.05,0.18,width));
	vec3 cable = port_night ? vec3(0.32,0.46,0.61) : vec3(0.59,0.61,0.65);
	vec3 jacket = cable*(0.60+0.52*UV.y*UV.y);
	vec3 steel = cable*vec3(1.34,1.08,0.91)*(0.52+0.36*rim-0.31*bead);
	ALBEDO = sheen*mix(jacket,steel,boot);
}
