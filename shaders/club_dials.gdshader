shader_type spatial;
render_mode fog_disabled;
#include "res://shaders/main_beam_lamp.gdshaderinc"
uniform sampler2D faces : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform int face_row;
uniform vec3 main_dials; // Road speed and engine speed as fractions of the printed scales, gear.
uniform vec3 center_dials; // Seconds, throttle opening, signed lateral acceleration.
uniform vec3 auxiliary = vec3(0.10,0.32,0.725); // BNR32 boost, oil temperature and system voltage.
varying flat int dial_id;
varying vec2 point;

void vertex() {
	dial_id = clamp(int(floor(UV.x*5.0)),0,4);
	point = vec2(fract(UV.x*5.0)-0.5,0.5-UV.y)/0.49;
}

void fragment() {
	vec2 pixel = 0.5+0.5*point*vec2(1.0,-1.0);
	vec2 sheet = (vec2(float(dial_id),float(face_row))+pixel)*256.0;
	vec3 ink = texture(faces,sheet/vec2(1280.0,1088.0)).rgb;
	float fraction = dial_id==0 ? main_dials.x : dial_id==1 ? main_dials.y :
		dial_id==2 ? center_dials.y : dial_id==3 ? center_dials.z*0.5+0.5 : center_dials.x;
	if (face_row==1 && dial_id>=2) { fraction = auxiliary[dial_id-2]; }
	float turn = (clamp(fraction,0.0,1.0)-0.5)*1.5*PI;
	vec2 direction = vec2(sin(turn),cos(turn));
	float along = dot(point,direction);
	float edge = length(point-direction*clamp(along,-0.13,0.84));
	float aa = max(0.002,0.47*length(fwidth(point)));
	float needle = 1.0-smoothstep(-aa,aa,edge-0.020+0.008*along);
	float pin = 1.0-smoothstep(0.060-aa,0.060+aa,length(point));
	if (dial_id==1 && abs(point.x)<0.104 && abs(point.y+0.52)<0.116) {
		vec2 digit = vec2(48.0*main_dials.z+24.0,1056.0)+vec2(point.x,-point.y-0.52)*173.0;
		ink = texture(faces,digit/vec2(1280.0,1088.0)).rgb;
	}
	ALBEDO = vec3(0.018+pin*0.023);
	ROUGHNESS = 0.25;
	SPECULAR = 0.34;
	EMISSION = mix(ink,vec3(1.15,0.105,0.028),needle)*(1.0-pin);
	if (dial_id==0) { EMISSION += beam_telltale(point); }
}
