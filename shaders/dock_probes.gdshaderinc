#include "res://shaders/portal_irradiance.gdshaderinc"
#include "res://shaders/dock_lamps.gdshaderinc"
#include "res://shaders/pylon_reflection.gdshaderinc"
#include "res://shaders/coastal_air.gdshaderinc"
uniform sampler2D sky_openings : filter_linear_mipmap,repeat_enable;
uniform vec3 portal;
uniform vec2 road_forward;
uniform float tunnel_length;
uniform float travel_m;
uniform sampler2D bend_face : filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2DArray port_maps : source_color,filter_linear_mipmap,repeat_enable;
#include "res://shaders/railway_reflection.gdshaderinc"
uniform vec3 approach_origin;
uniform vec3 exit_origin;
uniform vec3 bridge_origin;
uniform vec3 berth_origin;
varying vec3 world_position;
vec3 box_ray(vec3 ray, vec3 rel, vec3 extent) {
	vec3 p = clamp(rel,-extent*0.83,extent*0.83);
	vec3 t = (extent-sign(ray)*p)/max(abs(ray),vec3(0.001));
	return normalize(p + ray*min(t.x,min(t.y,t.z)));
}
vec2 panorama(vec3 ray, vec3 local_ray) {
	vec3 dir = normalize(mix(local_ray,ray,smoothstep(0.18,0.71,ray.y)));
	return vec2(atan(dir.x,-dir.z)/TAU+0.5,acos(clamp(dir.y,-1.0,1.0))/PI);
}
// The strip fixtures have two separate 4.1 m lenses on a 32 m pitch.
vec3 ceiling_reflection(vec3 ray, float s, float polish) {
	float h = (6.025-world_position.y)/max(ray.y,0.07);
	vec2 hit = world_position.xz+ray.xz*h-portal.xz;
	float hit_s = dot(hit,road_forward);
	float lateral = abs(dot(hit,vec2(-road_forward.y,road_forward.x)));
	float distance_to_row = dock_lamp_distance(hit_s);
	// Conserve the apparent energy of a 36 cm strip as the reflection
	// crosses a curved panel or moves during a frame.
	float blur = polish*h;
	float span = min(32.0,length(vec3(fwidth(hit_s),travel_m,blur)));
	float sigma = sqrt(0.023+span*span/12.0);
	float strip = exp(-0.5*distance_to_row*distance_to_row/(sigma*sigma))*0.15/sigma;
	strip *= smoothstep(0.08,0.18+blur,lateral)*(1.0-smoothstep(4.15,4.27+blur,lateral));
	float wash = exp(-distance_to_row*distance_to_row/12.0)*0.20;
	vec3 direct = dock_lamp_color(hit_s)*(strip*4.3+wash)*dock_enclosure(hit_s,tunnel_length);
	// Intersect the 45-degree shoulder lens, then integrate its cross
	// section over the reflected pixel and its gaps over the exposure.
	vec2 right = vec2(-road_forward.y,road_forward.x);
	float dx = dot(ray.xz,right);
	float x = dot(world_position.xz-portal.xz,right)*sign(dx);
	float path = (11.214-x-world_position.y)/max(0.075,abs(dx)+ray.y);
	float v = 1.4142*(x+abs(dx)*path-5.872);
	float along = s+path*dot(ray.xz,road_forward);
	float footprint = max(0.02,length(vec2(fwidth(v),polish*path)));
	float mask = clamp(0.5+(0.139-abs(v))/footprint,0.0,min(1.0,0.278/footprint));
	vec3 lamp = shoulder_color(along)*mask*shoulder_lens(along,travel_m+fwidth(along))*3.7;
	return (direct+lamp*dock_enclosure(along,tunnel_length))*smoothstep(0.08,0.29,ray.y)*dock_enclosure(s,tunnel_length);
}

