shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never,shadows_disabled,fog_disabled;
#include "res://shaders/water_lighting.gdshaderinc"
#include "res://shaders/fleet_visibility.gdshaderinc"
#include "res://shaders/cabin_air.gdshaderinc"
#include "res://shaders/near_spray.gdshaderinc"
uniform bool near_grid;
varying flat float slice_depth;
uniform sampler2D trajectory : filter_linear,repeat_disable;
uniform sampler2D release_points : repeat_disable,filter_nearest;
uniform sampler2D depth_map : hint_depth_texture,repeat_disable,filter_nearest;
uniform sampler3D billows : repeat_enable,filter_linear;
uniform vec2 wind_mps;
uniform float lifetime;
uniform float clock_s;
uniform int driver_slot;
uniform vec4 fleet_tail[17];
varying flat vec3 centre;
varying flat vec3 radii;
varying flat vec2 across;
varying flat vec3 incident;
varying flat vec4 air; // extinction per metre, release age, lateral road station, longitudinal road station

vec3 moving_light(vec3 p, vec3 sight, float lateral) {
	vec3 light = vec3(0);
	for (int i=0;i<fleet_size;i++) {
		vec4 frame = fleet_frame[i];
		vec2 rel = p.xz-frame.xy;
		if (dot(rel,rel)>42.0*42.0) { continue; }
		vec2 back = vec2(-frame.w,frame.z);
		vec2 at = vec2(dot(rel,frame.zw),dot(rel,back));
		vec4 front = fleet_optics[i];
		vec4 tail = fleet_tail[i];
		bool head = at.y<0.0;
		if (head && i==driver_slot) { continue; }
		float reach = abs(at.y)-(head || tail.z==0.0 ? front.x : tail.z);
		if (reach<0.05 || abs(at.x)>1.2*reach+1.6) { continue; }
		float span = head ? front.y : (tail.z>0.0 ? tail.x : front.y);
		float height = head ? front.z : (tail.z>0.0 ? tail.y : 0.71);
		vec2 side = at.x-vec2(span,-span);
		vec2 attenuation = 1.0/(0.7+side*side+reach*reach);
		float axial = dot(sight.xz, head ? -back : back);
		if (head) {
			vec2 sx = side/reach;
			vec2 cutoff = -0.011+clamp((-sx-0.01)*0.26,vec2(0),vec2(0.046));
			float sy = (p.y-height)/reach;
			vec2 cone = (1.0-smoothstep(cutoff-0.025,cutoff+0.025,vec2(sy)))
				*(1.0-smoothstep(vec2(0.48),vec2(0.82),abs(sx)));
			cone *= fleet_clearance(i,p.xz,lateral,at,reach,span,0);
			light += vec3(1.0,0.86,0.68)*min(3.0,dot(cone,attenuation)*24.0)
				*(0.39+0.93*pow(max(0.0,axial),4.0));
		} else {
			float red = (0.25+3.4*front.w)*dot(attenuation,vec2(1));
			light += vec3(1.0,0.044,0.018)*min(1.9,red)*(0.40+0.60*max(axial,0.0));
		}
	}
	return light;
}

varying float road_height;

