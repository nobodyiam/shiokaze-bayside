shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float clock_s;
uniform sampler2D turbulence : repeat_enable,filter_linear_mipmap;
uniform sampler2D axle_samples : repeat_disable,filter_nearest;
#include "res://shaders/water_lighting.gdshaderinc"
varying float density;
varying vec2 curl;
varying vec3 illumination;
varying flat float packet;

void vertex() {
	bool front = INSTANCE_CUSTOM.g>0.5;
	ivec2 cell = ivec2(INSTANCE_ID/2,5*int(INSTANCE_CUSTOM.r));
	vec4 state = texelFetch(axle_samples,cell,0);
	if (!front && UV.y>0.5 && clock_s-state.x<0.46) {
		int prev = int(state.w);
		vec4 older = texelFetch(axle_samples,ivec2(prev,cell.y),0);
		// On wrap, the oldest strip's neighbour may already have been replaced.
		if (older.x<=state.x) {
			cell.x = prev;
			state = older;
		}
	}
	vec4 contact = texelFetch(axle_samples,cell+ivec2(0,1),0);
	vec4 axle = texelFetch(axle_samples,cell+ivec2(0,2),0);
	vec3 bed = texelFetch(axle_samples,cell+ivec2(0,3),0).xyz;
	float speed = state.y;
	float age = clamp(clock_s-state.x,-0.04,0.52);
	vec2 road = vec2(contact[INSTANCE_ID%2],contact.z);
	vec4 liquid = texelFetch(axle_samples,cell+ivec2(0,4),0);
	float depth_mm = liquid[INSTANCE_ID%2];
	float pool = smoothstep(0.35,6.0,depth_mm);
	float u = UV.x;
	float slice = VERTEX.z;
	float offset = road.x-0.5*(contact.x+contact.y);
	float side = sign(offset);
	vec3 outward = vec3(axle.z,0,axle.w)*side;
	vec3 back = vec3(-axle.w,0,axle.z);
	packet = front ? 1.0 : 0.0;
	if (front) {
		// Finite packets with stratified release times travel out from the
		// leading tread under gravity and air drag. Small drops follow
		// the entrained air and spread earlier than the heavier fragments.
		vec4 seed = fract(COLOR+float(cell.x)*vec4(0.618,0.379,0.731,0.459));
		vec2 sub = fract(UV2+float(cell.x)*vec2(0.736,0.427));
		float t = clock_s-state.x+sub.x/60.0;
		float tau = mix(0.10,0.24,seed.w);
		float flight = tau*(1.0-exp(-max(t,0.0)/tau));
		float jet = min(speed,85.0)*sqrt(pool);
		float sideways = jet*(0.055+0.27*seed.x);
		float up = jet*(0.035+0.16*seed.y)*(1.12-0.40*seed.x);
		float launch = speed*(0.40+0.53*seed.z);
		float spread = 0.02+0.12*sub.y+sideways*flight;
		float trail = -0.13+speed*sub.x/60.0-launch*flight;
		vec3 eject = outward*cos(liquid.z)-side*back*sin(liquid.z);
		vec3 point = vec3(axle.x,0,axle.y)+outward*abs(offset)+back*trail+eject*spread;
		float ground = bed[INSTANCE_ID%2]+side*spread*(bed.y-bed.x)/max(0.1,contact.y-contact.x)+bed.z*trail;
		float height = 0.032+up*flight-9.81*tau*(t-flight);
		point.y = ground+height;
		vec3 world = (MODEL_MATRIX*vec4(point,1)).xyz;
		// Sub-pixel drops keep their projected coverage as the camera recedes.
		float fine = step(0.62,seed.w);
		float radius = mix(0.060+0.29*flight+0.061*sub.y,0.0035+0.010*seed.x,fine);
		float pixel = max(0.001,length(world-CAMERA_POSITION_WORLD)*0.00048);
		float width = max(pixel,radius);
		vec3 velocity = eject*sideways-back*launch+vec3(0,up,0);
		velocity *= exp(-max(t,0.0)/tau);
		velocity.y -= 9.81*flight;
		vec2 smear = (VIEW_MATRIX*vec4(velocity+back*speed,0)).xy;
		vec2 axis_view = normalize(smear+vec2(0.0001,0.0001));
		vec2 perp = vec2(-axis_view.y,axis_view.x);
		vec2 uv = UV*2.0-1.0;
		float streak = min(0.105,length(smear)/260.0);
		vec2 facing = uv.x*width*perp+uv.y*(width+streak)*axis_view;
		VERTEX = point+mat3(INV_VIEW_MATRIX)*vec3(facing,0.0);
		density = pool*min(1.0,radius/pixel)*smoothstep(0.0,0.018,t)*(1.0-smoothstep(0.18,0.43,t))
			*smoothstep(-0.02,0.046,height)*smoothstep(6.0,31.0,speed)*mix(0.55,0.84,fine);
		curl = 7.0*seed.xy+UV*(0.16+0.40*seed.z)+vec2(0,0.38*t);
		illumination = vec3(0.0);
		if (density>0.0005) {
			illumination = water_light(world,normalize(world-CAMERA_POSITION_WORLD))*(1.0+fine*0.68);
		} else {
			VERTEX = point;
		}
	} else {
		float eddy = sin(road.y*0.71+slice+2.4*side)*0.08+sin(road.y*0.26-1.3*side)*0.12;

		float flight = 1.0-exp(-max(age,0.0)*(8.0+speed*0.12));
		float spread = flight*(0.88+0.46*pool)*(1.0+eddy)*smoothstep(4.0,38.0,speed);
		vec3 point = vec3(axle.x,bed[INSTANCE_ID%2]+0.045,axle.y)+outward*abs(offset)+back*(0.13-speed*0.018*flight);
		// Sample a flattened elliptical cloud on three intersecting diameters.
		// Its crest now falls at the soft end of a slice even in a wheel-level
		// view. The horizontal fan travels further outside the wheel track.
		float sweep = 2.0*u-1.0;
		vec2 axis = slice==0.0 ? vec2(1.04,0.02) : vec2(slice==1.0 ? 0.62 : -0.62,0.36);
		float centre = slice==0.0 ? 0.53 : (slice==1.0 ? 0.05 : 0.22);
		float radius = sweep*0.13*sign(axis.x) + spread*(centre+axis.x*sweep);
		float rise = spread*((slice==0.0 ? 0.10 : 0.22)+axis.y*sweep);
		point += outward*radius;
		float ground = bed[INSTANCE_ID%2]+side*radius*(bed.y-bed.x)/max(0.1,contact.y-contact.x)+bed.z*(0.13-speed*0.018*flight);
		point.y = ground+0.045+rise-2.7*age*age;
		VERTEX = point;
		vec4 world = MODEL_MATRIX*vec4(point,1.0);
		density = (0.055+0.18*pool)*state.z*smoothstep(6.0,38.0,speed);
		density *= smoothstep(0.0,0.013,age)*(1.0-smoothstep(0.032,0.46,age))*smoothstep(-0.05,0.09,point.y-ground);
		vec3 eye = normalize(CAMERA_POSITION_WORLD-world.xyz);
		vec3 normal = normalize(outward*axis.y-vec3(0,axis.x,0));
		density *= mix(0.20,1.35,smoothstep(0.04,0.36,abs(dot(eye,mat3(MODEL_MATRIX)*normal))));
		curl = vec2(radius+slice*7.59+side*2.41-clock_s*0.74,speed*age-clock_s*5.56);

		illumination = water_light(world.xyz,-eye);
		float tail = max(0.0,speed*age-0.88);
		illumination += vec3(1.0,0.065,0.035)*contact.w/(1.4+0.85*tail*tail);
	}
}

void fragment() {
	vec2 flow = texture(turbulence,curl*vec2(0.074,0.032)).rg;
	vec2 fine = texture(turbulence,curl*vec2(0.25,0.127)+flow*0.035).rg;
	float specks = texture(turbulence,curl*vec2(2.15,0.56)+flow*0.22).r;
	float dust = smoothstep(0.23,0.81,dot(vec2(flow.x,fine.y),vec2(0.61,0.39)));
	float drops = smoothstep(0.70,0.91,specks);
	float edge = UV.x*(1.0-UV.x)*4.0;
	ALBEDO = illumination*(0.93+0.20*drops);
	ALPHA = density*edge*edge*(0.23+dust*(0.46+0.79*specks+1.48*drops));
	if (packet>0.5) {
		vec2 disc = 2.0*UV-1.0;
		float kernel = max(0.0,1.0-dot(disc,disc));
		float billow = texture(turbulence,curl).g;
		ALPHA = density*kernel*kernel*(0.31+1.15*billow);
	}
}