// RGB from the nearest probes. A is the weight of nearby geometry.
vec4 dock_probe(vec3 ray, float s, float lod) {
	vec3 port = vec3(0.0);
	float opening = 0.0;
	bool entrance = s<tunnel_length*0.5;
	vec3 rel = world_position - (entrance ? bridge_origin : berth_origin);
	vec3 extent = entrance ? vec3(43.0,26.0,96.0) : vec3(80.0,34.0,112.0);
	float base_weight = 1.0-smoothstep(80.0,208.0,length(rel.xz));
	float distance_out = entrance ? -s : s-tunnel_length;
	float cut = 1.0-smoothstep(entrance ? 42.0 : 20.0, entrance ? 126.0 : 74.0, distance_out);
	if (cut<1.0) {
		vec2 uv = panorama(ray,box_ray(ray,rel*base_weight,extent));
		port = textureLod(port_maps,vec3(uv,entrance ? 0.0 : 1.0),lod).rgb;
		vec4 mask = textureLod(sky_openings,uv,lod);
		opening = entrance ? mask.r : mask.a;
	}
	if (cut>0.0 && distance_out>-9.0) {
		// Project against the two nearby retaining walls in road coordinates.
		vec3 back = -vec3(road_forward.x,0.0,road_forward.y);
		mat3 axes = mat3(vec3(back.z,0.0,-back.x),vec3(0.0,1.0,0.0),back);
		vec3 near_rel = world_position-(entrance ? approach_origin : exit_origin);
		vec3 local_ray = box_ray(transpose(axes)*ray,transpose(axes)*near_rel,vec3(8.7,6.7,36.0));
		vec2 near_uv = panorama(ray,axes*local_ray);
		vec3 wall = textureLod(port_maps,vec3(near_uv,entrance ? 2.0 : 3.0),lod).rgb;
		port = mix(port,wall,cut);
		vec4 mask = textureLod(sky_openings,near_uv,lod);
		opening = mix(opening,entrance ? mask.g : mask.b,cut);
	}
	vec4 nearby = vec4(port,mix(base_weight,1.0,cut));
	if (opening>0.001 && ray.y>0.0) {
		vec3 air = front_sample(world_position,ray,port_night);
		float blur = 0.0011*exp2(lod);
		vec3 source = port_sunny ? daylight_sky(ray,blur) : sky_source(port,ray,port_night,blur);
		vec3 sky = cloud_light(source,air,ray,port_night);
		sky = rain_curtain(sky,air,ray,port_night);
		nearby.rgb = mix(port,sky,opening);
		nearby.a = max(nearby.a,opening);
	}
	if (s < -72.0 && ray.y>0.0) {
		nearby = pylon_reflection(nearby,world_position,ray,travel_m,lod);
	} else if (s>tunnel_length+160.0) {
		nearby = railway_reflection(nearby,world_position,ray,lod,travel_m);
	}
	return nearby;
}

// Clockwise from the left sill, in tunnel metres (DockCutting.REVEAL).
const vec2 BORE_SECTION[10] = vec2[10](
	vec2(-7.08,0),vec2(-7.08,3.94),vec2(-6.82,4.76),vec2(-6.08,5.62),vec2(-4.95,6.26),
	vec2(4.95,6.26),vec2(6.08,5.62),vec2(6.82,4.76),vec2(7.08,3.94),vec2(7.08,0));

// Floor, ceiling and straight sides bound a box. Only a ray leaving
// through an upper corner can intersect one of the three bevels there.
vec2 bore_hit(vec2 p, vec2 dir) {
	float tx = abs(dir.x)>0.000001 ? ((dir.x>0.0 ? 7.08 : -7.08)-p.x)/dir.x : 1e12;
	float ty = abs(dir.y)>0.000001 ? ((dir.y>0.0 ? 6.26 : 0.0)-p.y)/dir.y : 1e12;
	float path = min(tx,ty);
	vec2 at = p+path*dir;
	vec2 hit = vec2(path,tx<ty ? (dir.x>0.0 ? 8.0 : 0.0) : (dir.y>0.0 ? 4.0 : 9.0));
	if (at.y>3.94 && abs(at.x)>4.95) {
		int start = at.x<0.0 ? 1 : 5;
		for (int j=0;j<3;j++) {
			int i = start+j;
			vec2 edge = BORE_SECTION[i+1]-BORE_SECTION[i];
			vec2 outward = vec2(-edge.y,edge.x);
			float facing = dot(dir,outward);
			if (facing>0.0) {
				float reach = dot(BORE_SECTION[i]-p,outward)/facing;
				if (reach<hit.x && reach>=0.0) { hit=vec2(reach,float(i)); }
			}
		}
	}
	return hit;
}

