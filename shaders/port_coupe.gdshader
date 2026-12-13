shader_type spatial;
render_mode cull_disabled;
uniform float main_beam;
#include "res://shaders/fleet_coat.gdshaderinc"
#include "res://shaders/traffic_light.gdshaderinc"
#include "res://shaders/following_beam.gdshaderinc"
#include "res://shaders/s30_hide.gdshaderinc"
#include "res://shaders/paint_light.gdshaderinc"
global uniform float port_detail;
uniform vec4 enamel : source_color;
uniform bool skyline;
uniform vec3 rim_pivot;
uniform vec3 neck_pivot;
uniform vec2 stop_centre;
uniform float filament;
uniform sampler2D drops : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float water_film;
uniform vec4 pilot_hands; // left and right grip angle and lift
uniform float pilot_roll;
uniform bool driver_seated;
varying vec3 p;
varying flat vec2 finish;

void vertex() {
	p = VERTEX;
	finish = UV;
	if (UV.x>8.5 && UV.x<10.5) {
		bool helmet = UV.x>9.5;
		vec3 axis = helmet ? vec3(0,0,1) : vec3(0,0.362,0.932);
		vec3 pivot = helmet ? neck_pivot : rim_pivot;
		vec2 grip = p.x<pivot.x ? pilot_hands.xy : pilot_hands.zw;
		float reach = 1.0-smoothstep(0.068,0.30,p.z-pivot.z);
		float angle = helmet ? pilot_roll : grip.x*reach;
		vec3 d = p-pivot;
		float c = cos(angle);
		VERTEX = pivot + c*d + sin(angle)*cross(axis,d) + (1.0-c)*dot(axis,d)*axis;
		if (!helmet) { VERTEX += axis*grip.y*reach; }
		NORMAL = c*NORMAL + sin(angle)*cross(axis,NORMAL) + (1.0-c)*dot(axis,NORMAL)*axis;
	}
	// The close driver has articulated sleeves and gloves. Retire the
	// distant driver's triangles in this car while the close rig is in use.
	if (driver_seated && UV.x>7.5 && UV.x<10.5) { VERTEX = neck_pivot; }
	world_position = (MODEL_MATRIX*vec4(VERTEX,1)).xyz;
	s30_lamp_space = (s30_world_to_beam*vec4(world_position,1)).xyz;
}

float ribs(float cycle) {
	return cos(TAU*cycle)*(1.0-smoothstep(0.14,0.50,fwidth(cycle)));
}

