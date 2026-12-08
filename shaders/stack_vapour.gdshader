shader_type spatial;
render_mode unshaded,depth_draw_never,blend_mix,shadows_disabled;
global uniform bool port_night;
uniform sampler3D billows : repeat_enable,filter_linear;
varying vec3 at;
varying flat vec3 observer;
varying flat float phase;
const vec3 HALF = vec3(46.0,19.0,18.0);

void vertex() {
	at = VERTEX;
	observer = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
	phase = fract(MODEL_MATRIX[3].x*0.043);
}
void fragment() {
	// The near face is the entry into a volume tilted into the same wind
	// as the rain. Trace until the opposite face, in stack-local metres.
	vec3 ray = normalize(at-observer);
	vec3 leave = (HALF-sign(ray)*at)/max(abs(ray),vec3(0.0001));
	float stride = min(leave.x,min(leave.y,leave.z))/16.0;
	vec3 step_m = ray*stride;
	vec3 p = at+vec3(43.0,6.0,0.0)+step_m*0.5;
	float opacity = 0.0;
	vec3 scattered = vec3(0.0);
	vec3 low = port_night ? vec3(0.35,0.26,0.19) : vec3(0.47,0.44,0.54);
	vec3 high = port_night ? vec3(0.44,0.58,0.66) : vec3(1.0,0.86,0.70);
	for (int j=0;j<16;j++) {
		// A buoyant vertical jet levels off and entrains the surrounding air.
		float x = max(0.0,p.x);
		float jet = exp(-0.19*x);
		float centre = 12.3*(1.0-jet)-0.14*x;
		float radius = 1.35+0.32*sqrt(x)+0.136*x;
		vec2 crosswind = vec2((p.y-centre)/(1.0+1.5*jet),p.z)/radius;
		float r = dot(crosswind,crosswind);
		if (r<1.48 && p.x>0.0) {
			vec3 uv = vec3((p.x+centre-TIME*2.8)/46.0,phase+(p.y-centre)*0.031,p.z*0.032);
			float roll = texture(billows,uv).r;
			float vapour = max(0.0,0.10+1.22*roll-r);
			vapour *= smoothstep(0.0,1.35,x)*(1.0-smoothstep(21.0,83.0,x));
			float mass = (1.0-opacity)*(1.0-exp(-1.3*stride*vapour/radius));
			vec3 light = mix(low,high,clamp(0.58+0.52*crosswind.x+0.62*(roll-0.5),0.0,1.0));
			opacity += mass;
			scattered += light*mass;
		}
		p += step_m;
	}
	ALBEDO = scattered/max(opacity,0.001);
	ALPHA = opacity;
}