vec3 reflect_exit_board(vec3 room, vec2 p, vec2 dir, float s, float forward, float path) {
	// Intersect the front of the exit board, ahead of the car and
	// below the vault. Motion stretches the footprint up its face.
	float to_board = tunnel_length-186.183-s;
	if (to_board>0.0 && to_board<34.0 && forward>0.05 && to_board<path*forward) {
		vec2 rate = vec2(dir.x,-dir.y)/forward;
		vec2 off = vec2(p.x,5.26-p.y)+to_board*rate;
		vec2 smear = abs(rate)*travel_m;
		float board = girder_coverage(off.x,3.10,smear.x)*girder_coverage(off.y,0.525,smear.y);
		vec2 size_m = vec2(6.2,1.05);
		vec2 uv = off/size_m+0.5;
		vec2 v = dFdy(uv);
		vec2 delta = rate*travel_m/size_m;
		v += dot(v,delta)<0.0 ? -delta : delta;
		float lit = textureGrad(bend_face,uv,dFdx(uv),v).r;
		room = mix(room,vec3(1.0,0.59,0.11)*max(0.017,lit*6.4-0.21),board);
	}
	return room;
}

// Trace the tiled sides and the pavement. A grazing ray sees several
// fixtures within a pixel, so progressively average their alternating wash.
vec3 vault_reflection(vec3 ray, float s) {
	vec2 side = vec2(-road_forward.y,road_forward.x);
	float lateral = dot(ray.xz,side);
	// The paint may already see the port through the mouth while the car
	// is still under the roof. Intersect the extruded reveal before shading.
	vec2 p = vec2(dot(world_position.xz-portal.xz,side),world_position.y);
	vec2 dir = vec2(lateral,ray.y);
	vec2 hit = bore_hit(p,dir);
	float forward = dot(ray.xz,road_forward);
	float hit_s = s+forward*hit.x;
	if (hit_s<0.0 || hit_s>tunnel_length) {
		vec3 outside = dock_probe(ray,clamp(hit_s,0.0,tunnel_length),1.45).rgb;
		return reflect_exit_board(outside,p,dir,s,forward,hit.x);
	}
	float path = hit.x;
	float h = p.y;
	float height = h+path*ray.y;
	float d = dock_lamp_distance(hit_s);
	vec3 wash = dock_lamp_color(hit_s)*exp(-d*d/67.0);
	wash = mix(wash,vec3(0.36,0.37,0.38),smoothstep(3.0,19.0,fwidth(hit_s)));
	float wall = smoothstep(0.4,1.8,height)*(1.0-smoothstep(3.45,3.68,height));
	float x = p.x+path*lateral;
	float q = length(vec2(abs(x)-5.87,height-5.34));
	vec3 bounce = vec3(0.16,0.17,0.19)+0.52*wash+shoulder_color(hit_s)*0.5/(0.72+0.56*q);
	bounce += refuge_wash(x,hit_s);
	vec3 lining = mix(vec3(0.105),vec3(0.27),smoothstep(0.3,2.6,height));
	lining = mix(lining,vec3(0.61,0.59,0.53),wall);
	float tray = girder_coverage(abs(x)-3.52,0.17,0.024*path)*smoothstep(5.6,5.94,height);
	vec3 room = lining*bounce*(1.0-0.72*tray);
	if (min(hit_s,tunnel_length-hit_s)<96.0) {
		int face = int(hit.y);
		vec2 start = BORE_SECTION[face];
		vec2 edge = BORE_SECTION[(face+1)%10]-start;
		float at = dot(vec2(x,height)-start,edge)/dot(edge,edge);
		vec4 flux = portal_irradiance(hit_s,tunnel_length,hit.y,at);
		room = portal_diffuse(room,lining,flux.rgb+portal_direct*flux.a);
	}
	return reflect_exit_board(room,p,dir,s,forward,path);
}
