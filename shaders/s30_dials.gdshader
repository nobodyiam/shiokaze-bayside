shader_type spatial;
render_mode fog_disabled;
#include "res://shaders/main_beam_lamp.gdshaderinc"
#include "res://shaders/port_palette.gdshaderinc"
uniform sampler2D faces : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 center_dials;
uniform vec3 main_dials;
varying vec2 p;
varying mat3 eye_to_shell;
varying flat int dial;
varying flat vec2 hand;

void vertex() {
	eye_to_shell = transpose(mat3(MODELVIEW_MATRIX));
	bool small = VERTEX.x<0.18;
	dial = small ? int(floor(VERTEX.x/0.096+1.5)) : (VERTEX.x<0.353 ? 3 : 4);
	float x = small ? float(dial-1)*0.096 : 0.282+float(dial-3)*0.142;
	p = vec2(VERTEX.x-x,(VERTEX.y-(small ? 0.851:0.874))/cos(0.285))/(small ? 0.037:0.061);
	float v = small ? center_dials[clamp(dial,0,2)] : main_dials[clamp(dial-3,0,1)];
	float angle = PI*1.5*(clamp(v,0.0,1.0)-0.5);
	hand = vec2(sin(angle),cos(angle));
}

void fragment() {
	// Printed face and needle sit at different depths behind the cover.
	vec3 up = vec3(0.0,cos(0.285),-sin(0.285));
	vec3 face_n = vec3(0.0,sin(0.285),cos(0.285));
	vec3 eye = normalize(eye_to_shell*VIEW);
	float incidence = max(dot(eye,face_n),0.30);
	vec2 slope = vec2(eye.x,dot(eye,up))/incidence;
	float radius = dial<3 ? 0.037 : 0.061;
	vec2 face = p-slope*((dial<3 ? 0.0038 : 0.0058)/radius);
	vec2 pointer = p-slope*((dial<3 ? 0.0021 : 0.0031)/radius);
	vec2 pixel = (face*vec2(1.0,-1.0)+1.0)*0.5;
	vec2 tile = vec2(float(dial%3),float(dial/3));
	vec3 legend = texture(faces,(tile+pixel)/vec2(3.0,2.0)).rgb;
	if (dial==4 && abs(face.x)<0.112 && abs(face.y+0.566)<0.152) {
		vec2 gear = vec2(1056.0+64.0*main_dials.z,768.0)+256.0*vec2(face.x,-face.y-0.566);
		legend = texture(faces,gear/vec2(1536.0,1024.0)).rgb;
	}
	float aa = length(fwidth(p))*0.43;
	float v = dot(pointer,hand);
	float edge = length(pointer-hand*clamp(v,-0.14,0.807))-0.027+0.019*v;
	float needle = 1.0-smoothstep(-aa,aa,edge);
	float hub = 1.0-smoothstep(0.083-aa,0.083+aa,length(pointer));
	float lip = 1.0-smoothstep(0.90,1.01,length(face));
	vec3 glass_n = normalize(face_n+0.078*(vec3(p.x,0.0,0.0)+up*p.y));
	NORMAL = normalize(transpose(eye_to_shell)*glass_n);
	ALBEDO = port_swatch(vec3(0.045+hub*0.049));
	ROUGHNESS = 0.15;
	SPECULAR = 0.48;
	EMISSION = mix(legend*1.10,1.34*port_swatch(vec3(1.34,0.224,0.05)/1.34),needle)*(1.0-hub)*lip;
	if (dial==3) { EMISSION += beam_telltale(face); }
}
