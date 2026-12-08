shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/dock_lamps.gdshaderinc"
#include "res://shaders/s30_dipped.gdshaderinc"
uniform sampler2D cement : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D placards : repeat_disable,filter_linear_mipmap_anisotropic;
uniform sampler2D led_face : repeat_disable,filter_linear_mipmap;
uniform float travel_m;
uniform float length_m;
global uniform bool port_night;
varying vec3 p;
varying vec3 radial;
varying flat int finish;
void vertex() {
	p = VERTEX;
	radial = NORMAL;
	finish = int(UV2.x);
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(p,1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(radial);
	float s = -p.z;
	float span = length(vec2(travel_m,fwidth(s)));
	float d = dock_lamp_distance(s);
	float bay = exp(-d*d/65.0);
	vec3 row = shoulder_color(s);
	vec3 down = dock_lamp_color(s)*bay;
	float mouth = exp(-min(s,length_m-s)/12.0)*(port_night ? 0.12 : 0.47);
	vec3 light = vec3(0.15+mouth)+row*(0.14+0.31*abs(n.x))+down*0.53;
	vec3 color = vec3(0.06)*light;
	if (finish==2) {
		float v = ((abs(p.x)-5.95) - (p.y-5.42))*0.707107;
		float w = max(fwidth(v),0.002);
		float lens = clamp((0.139-abs(v))/w+0.5,0.0,min(1.0,0.278/w));
		float ribs = dock_aperture(v,0.009,0.004,w);
		color += 0.44*row*shoulder_lens(s,span+0.5)*exp(-max(0.0,abs(v)-0.10)*5.0);
		if (n.y < -0.65 && sign(p.x)*n.x<0.0) {
			color += lens*shoulder_lens(s,span)*row*(1.02+0.19*ribs);
		}
	} else if (finish==3) {
		float blot = texture(cement,vec2(s,p.y+abs(p.x))*0.82).g;
		vec3 grout = vec3(0.47,0.45,0.41)*(0.66+blot);
		grout *= smoothstep(-0.22,0.35,p.y)*(1.0-0.63*dock_aperture(s,2.0,0.018,span));
		color = grout*(0.67*light+refuge_wash(p.x,s)+0.23*max(0.0,n.y));
		float amber = dock_aperture(s+0.45,8.0,0.65,span);
		amber *= 1.0-smoothstep(0.05,0.055+fwidth(p.y),abs(p.y-0.354));
		color += 0.53*amber*vec3(1.0,0.62,0.18);
		color += s30_surface(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,grout,amber*0.58);
	} else if (finish==7 || finish==8) {
		vec2 tile = vec2(UV.x*(finish==8 ? 0.25 : 1.0),(UV.y+UV2.y)*0.25);
		color = mix(vec3(0.023,0.7,0.4),vec3(1.4),texture(placards,tile).r);
	} else if (finish==9) {
		// Keep the integrated strokes of the dotted LEDs readable at speed.
		float lit = texture(led_face,UV).r;
		color = vec3(0.023,0.032,0.029)+vec3(1.0,0.62,0.092)*clamp((lit-0.056)*4.5,0.0,1.53);
	} else if (finish==6) {
		vec3 green = vec3(0.26,0.41,0.34);
		color = green*(light+exp((p.y-2.7)*1.75)*vec3(0.47,0.94,0.69));
	} else if (finish==4) {
		float spin = atan(UV.y,UV.x)-length(UV)*1.02;
		float blade = smoothstep(-0.92,0.0,cos(10.0*spin));
		float grille = dock_aperture(length(UV),0.04,0.004,fwidth(length(UV)));
		color = row*(0.038+0.075*blade+0.17*grille);
	} else if (finish!=1) {
		// A round galvanized casing sees both banks of lights as two long
		// highlights. Broaden the lobe across the brushed metal.
		vec3 eye = transpose(mat3(MODEL_MATRIX))*(mat3(INV_VIEW_MATRIX)*VIEW);
		vec3 ray = reflect(-eye,n);
		float lower = exp(-pow(abs(ray.y)*5.0,2.0))*smoothstep(0.02,0.75,abs(ray.x));
		float upper = smoothstep(0.86,1.0,ray.y);
		color = 0.51*light+row*(lower*0.52)+0.44*upper*down;
		color += dot(abs(n),vec3(0.012,0.007,0.036));
		if (finish==10) { color *= 0.57; }
		if (finish==5) { color *= vec3(0.99,0.58,0.19); }
	}
	ALBEDO = color;
}
