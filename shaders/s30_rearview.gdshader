shader_type spatial;
render_mode unshaded,fog_disabled;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/dock_probes.gdshaderinc"
uniform vec4 enamel : source_color = vec4(0.06,0.12,0.22,1.0);
uniform sampler2D flanks : repeat_disable,filter_linear_mipmap;
uniform sampler2D rear : filter_linear,repeat_disable;
uniform sampler2D left_side : filter_linear,repeat_disable;
uniform sampler2D right_side : filter_linear,repeat_disable;
uniform vec4 centre_gate;
uniform vec3 rear_eye;
uniform vec2 near_views;
uniform vec3 left_bake_eye;
uniform vec3 right_bake_eye;
uniform vec2 left_chief;
uniform vec2 right_chief;
uniform float color_rows;
uniform vec4 left_gate;
uniform vec4 right_gate;
uniform sampler2D beads : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float film;
varying vec3 p;
varying vec3 silver_normal;
varying flat vec3 seat;

void vertex() {
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	p = VERTEX;
	silver_normal = NORMAL;
	seat = transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
}

vec2 rear_uv(vec2 slope) {
	return 0.5+(slope-centre_gate.xy)*centre_gate.zw*vec2(1.0,-1.0);
}
vec3 world_color(vec2 uv) { return texture(rear,vec2(uv.x,uv.y*color_rows)).rgb; }
float inverse_distance(vec2 uv) {
	vec2 pixel = vec2(clamp(uv.x,0.001,0.999),color_rows+(1.0-color_rows)*clamp(uv.y,0.006,0.994));
	vec3 code = texelFetch(rear,ivec2(pixel*vec2(textureSize(rear,0))),0).rgb;
	vec3 digits = round(clamp((code-0.18)/0.70,vec3(0.0),vec3(1.0))*15.0);
	float packed = dot(digits,vec3(256.0,16.0,1.0));
	return packed>0.5 ? exp2(-mix(log2(2.24),log2(318.0),(packed-1.0)/4094.0)) : 0.0;
}

vec2 lookup_flank(vec2 slope, vec2 chief, float side) {
	vec2 uv = clamp(0.5+(slope-chief)*vec2(1.0,-1.0)/0.70,vec2(0.001),vec2(0.999));
	return 0.5*(uv+vec2(step(0.0,side),0.0));
}
vec3 oct_normal(vec2 rg) {
	vec2 xy = rg*2.0-1.0;
	vec3 norm = vec3(xy,1.0-abs(xy.x)-abs(xy.y));
	norm.xy += mix(vec2(max(0.0,-norm.z)),vec2(-max(0.0,-norm.z)),step(vec2(0.0),norm.xy));
	return normalize(norm);
}
vec3 body_return(vec3 scene,vec3 ray,vec2 slope,vec3 origin,vec2 chief,float side,mat3 shell) {
	// Project the actual ray from the convex glass into the fixed body-space range map.
	vec3 delta = p-origin;
	vec2 parallax = vec2(-delta.x,delta.y)-slope*delta.z;
	vec2 uv = lookup_flank(slope,chief,side);
	for (int k=0;k<2;k++) {
		vec4 surface = texture(flanks,uv);
		uv = lookup_flank(slope+parallax*surface.b*4.0/max(surface.a,0.01),chief,side);
	}
	vec4 surface = texture(flanks,uv);
	if (surface.a<0.005) { return scene; }
	vec3 n = normalize(shell*oct_normal(surface.rg/max(surface.a,0.01)));
	vec3 view = normalize(shell*(-ray));
	vec3 shine = reflect(-view,n);
	vec4 finish = texture(flanks,uv+vec2(0.0,0.5))/max(surface.a,0.01);
	float kind = round(finish.a*5.0);
	float station = dot(world_position.xz-portal.xz,road_forward);
	float cover = dock_enclosure(station,tunnel_length);
	float facing = max(dot(n,view),0.0);
	float k = pow(1.0-facing,5.0);
	float lod = kind==2.0 ? 1.4 : 2.2;
	vec3 reflection = vec3(0.0);
	if (cover<1.0) { reflection = (1.0-cover)*dock_probe(shine,station,lod).rgb; }
	if (cover>0.0) { reflection += cover*(vault_reflection(shine,station)+ceiling_reflection(shine,station,0.05)); }
	float sky = clamp(n.y*0.52+0.54,0.0,1.0);
	vec3 pigment = kind==1.0 ? enamel.rgb : finish.rgb;
	vec3 paint = pigment*mix(vec3(0.13,0.16,0.19)+0.13*sky,vec3(0.15)+0.20*sky*dock_lamp_color(station),cover);
	if (kind==2.0) { paint=vec3(0.020,0.031,0.039); }
	float fresnel = kind==3.0 ? 0.66 : (kind==4.0 ? 0.045 : 0.12)+k*0.72;
	return mix(scene,paint+fresnel*reflection,surface.a);
}