void vertex() {
	ivec2 cell = ivec2(INSTANCE_ID/2,5*int(INSTANCE_CUSTOM.r));
	vec4 axle = texelFetch(release_points,cell,0);
	vec4 sample_info = texelFetch(release_points,cell+ivec2(0,1),0);
	vec4 road = texelFetch(release_points,cell+ivec2(0,2),0);
	float age = clock_s-sample_info.x;
	float speed = sample_info.y;
	float side = INSTANCE_ID%2==0 ? -1.0 : 1.0;
	across = axle.zw;
	vec2 back = vec2(-across.y,across.x);
	vec2 contact = vec2(road.x+side*sample_info.w,road.y);
	vec4 ground = texelFetch(release_points,cell+ivec2(0,3),0);
	float pool = smoothstep(0.35,6.0,ground[2+INSTANCE_ID%2]);
	float t = clamp(age,0.0,lifetime);
	float stage = (0.5+(float(textureSize(trajectory,0).x)-1.0)*t/lifetime)/float(textureSize(trajectory,0).x);
	vec4 flight = textureLod(trajectory,vec2(stage,1.0/6.0),0.0);
	vec4 loft = textureLod(trajectory,vec2(stage,0.5),0.0);
	vec4 spread = textureLod(trajectory,vec2(stage,5.0/6.0),0.0);
	// The tall rear face entrains fine water into the low-pressure base wake.
	float base_lift = texelFetch(release_points,cell+ivec2(0,4),0).x*spread.w*smoothstep(12.0,40.0,speed);
	vec2 expansion = vec2(1.0)+vec2(0.22,0.31)*base_lift;
	float fast = smoothstep(12.0,59.0,speed);
	float gauge = clamp(sample_info.w/0.745,0.84,1.40);
	vec2 xz = axle.xy + across*side*(sample_info.w+flight.z*gauge-0.34*base_lift)
		+ back*(0.25-speed*flight.y) + wind_mps*(flight.x*road.w);
	road_height = ground[INSTANCE_ID%2];
	centre = vec3(xz.x,road_height+gauge*(loft.x+fast*loft.y)+0.60*base_lift,xz.y);
	radii = vec3(spread.x*gauge*expansion.x,gauge*(loft.z+fast*loft.w)*expansion.y,spread.y*speed*road.z+spread.z);
	float pickup = sample_info.z*fast*(0.20+0.52*pool);
	air = vec4(pickup*flight.w/(expansion.x*expansion.y),age,contact.x+dot(xz-axle.xy-across*side*sample_info.w,across),contact.y-dot(xz-axle.xy,back));

	// Project a conservative view-space bound directly. A single quad
	// covers the ellipsoid, including the case where the eye is inside.
	vec3 c = (VIEW_MATRIX*vec4(centre,1)).xyz;
	mat3 axes = mat3(VIEW_MATRIX)*mat3(vec3(across.x,0,across.y)*radii.x,
		vec3(0,radii.y,0),vec3(back.x,0,back.y)*radii.z);
	vec3 extent = sqrt(axes[0]*axes[0]+axes[1]*axes[1]+axes[2]*axes[2]);
	float far_z = -c.z+extent.z;
	bool baking = CAMERA_VISIBLE_LAYERS==SPRAY_LAYER;
	float nearby = 1.0-smoothstep(SPRAY_DEPTH-3.0,SPRAY_DEPTH,far_z);
	slice_depth = baking ? spray_slice(UV2.x) : 0.0;
	if (baking) { air.x *= nearby; }
	else if (near_grid && (CAMERA_VISIBLE_LAYERS & 16u)!=0u) { air.x *= 1.0-nearby; }
	incident = vec3(0);
	if (air.x<0.0001 || far_z<0.04 || (baking && slice_depth<-c.z-extent.z)) {
		POSITION = vec4(-3,-3,-3,1);
	} else {
		vec3 view_dir = normalize(CAMERA_POSITION_WORLD-centre);
		incident = 0.64*water_light(centre,-view_dir)+moving_light(centre,view_dir,air.z);
		float near_z = max(0.035,-c.z-extent.z);
		vec2 lo,hi;
		if (-c.z>extent.z+0.035) {
			// Exact angular tangents of the oriented ellipsoid. Tight bounds
			// matter most when the chase camera skims the side of a plume.
			float denom = c.z*c.z-extent.z*extent.z;
			vec2 cov = axes[0].xy*axes[0].z+axes[1].xy*axes[1].z+axes[2].xy*axes[2].z;
			vec2 mid = -c.z*c.xy+cov;
			vec2 half_angle = sqrt(max(vec2(0),mid*mid-denom*(c.xy*c.xy-extent.xy*extent.xy)));
			lo = (mid-half_angle)/denom;
			hi = (mid+half_angle)/denom;
		} else {
			lo = min((c.xy-extent.xy)/near_z,(c.xy-extent.xy)/far_z);
			hi = max((c.xy+extent.xy)/near_z,(c.xy+extent.xy)/far_z);
		}
		vec2 scale = vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1]);
		vec2 a = lo*scale-PROJECTION_MATRIX[2].xy;
		vec2 b = hi*scale-PROJECTION_MATRIX[2].xy;
		vec2 lower = max(vec2(-1),min(a,b));
		vec2 upper = min(vec2(1),max(a,b));
		vec4 depth = PROJECTION_MATRIX*vec4(0,0,-near_z,1);
		vec2 xy = mix(lower,max(lower,upper),0.5+0.5*VERTEX.xy);
		if (baking) {
			float tiles = float(SPRAY_TILES);
			vec2 cell = vec2(mod(UV2.x,tiles),floor(UV2.x/tiles));
			xy = (xy+1.0+2.0*cell)/tiles-1.0;
		}
		POSITION = vec4(xy,min(1.0,depth.z/depth.w),1.0);
	}
}

