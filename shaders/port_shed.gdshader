shader_type spatial;
uniform vec2 facade_m;
uniform bool signed_end;
uniform sampler2D lettering : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
global uniform bool port_night;
varying vec3 panel;
varying vec3 face;
#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	panel = VERTEX;
	face = NORMAL;
}
void fragment() {
	float across = abs(face.x)>0.5 ? panel.z : panel.x;
	float width_m = max(fwidth(across),0.015);
	float ribs = 0.5+0.5*cos(across*22.0);
	float ridges = (ribs-0.5)*(1.0-smoothstep(0.055,0.21,width_m));
	float seam = abs(fract((across+0.5)/6.0)-0.5)*6.0;
	float joint = 1.0-smoothstep(0.035,0.035+width_m,seam);
	float staining = smoothstep(-5.0,4.0,panel.y) * (0.5+0.25*cos(across*0.28)+0.25*sin(across*0.88));
	vec3 siding = vec3(0.24,0.30,0.29)*(0.73+0.18*staining+0.16*ridges-0.19*joint);
	vec2 p = panel.xy+0.5*facade_m;
	float upper = facade_m.y-p.y;
	float dy = max(fwidth(upper),0.02);
	float curtain = clamp((upper-0.42)/dy+0.5,0.0,1.0)
		- clamp((upper-min(2.14,facade_m.y-7.85))/dy+0.5,0.0,1.0);
	float mullion = mix(smoothstep(0.05,0.17,abs(fract(across/2.4)-0.5)*2.4),
		0.91,smoothstep(0.10,1.4,width_m));
	float lit = smoothstep(0.20,0.76,fract(sin(floor(across/7.2)*45.7+facade_m.x)*217.73));
	// Loading bays share the 12 m rhythm of the lintels and door jambs.
	float last = floor((facade_m.x-9.0)/12.0);
	float dx = p.x-4.0-12.0*clamp(round((p.x-4.0)/12.0),0.0,last);
	float front = step(0.95,face.z);
	float door = front*(1.0-smoothstep(2.62,2.62+width_m,abs(dx)))*step(p.y,7.05);
	float shutter = cos(p.y*51.0)*(1.0-smoothstep(0.02,0.08,dy));
	siding = mix(siding,vec3(0.18,0.21,0.23)*(0.92+0.08*shutter),door);
	ALBEDO = mix(siding,vec3(0.12,0.18,0.19),curtain*mullion);
	ROUGHNESS = mix(0.72,0.36,curtain*mullion);
	METALLIC = 0.25;
	float y = 7.4-p.y;
	float cone = 1.0-smoothstep(0.36,1.0,abs(dx)/max(0.5,1.3+0.82*y));
	float wash = front*step(0.0,y)*cone*inversesqrt(1.0+0.4*y*y);
	EMISSION = curtain*mullion*lit*vec3(0.63,0.46,0.29)
		+ ALBEDO*wash*vec3(2.45,1.49,0.63)*(port_night ? 1.0 : 0.57);
	if (signed_end && face.x<-0.95) {
		vec2 label = vec2(0.5)+vec2(panel.z/25.0,-panel.y/7.5);
		float edge = 2.0*max(abs(label.x-0.5),abs(label.y-0.5));
		float ink = 1.0-smoothstep(1.0-fwidth(edge),1.0,edge);
		ALBEDO = mix(ALBEDO,texture(lettering,label).rgb*(0.9+0.08*ridges),ink);
		// Uplights on the retaining wall overlap on the painted sign.
		float width = 1.9+0.87*max(p.y-2.7,0.0);
		vec3 q = (vec3(panel.z)-vec3(-9.0,0.0,9.0))/width;
		float beams = dot(exp(-q*q),vec3(1.0))*smoothstep(2.7,3.5,p.y);
		EMISSION += ALBEDO*vec3(0.76,0.86,1.0)*beams*2.2/(1.0+0.39*p.y);
	}
	cloud_surface_specular = 0.5;
}