void fragment() {
	int kind = int(finish.x+0.5);
	mat3 frame = mat3(INV_VIEW_MATRIX);
	vec3 n = frame*NORMAL;
	vec3 eye = frame*VIEW;
	float x = abs(p.x);
	vec3 base = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	vec3 glow = vec3(0);
	float gloss = 0.0;
	float beads = 0.0;
	float metal = finish.y;
	float rough = COLOR.a;
	bool lens = kind==2 || (kind==3 && skyline);
	if (kind==1) {
		base = enamel.rgb;
		glow = paint_fill(normalize(n),base);
		// Fade the sky contribution at the sills. The body there
		// reflects the apron and the underside of the adjacent car.
		gloss = 0.55+0.45*smoothstep(0.24,0.56,p.y);
		vec3 local = transpose(mat3(MODEL_MATRIX))*n;
		vec3 axis = abs(local.y)>0.61 ? vec3(1,0,0) : vec3(0,1,0);
		vec3 u = normalize(cross(local,axis));
		vec3 v = cross(local,u);
		vec3 film = texture(drops,vec2(dot(p,u),dot(p,v))*3.125).rgb;
		n = normalize(n+mat3(MODEL_MATRIX)*(u*(film.r-0.5)+v*(film.g-0.5))*water_film*0.23);
	} else if (lens && p.z>1.75 && (!skyline || x<0.718)) {
		// The R badge shares the imported red plastic but is unlit.
		float cup;
		float ridge;
		if (skyline) {
			float dx = min(abs(x-0.615),abs(x-0.365));
			float radius = length(vec2(dx,p.y-0.688));
			float ring = (radius-0.063)/0.023;
			cup = exp(-ring*ring);
			ridge = ribs(radius*304.0);
		} else {
			float dx = abs(x-stop_centre.x)-0.065;
			vec2 bowl = vec2(dx/0.052,(p.y-stop_centre.y)/0.040);
			cup = exp(-dot(bowl,bowl));
			ridge = ribs(p.y*318.0)+0.33*ribs(p.x*172.0);
		}
		float flute = 0.99+0.114*ridge+0.045*ribs(p.x*65.0);
		float flux = (0.21+0.75*cup)*flute;
		vec3 glass = vec3(1.0,0.043,0.025);
		base = glass*(0.14+0.037*ridge);
		// As the red channel saturates, retain the pattern of the
		// stamped reflector in the warmer centre of each bulb.
		glow = glass*flux*(1.0+1.75*filament);
		glow += vec3(0.0,0.28,0.073)*cup*cup*flute*(0.35+filament);
		beads = 0.15;
		gloss = 0.24;
	} else if (kind==3) {
		// The lettering crosses the unlit centre reflector of the 964.
		base = vec3(0.24,0.022,0.032)*(1.0+0.10*ribs(p.y*325.0));
		beads = 0.76;
		gloss = 0.29;
	} else if (kind==4) {
		vec2 gap = vec2(x-0.060,(skyline ? 0.56 : 0.50)-p.y);
		base *= 0.71;
		if (p.z>0.0) {
			glow = vec3(0.76,0.61,0.42)*0.0036/(0.006+dot(gap,gap));
		}
		beads = 0.40;
	} else if (kind==5) {
		// Quartz includes the two reversing lenses embedded in the reflector.
		if (p.z<0.0) {
			vec3 sight = normalize(transpose(mat3(MODEL_MATRIX))*eye);
			glow = vec3(1.0,0.85,0.64)*(0.23*max(-sight.z,0.0)+dipped_aperture(sight));
			float main_lens = skyline ? 1.0-smoothstep(0.024,0.062,length(vec2(abs(p.x)-0.483,p.y-0.556))) : 1.0;
			glow += vec3(1.0,0.85,0.64)*main_beam*main_lens*step(0.0,-sight.z)*main_distribution(sight.xy/max(0.001,-sight.z));
		} else {
			base = vec3(0.26,0.28,0.31)*(1.0+0.21*ribs(p.x*174.0));
			gloss = 0.32;
		}
	} else if (kind==6) {
		base *= 0.51+0.13*ribs(p.y*157.0);
		gloss = 0.32;
		glow = vec3(0.13,0.049,0.009);
	} else if (kind==7) {
		gloss = 0.77;
		if (p.z>1.69 && p.y<0.27) {
			float radius = length(vec2(x-(skyline ? 0.58 : 0.54),p.y-0.205));
			float outer = smoothstep(0.0434,0.046,radius);
			base *= mix(0.036,0.65,outer);
			gloss *= outer;
			metal *= outer;
			rough = mix(0.93,rough,outer);
		}
	} else if (kind==10) {
		float dial = abs(p.y-neck_pivot.y-0.127);
		float visor = (1.0-smoothstep(0.030,0.034,dial))*(1.0-smoothstep(-0.031,-0.010,p.z-neck_pivot.z));
		float piping = 1.0-smoothstep(0.001,0.005,abs(p.y-neck_pivot.y-0.046-(p.z-neck_pivot.z)*0.24));
		base = mix(base,skyline ? vec3(0.48,0.030,0.021) : vec3(0.58,0.39,0.15),piping);
		base = mix(base,vec3(0.027,0.043,0.059),visor);
		gloss = 0.12+0.41*visor;
		rough = mix(0.26,0.16,visor);
	} else if (kind==11 || kind==12) {
		vec3 local_n = normalize(transpose(mat3(MODEL_MATRIX))*n);
		vec4 grain = leather_detail(p,local_n,kind==11 ? 5.2 : 11.0);
		n = normalize(n+mat3(MODEL_MATRIX)*grain.xyz*(kind==11 ? 0.82 : 0.35));
		NORMAL = transpose(frame)*n;
		base *= 0.83+0.33*grain.w;
		rough = (kind==11 ? 0.48 : 0.73)+0.19*grain.w;
	}
	float f = pow(1.0-clamp(dot(eye,n),0.0,1.0),5.0);
	if (gloss>0.0) {
		float k = mix(kind==7 ? 0.22 : 0.061,0.76,f);
		float gain = OUTPUT_IS_SRGB ? 0.63*sqrt(k) : k;
		glow += gain*gloss*varnish(reflect(-eye,n),0.046,false);
	}
	vec3 pigment = base*(1.0-0.44*metal);
	// The boot and doors shelter the occupants and cabin trim.
	if (kind>0 && kind<8) {
		glow += fleet_return(frame,NORMAL,VIEW,pigment,beads);
	}
	if (fleet_size>0 && kind>0 && kind<8) {
		glow += following_beam(world_position,n,eye,pigment*0.64,gloss*0.27);
	}
	ALBEDO = base;
	// Contact shadows follow only static trim and the cabin. Never print
	// panel-overlap shadows on the exterior enamel, lights or moving driver.
	float shade = (kind==0 || kind==7 || kind==11 || kind==12) ? UV2.x*port_detail : 0.0;
	AO = 1.0-0.50*shade;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.34;
	EMISSION = glow*(1.0-0.24*shade);
}
