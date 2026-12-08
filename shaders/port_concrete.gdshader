shader_type spatial;
uniform sampler2D form_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D form_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float travel_m;

#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/sun_surface.gdshaderinc"
varying vec2 storm_uv;
void vertex() {
	storm_uv = shower_uv((MODEL_MATRIX*vec4(VERTEX,1.0)).xz);
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 slice = UV / vec2(3.6, 1.8);
	vec2 edge = abs(fract(slice+0.5)-0.5) * vec2(3.6,1.8);
	vec2 fw = max(fwidth(UV), vec2(0.001));
	vec2 joint = 1.0-smoothstep(vec2(0.004),vec2(0.011)+fw,edge);
	float lifts = max(joint.x, joint.y) * (1.0-smoothstep(0.04,0.22,max(fw.x,fw.y)));
	vec2 socket = (fract(UV / vec2(1.8,0.9)+vec2(0.22,0.27))-0.5)*vec2(1.8,0.9);
	float tie = 1.0-smoothstep(0.018,0.026+max(fw.x,fw.y),length(socket));
	float cast = fract(sin(dot(mod(floor(slice),vec2(81.0)),vec2(29.0,71.0)))*147.31);
	vec2 sample_uv = UV*0.5;
	vec3 grain = texture(form_color,sample_uv).rgb;
	ALBEDO = grain*vec3(0.88,0.91,0.92)*(0.92+0.08*cast)*(1.0-0.36*lifts-0.32*tie);
	NORMAL_MAP = texture(form_normal,sample_uv).rgb;
	NORMAL_MAP_DEPTH = 0.56;
	ROUGHNESS = 0.84;
	if (abs(UV2.y)>0.5) {
		// Vertical runoff starts at the sloping cap. Mineral deposits
		// below the weep holes stay visible when the shower subsides.
		float below = max(0.0,UV2.x-UV.y);
		vec2 along = vec2(UV.x,below*0.082+UV2.y);
		float bleed = texture(form_color,along*0.126).r;
		float footprint = length(vec2(fw.x,travel_m));
		float streak = textureGrad(form_color,along*0.727+0.34,
			vec2(footprint*0.727,0.0),vec2(0.0,fw.y*0.06)).r;
		float wash = smoothstep(0.29,0.66,0.64*streak+0.36*bleed);
		float edge_wet = exp(-below*mix(3.2,0.52,wash));
		float damp = (0.19+0.65*wash)*edge_wet;
		vec2 nozzle = vec2((fract((UV.x+0.67*UV2.y)/3.6)-0.5)*3.6,UV.y-1.43);
		float enabled = smoothstep(1.66,1.87,UV2.x);
		float aa = max(fw.x,fw.y);
		vec2 r = vec2(0.052,0.077);
		vec2 chord = sqrt(max(vec2(0.0),r*r-nozzle.y*nozzle.y));
		vec2 cover = clamp((min(chord,vec2(nozzle.x+footprint*0.5))
			-max(-chord,vec2(nozzle.x-footprint*0.5)))/footprint,vec2(0.0),vec2(1.0));
		float resolved = 1.0-smoothstep(0.07,0.32,aa);
		float sigma = sqrt(0.0049+footprint*footprint/12.0);
		float offset = (nozzle.x+0.05*(streak-0.5))/sigma;
		float trail = 0.073*exp(-0.5*offset*offset)/sigma;
		trail *= (1.0-smoothstep(-0.10,0.014,nozzle.y))*smoothstep(-1.42,-0.42,nozzle.y);
		damp = clamp(damp+enabled*trail*(0.27+0.62*streak),0.0,1.0);
		float water = port_front.w;
		if (shower_clock.y>0.0) {
			vec2 local_water = textureLod(shower_field,storm_uv,0.0).rg;
			water = mix(water,0.62*local_water.r+0.38*local_water.g,shower_clock.y);
		}
		ALBEDO *= 1.0-damp*mix(0.29,0.54,water);
		ALBEDO += vec3(0.15,0.116,0.074)*enabled*trail*(1.0-wash);
		ALBEDO *= 1.0+resolved*enabled*(0.31*cover.y-1.16*cover.x);
		ROUGHNESS -= damp*water*0.39;
	}
	EMISSION += s30_surface(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,ALBEDO,0.0);
	cloud_surface_specular = 0.5;
}