void fragment() {
	bool wing = p.z<-0.6;
	// Reconstruct the convex silvering analytically. The triangulated
	// normal fan would kink the reflected lane marks near the edge.
	vec3 mirror_n = normalize(silver_normal);
	if (wing) {
		float side = sign(p.x);
		vec3 axis = normalize(vec3(side>0.0?-0.076:0.302,0.105,1.0));
		vec3 d = p-vec3(side*0.718,0.838,-0.950);
		mirror_n = normalize(axis+1.44*(d-axis*dot(d,axis)));
	}
	vec3 ray = reflect(normalize(p-seat),mirror_n);
	vec2 slope = vec2(-ray.x,ray.y)/max(ray.z,0.10);
	vec2 uv = rear_uv(slope);
	vec2 local_uv = vec2(0.0);
	float weight = wing ? (p.x<0.0 ? near_views.x : near_views.y) : 0.0;
	if (wing) {
		vec3 relative = p-rear_eye;
		vec2 parallax = vec2(-relative.x,relative.y)-slope*relative.z;
		for (int k=0;k<3;k++) {
			uv = rear_uv(slope+parallax*inverse_distance(uv));
		}
		vec4 gate = p.x<0.0 ? left_gate : right_gate;
		local_uv = 0.5+(slope-gate.xy)*gate.zw*vec2(1.0,-1.0);
	}
	vec2 blur = fwidth(uv)*0.26;
	vec3 reflected = 0.5*(world_color(uv-blur)+world_color(uv+blur));
	// The cabin mirror looks through the sloping heated hatch. Keep the
	// beads and fine copper wires on that glass, slightly out of focus.
	vec3 at = p+ray*((1.674-0.49*p.z-p.y)/max(0.06,ray.y+0.49*ray.z));
	vec2 pane = wing ? p.xy : vec2(at.x,-1.11*at.z);
	vec3 drop = texture(beads,pane/0.32).rgb;
	vec2 deflection = (drop.rg-0.5)*vec2(0.060,0.170);
	vec3 lens = world_color(uv+deflection);
	reflected = mix(reflected,lens*0.92,min(0.48,drop.b*film));
	if (weight>0.0) {
		vec4 exact = p.x<0.0 ? texture(left_side,local_uv) : texture(right_side,local_uv);
		vec4 wet = p.x<0.0 ? texture(left_side,local_uv+deflection) : texture(right_side,local_uv+deflection);
		vec4 local = mix(exact,wet*vec4(vec3(0.92),1.0),min(0.48,drop.b*film));
		reflected = mix(reflected,local.rgb+reflected*(1.0-local.a),weight);
	}
	if (wing) {
		vec3 baked_eye = p.x<0.0 ? left_bake_eye : right_bake_eye;
		vec2 chief = p.x<0.0 ? left_chief : right_chief;
		reflected = body_return(reflected,ray,slope,baked_eye,chief,sign(p.x),mat3(MODEL_MATRIX));
	}
	if (!wing) {
		float spread = max(fwidth(at.x),0.0031);
		float pitch = abs(fract(at.x/0.092+0.5)-0.5)*0.092;
		float wire = (1.0-smoothstep(0.0,spread,pitch))*0.00084/spread;
		reflected = mix(reflected,port_swatch(vec3(0.15,0.087,0.052)),wire);
		// Rear pillar and roof lining cut off the extreme rays.
		float gap = min(0.506-abs(at.x),at.z-0.891);
		float glass = smoothstep(-0.014,0.009,gap);
		reflected = mix(port_swatch(vec3(0.032,0.036,0.039))+0.064*reflected,reflected,glass);
	}
	ALBEDO = reflected*(wing?vec3(0.87,0.90,0.89):vec3(0.74,0.79,0.79))+port_swatch(vec3(0.011,0.014,0.014));
}
