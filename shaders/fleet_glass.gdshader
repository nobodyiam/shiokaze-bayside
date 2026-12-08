shader_type spatial;
render_mode depth_draw_never;
#include "res://shaders/fleet_coat.gdshaderinc"
uniform sampler2D drops : repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool coastal = false;
instance uniform int kind;
varying vec3 local;
void vertex() {
	local = VERTEX;
	world_position = (MODEL_MATRIX*vec4(local,1.0)).xyz;
}
void fragment() {
	bool side = int(UV.x)==3;
	bool rear = int(UV.x)==5;
	vec2 section = vec2((fract(UV.x)-0.125)/0.75,UV.y);
	vec2 edge = 0.5-abs(section-0.5);
	float lip = min(edge.x*(side && kind==1 ? 5.0 : 2.3),edge.y);
	float rubber = 1.0-smoothstep(0.030,0.034+0.5*fwidth(lip),lip);
	vec3 n = mat3(INV_VIEW_MATRIX)*NORMAL;
	vec3 eye = mat3(INV_VIEW_MATRIX)*VIEW;
	if (coastal) {
		vec2 film_uv = vec2(side ? local.z : local.x,local.y*(kind==0 && !side ? 1.76 : 1.0));
		vec3 beads = texture(drops,film_uv*3.16).rgb;
		vec3 slope = mat3(MODEL_MATRIX)*(side ? vec3(0,beads.g-0.5,beads.r-0.5) : vec3(beads.rg-0.5,0.0));
		float wet = port_front.w;
		if (shower_clock.y>0.0) {
			wet = mix(wet,textureLod(shower_field,shower_uv(world_position.xz),0.0).r,shower_clock.y);
		}
		n = normalize(n+slope*min(1.0,wet)*(side || rear ? 0.43 : 0.09));
	}
	float facing = clamp(dot(n,eye),0.0,1.0);
	float fresnel = mix(0.086,0.94,pow(1.0-facing,5.0));
	bool privacy = rear || (side && local.z>(kind==0 ? 0.136 : -0.41));
	float tint = privacy ? (kind==1 ? 0.97 : 0.81) : 0.54;
	float opacity = 1.0-(1.0-fresnel)*exp(-tint/max(0.37,facing));
	vec3 glow = vec3(0.0);
	if (coastal) {
		glow = varnish(reflect(-eye,n),0.018,true)*(OUTPUT_IS_SRGB ? sqrt(fresnel)*0.88 : fresnel);
	}
	if (rear) {
		float pitch = (section.y-0.5)*12.0;
		float wire = 1.0-smoothstep(0.007,0.007+fwidth(pitch)*0.6,abs(fract(pitch)-0.5));
		glow += vec3(0.12,0.068,0.034)*wire*min(1.0,0.015/max(fwidth(pitch),0.001));
	}
	opacity = max(opacity,min(1.0,max(glow.r,max(glow.g,glow.b))));
	ALBEDO = vec3(0.025,0.039,0.046);
	SPECULAR = coastal ? 0.15 : 0.52;
	ROUGHNESS = mix(0.23,0.60,rubber);
	EMISSION = glow*(1.0-0.90*rubber)/opacity;
	ALPHA = mix(opacity,1.0,rubber);
}
