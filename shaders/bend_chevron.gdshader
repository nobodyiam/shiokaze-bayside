shader_type spatial;
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/diffuse_light.gdshaderinc"
uniform float direction = 1.0;
uniform vec4 white_sheet : source_color = vec4(0.91,0.90,0.82,1);
uniform vec4 red_ink : source_color = vec4(0.70,0.12,0.085,1);
uniform vec4 aluminium : source_color = vec4(0.58,0.61,0.62,1);
varying flat float printed;

void vertex() {
	printed = step(0.99,NORMAL.z);
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 pigment = aluminium.rgb;
	float foil = 0.0;
	float return_area = 0.0;
	float bolt = 0.0;
	if (printed>0.5) {
		vec2 p = vec2(direction*UV.x,UV.y);
		vec2 corner = abs(p)-vec2(0.515,0.320);
		float inset = 0.030-length(max(corner,vec2(0)))-min(0.0,max(corner.x,corner.y));
		float aa = max(fwidth(inset),0.0001);
		foil = smoothstep(-0.5*aa,0.5*aa,inset);
		float band = p.x-1.28*abs(p.y)+0.415;
		float width = max(fwidth(band),0.0001);
		float arrow = smoothstep(-0.5*width,0.5*width,band)-smoothstep(0.395-0.5*width,0.395+0.5*width,band);
		vec2 fixing = vec2(abs(p.x)-0.36,p.y-(p.y<0.0 ? -0.20 : 0.20));
		float radius = length(fixing);
		float pixel = max(fwidth(radius),0.0001);
		bolt = 1.0-smoothstep(0.011-0.5*pixel,0.011+0.5*pixel,radius);
		float streak = exp(-85.0*abs(fixing.x))*smoothstep(-0.14,-0.015,p.y)*(1.0-smoothstep(-0.015,0.0,p.y));
		foil *= 1.0-bolt;
		// Red screen ink masks most of the beaded backing. The light that
		// still reaches a bead passes through the ink a second time on return.
		return_area = foil*mix(1.0,0.018,arrow);
		pigment = mix(pigment,mix(white_sheet.rgb,red_ink.rgb,arrow)*(1.0-0.11*streak),foil);
	}
	ALBEDO = pigment;
	ROUGHNESS = mix(0.42,0.37,foil)+0.10*bolt;
	METALLIC = 0.71*(1.0-foil);
	EMISSION = portal_diffuse(vec3(0),pigment,s30_irradiance(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,54.0*return_area));
	// GL compresses the bottom of the sRGB emission range. Invert that
	// toe for the sign's lamp return only (256-step neutral patch test).
	// Keep zero radiance black and leave the main beam peak unchanged.
	if (OUTPUT_IS_SRGB) {
		vec3 toe = max(vec3(0.0),1.0-3.6*EMISSION);
		EMISSION += min(4.0*EMISSION,0.026*toe*toe);
	}
}
