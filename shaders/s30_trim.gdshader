shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/dock_probes.gdshaderinc"
#include "res://shaders/following_beam.gdshaderinc"
uniform int finish : hint_enum("Brightwork", "Lamp", "Plate");
uniform float filament;
global uniform float port_detail;
varying vec3 local;
void vertex() {
	local = VERTEX;
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

float ribs(float cycles) {
	return cos(TAU*cycles)*(1.0-smoothstep(0.18,0.63,fwidth(cycles)));
}

void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 eye = normalize(CAMERA_POSITION_WORLD-world_position);
	if (finish==2) {
		// The lamp hood is 30 mm proud of the plate, with two small bulbs.
		vec2 a = vec2(abs(local.x)-0.047,0.578-local.y);
		float light = smoothstep(0.020,0.034,a.y)*0.0048/(0.0028+dot(a,a));
		ALBEDO = vec3(0.56,0.57,0.54);
		EMISSION = local.z>0.0 ? vec3(0.76,0.59,0.39)*light : vec3(0.0);
		ROUGHNESS = 0.54;
	} else {
		float s = dot(world_position.xz-portal.xz,road_forward);
		float cover = dock_enclosure(s,tunnel_length);
		vec3 ray = reflect(-eye,n);
		// A bumper rolls through half the panorama in a few pixels.
		// Choose a wider footprint there than on the faces of flat trim.
		float lod = clamp(log2(max(1.0,length(fwidth(ray))*136.0)),1.3,5.6);
		vec3 env = vec3(0.0);
		if (cover<1.0 && tunnel_length>0.0) {
			env = dock_probe(ray,s,lod).rgb*(1.0-cover);
		}
		if (cover>0.0 && tunnel_length>0.0) {
			env += cover*vault_reflection(ray,s)+ceiling_reflection(ray,s,0.052);
		}
		if (finish==0) {
			ALBEDO = vec3(0.42,0.43,0.44);
			METALLIC = 0.95;
			ROUGHNESS = 0.23;
			EMISSION = env*0.88;
			if (local.y>0.78) {
				// The fine window reveal subtends about one pixel in the
				// chase view. Average its highlights over the round section.
				float unresolved = smoothstep(0.0008,0.0048,length(fwidth(local)));
				ROUGHNESS += 0.22*unresolved;
				METALLIC -= 0.16*unresolved;
				EMISSION = mix(EMISSION,0.044+env*0.67/(1.0+env*0.72),unresolved);
			}
			if (abs(local.x)<0.15 && local.z>2.04 && local.y>0.60) {
				// The satin cast script scatters much more than plated steel.
				ALBEDO = vec3(0.83,0.85,0.87);
				METALLIC = 0.41;
				ROUGHNESS = 0.32;
			}
		} else if (local.z<1.80) {
			// The front indicators and side markers use the amber moulding too.
			float flute = 1.0+0.28*ribs(local.y/0.0082)+0.16*ribs(local.x/0.006);
			vec2 signal = vec2(abs(local.x)-0.60,local.y-0.271);
			float bulb = exp(-dot(signal,signal)/0.00052);
			float rim = smoothstep(0.012,0.021,abs(signal.y));
			ALBEDO = vec3(0.39,0.148,0.026)*flute*(1.0-0.31*rim);
			ROUGHNESS = 0.22;
			EMISSION = 0.095*env+vec3(0.54,0.238,0.046)*flute*(0.15+0.57*bulb);
		} else {
			float x = abs(local.x);
			bool red = local.y>0.573;
			bool clear = !red && abs(x-0.342)<0.044 && abs(local.y-0.533)<0.032;
			vec2 p = vec2(x-0.46,local.y-(red ? 0.626 : 0.533));
			// Refracted sight line to the silver bowls behind the fixed flutes.
			vec3 through = transpose(mat3(MODEL_MATRIX))*refract(-eye,n,0.67);
			vec2 q = p+0.023*vec2(sign(local.x)*through.x,through.y);
			q.x -= red ? (q.x<0.0 ? -0.095 : 0.095) : (clear ? -0.118 : 0.055);
			vec2 lens = q/vec2(red ? 0.102 : (clear ? 0.043 : 0.134),red ? 0.052 : 0.038);
			float radius = length(lens);
			float flute = 1.0+0.18*ribs(p.y/0.013)+0.14*ribs(p.y/0.0043)+0.15*ribs(p.x/0.0062);
			float ring = 1.0+0.14*ribs(radius*4.0);
			float bowl = (1.0-smoothstep(0.78,1.20,radius))*ring;
			float edge = exp(-56.0*(radius-0.79)*(radius-0.79));
			vec3 tint = red ? vec3(0.32,0.021,0.027) : (clear ? vec3(0.48,0.52,0.54) : vec3(0.61,0.235,0.032));
			ALBEDO = tint*flute*(0.39+0.28*bowl+0.20*edge);
			ROUGHNESS = 0.255;
			SPECULAR = 0.35;
			float fresnel = 0.07+0.40*pow(1.0-clamp(dot(n,eye),0.0,1.0),5.0);
			EMISSION = min(env,vec3(1.5))*fresnel;
			if (red) {
				vec2 socket = q/vec2(0.036,0.023);
				float bulb = exp(-dot(socket,socket));
				float light = (0.23+0.29*bowl+0.13*edge+0.62*bulb)*flute;
				light *= (0.65+0.96*filament)*(0.65+0.35*max(0.0,dot(n,eye)));
				EMISSION += light*vec3(0.93,0.017,0.040)+vec3(0.48,0.26,0.10)*bulb*filament;
			}
		}
	}
	if (finish==0) {
		AO = 1.0-0.50*UV2.x*port_detail;
		EMISSION *= 1.0-0.24*UV2.x*port_detail;
	}
	if (fleet_size>0 && local.z>1.83) {
		float polished = finish==0 ? 0.92 : (finish==1 ? 0.24 : 0.037);
		EMISSION += following_beam(world_position,n,eye,ALBEDO*(finish==0 ? 0.18 : 0.67),polished);
	}
}