// Integral of the smooth radial extinction profile (1 - s²)².
float mass(float s) {
	float q = s*s;
	return s*(1.0+q*(-0.6666667+0.20*q));
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	bool baking = CAMERA_VISIBLE_LAYERS==SPRAY_LAYER;
	vec2 ray_uv = baking ? fract(SCREEN_UV*float(SPRAY_TILES)) : SCREEN_UV;
	float raw = baking ? 0.0 : textureLod(depth_map,SCREEN_UV,0.0).r;
	vec3 ndc = vec3(ray_uv*2.0-1.0,raw);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z = 2.0*raw-1.0;
#endif
	vec4 q = INV_PROJECTION_MATRIX*vec4(ndc,1.0);
	vec3 ray = mat3(INV_VIEW_MATRIX)*normalize(q.xyz);
	float opaque = raw<0.0000001 ? 3000.0 : length(q.xyz)/max(q.w,0.00001);
	if (baking) { opaque = slice_depth*length(q.xyz)/max(0.00001,-q.z); }
	float glass = 0.0;
	if (seated_eye && (baking || (CAMERA_VISIBLE_LAYERS & 16u)!=0u)) {
		glass = glass_distance(ray_uv)*length(q.xyz)/max(0.00001,-q.z);
		if (opaque<=glass) { discard; }
	}
	vec2 back = vec2(-across.y,across.x);
	vec3 offset = eye-centre;
	vec3 ori = vec3(dot(offset.xz,across),offset.y,dot(offset.xz,back))/radii;
	vec3 dir = vec3(dot(ray.xz,across),ray.y,dot(ray.xz,back))/radii;
	float dd = dot(dir,dir);
	float near_t = -dot(ori,dir)/dd;
	vec3 closest = ori+near_t*dir;
	float disc = 1.0-dot(closest,closest);
	if (disc<=0.0) { discard; }
	float chord = sqrt(disc/dd);
	float start = max(glass,near_t-chord);
	float span = min(near_t+chord,opaque)-start;
	if (span<=0.0) { discard; }
	float s0 = clamp((start-near_t)/chord,-1.0,1.0);
	float s1 = clamp((start+span-near_t)/chord,-1.0,1.0);
	float amount = mass(s1)-mass(s0);
	float u0 = 1.0-s0*s0, u1 = 1.0-s1*s1;
	float mean = (u0*u0*u0-u1*u1*u1)/(6.0*max(amount,0.000001));
	vec3 at = eye+ray*(near_t+chord*clamp(mean,s0,s1));
	// Eddies stretch along the slipstream. Average along a long sightline
	// instead of projecting a single noise slice onto the rear of the car.
	vec2 rel = at.xz-centre.xz-wind_mps*clock_s;
	vec3 uv = vec3((air.z+dot(across,rel))*0.16,(at.y-0.26*clock_s)*0.20,
		(air.w-dot(back,rel))*0.039);
	vec3 stride = vec3(dot(across,ray.xz)*0.16,ray.y*0.20,-dot(back,ray.xz)*0.039)*span*0.18;
	float curl = 0.5*(texture(billows,uv-stride).r+texture(billows,uv+stride).r);
	float wisps = texture(billows,uv*2.7+vec3(0.10*curl)).r;
	float integral = max(0.0,amount)*disc*disc*chord*smoothstep(-0.02,0.16,at.y-road_height);
	integral *= 1.0-smoothstep(6.26,6.51,abs(air.z+dot(at.xz-centre.xz,across)));
	float texture_mass = 0.40+1.31*smoothstep(0.25,0.76,0.76*curl+0.24*wisps);
	integral *= mix(texture_mass,1.02,0.57*smoothstep(1.0,5.0,span));
	ALBEDO = baking ? incident*SPRAY_ENCODING : incident;
	ALPHA = 1.0-exp(-air.x*integral);
}
