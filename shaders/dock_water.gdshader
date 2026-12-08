shader_type spatial;
render_mode unshaded;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/landfall_optics.gdshaderinc"
#include "res://shaders/sea_extinction.gdshaderinc"
varying vec3 world;
#include "res://shaders/ferry_water.gdshaderinc"
uniform vec4 quay_lights[10];
#include "res://shaders/port_sky_light.gdshaderinc"
#include "res://shaders/headland_water.gdshaderinc"
#include "res://shaders/span_water.gdshaderinc"
#include "res://shaders/inlet_water.gdshaderinc"
uniform sampler2D berth_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform mat4 world_to_ship;
uniform mat4 world_to_quay;
uniform vec4 reflection_planes[8];

// Project each reflected wave ray through the original hull and quay depths.
// Working in metres keeps the waterline attached to the hull through the turn.
vec4 waterfront(vec3 source, vec3 ray, out float path) {
	path = 0.0;
	vec3 ship_p = (world_to_ship*vec4(source,1.0)).xyz;
	vec3 ship_d = (world_to_ship*vec4(ray,0.0)).xyz;
	vec3 quay_p = (world_to_quay*vec4(source,1.0)).xyz;
	vec3 quay_d = (world_to_quay*vec4(ray,0.0)).xyz;
	vec4 result = vec4(0.0);
	for (int i=0;i<8;i++) {
		vec4 plane = reflection_planes[i];
		vec3 p = i<4 ? ship_p : quay_p;
		vec3 d = i<4 ? ship_d : quay_d;
		float t = (plane.x-p.z)/min(-0.001,d.z);
		vec2 hit = p.xy+t*d.xy;
		vec2 uv = vec2(0.5)+(hit-plane.yz)/vec2(plane.w,-plane.w*0.25);
		if (t>0.0 && d.z<-0.13 && all(greaterThan(uv,vec2(0.0))) && all(lessThan(uv,vec2(1.0)))) {
			// Limit the footprint at a ripple crest. Two empty margins in each
			// elevation keep the mip taps clear of the neighbouring tile.
			float lod = clamp(log2(max(t*0.003,1.0)),0.0,3.0);
			vec4 texel = textureLod(berth_atlas,vec2(uv.x,(float(i)+uv.y)/8.0),lod);
			float alpha = texel.a*(1.0-result.a)*smoothstep(0.13,0.42,-d.z);
			result += vec4(texel.rgb*alpha,alpha);
			path += t*alpha;
			if (result.a>0.99) { break; }
		}
	}
	path /= max(0.0001,result.a);
	return result;
}
// Compose translucent silhouettes from far to near. A reflected hull can
// cross either side of the main span as the player's bearing changes.
void far_first(inout vec4 a, inout float da, inout vec4 b, inout float db) {
	if (da<db) {
		vec4 surface = a; a = b; b = surface;
		float distance_m = da; da = db; db = distance_m;
	}
}
// Keep three nearest layers pending; the farthest one is ready to composite.
void insert_shore(inout vec3 background,inout vec4 span,inout float ds,inout vec4 shore,inout float dq,
		inout vec4 ferry,inout float df,vec4 land,float dl) {
	far_first(ferry,df,land,dl);
	far_first(shore,dq,ferry,df);
	far_first(span,ds,shore,dq);
	background=background*(1.0-span.a)+span.rgb;
	span=shore; ds=dq;
	shore=ferry; dq=df;
	ferry=land; df=dl;
}
// A finite rotating panel can only light facets inside its footprint.
float landfall_glint(vec3 at, vec3 eye_dir, vec3 normal, float footprint) {
	vec3 offset = west_light.xyz-at;
	float r2 = dot(offset,offset);
	if (west_light.w<0.5 || r2>800.0*800.0 || eye_dir.y<=0.0) { return 0.0; }
	float gain = optic_gain(optic_frame(-offset));
	if (gain<0.0002) { return 0.0; }
	vec3 light_dir = offset*inversesqrt(max(r2,1.0));
	vec3 half_dir = normalize(eye_dir+light_dir);
	float nv = max(0.001,dot(normal,eye_dir));
	float nl = max(0.0,dot(normal,light_dir));
	float nh = max(0.0,dot(normal,half_dir));
	float a = 0.035+0.035*smoothstep(0.8,14.0,footprint);
	float a2 = a*a;
	float den = (1.0-nh*nh)+nh*nh*a2;
	float distribution = a2/(3.14159*den*den);
	float masking = 0.5/(nl*sqrt(a2+(1.0-a2)*nv*nv)+nv*sqrt(a2+(1.0-a2)*nl*nl)+0.00001);
	float vh = clamp(dot(eye_dir,half_dir),0.0,1.0);
	float fresnel = 0.021+0.979*pow(1.0-vh,5.0);
	// The view path is composited by sea_mist. Only attenuate the leg from the lantern here.
	float transmit = exp(-port_front.z*path_depth(west_light.xyz,at));
	return 2100.0*gain*transmit*nl*distribution*masking*fresnel/max(r2,1.0);
}
// A travelling gravity wave contributes one gradient to both horizontal
// axes. Integrate its phase over the pixel before reflecting the skyline.
vec4 sea_wave(vec2 at, vec2 dx, vec2 dy, vec2 k, float steepness, float phase, float clock) {
	float k_len=length(k);
	vec2 aperture=vec2(dot(k,dx),dot(k,dy));
	float resolved=exp(-dot(aperture,aperture)/24.0);
	float angle=dot(at,k)-clock*sqrt(9.81*k_len)+phase;
	return vec4(steepness*resolved*cos(angle)*k/k_len,
		steepness*resolved*sin(angle),steepness*steepness*(1.0-resolved*resolved)*0.5);
}
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec3 view_dir = normalize(world - CAMERA_POSITION_WORLD);
	float distance_m = length(world.xz - CAMERA_POSITION_WORLD.xz);
	vec2 dx=dFdx(world.xz), dy=dFdy(world.xz);
	vec4 sea=sea_wave(world.xz,dx,dy,vec2(0.126,0.231),0.0105,0.2,TIME);
	sea+=sea_wave(world.xz,dx,dy,vec2(0.45,0.27),0.0085,2.4,TIME);
	sea+=sea_wave(world.xz,dx,dy,vec2(0.30,1.00),0.0090,4.7,TIME);
	sea+=sea_wave(world.xz,dx,dy,vec2(1.72,1.01),0.0065,1.2,TIME);
	sea+=sea_wave(world.xz,dx,dy,vec2(-1.10,3.70),0.0045,3.5,TIME);
	sea+=sea_wave(world.xz,dx,dy,vec2(5.70,5.40),0.0030,5.6,TIME);
	float wave=clamp(sea.z*38.0,-1.0,1.0);
	vec3 normal=normalize(vec3(-sea.x,1.0,-sea.y));
	vec2 wake = vec2(0.0);
	float ferry_range = distance(CAMERA_POSITION_WORLD.xz,ferry_pose.xy);
	float footprint = length(fwidth(world.xz));
	if (ferry_range<1100.0 && distance(world.xz,ferry_pose.xy)<200.0) {
		wake = ferry_wash(world.xz,wave,footprint);
		normal = normalize(normal+vec3(ferry_pose.z*wake.x*0.06,0.0,ferry_pose.w*wake.x*0.06));
	}
	vec3 ray = reflect(view_dir,normal);
	float span_distance;
	vec2 pixel = vec2(length(world-CAMERA_POSITION_WORLD),2.0/(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1])));
	vec4 span = bridge_waterfront(world,ray,pixel,after_dark,span_distance);
	// Subpixel facets scatter part of the coherent image into the surrounding sky.
	span *= 1.0/(1.0+1200.0*sea.w);
	ray.y = max(ray.y,0.005);
	vec3 reflected = port_swatch(bay_view(world,normalize(ray)));
	if (shower_clock.y>0.0) {
		vec3 reflected_ray = normalize(ray);
		vec4 rain = rain_column(world,reflected_ray,0.0,skyline_distance(world,reflected_ray),
			after_dark ? BAY_MOON : BAY_SUN,after_dark);
		reflected = rain.rgb+rain.a*reflected;
	}
	if (span.a>0.001) {
		// The engine integrates the air up to the water. Add only the
		// remaining optical path from the water to the reflected steel.
		vec3 fog = port_swatch(after_dark ? vec3(0.157,0.200,0.294) : vec3(0.271,0.341,0.435))*0.64;
		vec3 steel = mix(fog*span.a,span.rgb,exp(-0.00188*span_distance));
		if (shower_clock.y>0.0) {
			vec4 rain = rain_column(world,normalize(ray),0.0,span_distance,after_dark ? BAY_MOON : BAY_SUN,after_dark);
			steel = rain.rgb*span.a+rain.a*steel;
		}
		span.rgb = steel;
	}
	vec3 eye_local = (world_to_ship*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
	float quay_weight = 1.0-smoothstep(340.0,560.0,length(eye_local));
	float shore_path=0.0, ferry_path=0.0;
	vec4 shore=vec4(0.0), ferry=vec4(0.0);
	if (quay_weight>0.0) {
		shore = waterfront(world,ray,shore_path)*quay_weight;
	}
	if (ferry_range<1100.0) {
		ferry = passing_ferry(world,ray,ferry_path)*(1.0-smoothstep(820.0,1100.0,ferry_range));
	}
	far_first(span,span_distance,shore,shore_path);
	far_first(shore,shore_path,ferry,ferry_path);
	far_first(span,span_distance,shore,shore_path);
	// Insert the two rock faces at the optical distance of the first wave ray hit.
	vec3 cape_at = (world_to_cape*vec4(world,1.0)).xyz;
	float coast_foam = 0.0;
	if (dot(cape_at.xz,cape_at.xz)<1700.0*1700.0) {
		float cape_path;
		vec4 cape = headland_reflection(cape_at,ray,after_dark,cape_path);
		insert_shore(reflected,span,span_distance,shore,shore_path,ferry,ferry_path,cape,cape_path);
		coast_foam = shore_break(cape_at.xz,wave,footprint);
	}
	vec3 inlet_at=(world_to_inlet*vec4(world,1)).xyz;
	if (dot(inlet_at.xz,inlet_at.xz)<1400.0*1400.0) {
		float inlet_path;
		vec4 inlet=inlet_reflection(inlet_at,ray,after_dark,inlet_path);
		insert_shore(reflected,span,span_distance,shore,shore_path,ferry,ferry_path,inlet,inlet_path);
	}
	reflected = reflected*(1.0-span.a)+span.rgb;
	reflected = reflected*(1.0-shore.a)+shore.rgb;
	reflected = reflected*(1.0-ferry.a)+ferry.rgb;
	float incidence = max(dot(-view_dir,normal),0.0);
	float fresnel = 0.021+0.979*pow(1.0-incidence,5.0);
	vec3 deep = after_dark ? vec3(0.012,0.023,0.035) : vec3(0.037,0.078,0.093);
	vec3 water = mix(port_swatch(deep),reflected*vec3(0.74,0.80,0.84),0.20+0.66*fresnel);
	water += max(wave,0.0)*exp(-distance_m*0.032)*(after_dark?0.010:0.026);
	// The brightest facet reflects a luminaire across the water plane. Its
	// highlight moves with the eye and stretches toward it at grazing angles.
	vec2 offset = world.xz-CAMERA_POSITION_WORLD.xz;
	float eye_height = max(CAMERA_POSITION_WORLD.y-world.y,0.1);
	vec3 lights = SIGNAL_GREEN*landfall_glint(world,-view_dir,normal,footprint);
	for (int i=0; i<10; i++) {
		vec4 lamp = quay_lights[i];
		vec2 delta = lamp.xz-CAMERA_POSITION_WORLD.xz;
		float reach = max(length(delta),1.0);
		vec2 axis = delta/reach;
		float along = dot(offset,axis);
		float side = abs(dot(offset,vec2(-axis.y,axis.x)));
		float width = 0.5+0.016*max(along,0.0);
		if (along>0.0 && along<reach && side<3.0*width) {
			float slope = eye_height/max(along,1.0)-(lamp.y-world.y)/max(reach-along,1.0);
			float cusp = exp(-0.9*pow(side/width,2.0)-150.0*slope*slope);
			float facets = smoothstep(-0.5,0.64,wave)*0.78+0.07;
			vec3 tint = lamp.w>0.0 ? vec3(0.94,0.57,0.29) : vec3(0.63,0.74,0.84);
			lights += tint*cusp*facets*clamp(160.0/reach,0.18,1.0);
		}
	}
	vec3 foam = port_swatch(after_dark ? vec3(0.35,0.40,0.45) : vec3(0.68,0.73,0.73));
	ALBEDO = mix(water+lights,foam,clamp(max(wake.y,coast_foam),0.0,0.74));
}
