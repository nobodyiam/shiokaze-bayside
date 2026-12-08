shader_type spatial;
#include "res://shaders/fleet_coat.gdshaderinc"
#include "res://shaders/traffic_light.gdshaderinc"
#include "res://shaders/spoke_exposure.gdshaderinc"
uniform sampler2D plates : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D vinyl : source_color,repeat_disable,filter_linear_mipmap_anisotropic;
uniform bool coastal = false;
instance uniform vec4 model_paint;
instance uniform int fleet_plate;
instance uniform vec4 odometer;
instance uniform float braking;
instance uniform vec2 impact_tilt;
instance uniform float rubber_film;
uniform sampler2D casing_stamp : filter_linear_mipmap,repeat_enable;
varying vec3 p;
varying float metres;

void vertex() {
	p = VERTEX;
	// UV regions 6 and 7 are the tyres and wheels. The rest of the
	// shell shares the sprung frame of the glazing, cargo and lamps.
	int region = int(UV.x);
	bool unsprung = region==6 || region==7 || region==20 || region==21;
	if (!unsprung && any(notEqual(impact_tilt,vec2(0.0)))) {
		vec2 c = cos(impact_tilt);
		vec2 s = sin(impact_tilt);
		mat2 roll = mat2(vec2(c.y,s.y),vec2(-s.y,c.y));
		mat2 pitch = mat2(vec2(c.x,s.x),vec2(-s.x,c.x));
		VERTEX.y -= 0.43;
		VERTEX.xy = roll * VERTEX.xy;
		VERTEX.yz = pitch * VERTEX.yz;
		VERTEX.y += 0.43;
		NORMAL.xy = roll * NORMAL.xy;
		NORMAL.yz = pitch * NORMAL.yz;
	}
	world_position = (MODEL_MATRIX*vec4(VERTEX,1)).xyz;
	s30_lamp_space = (s30_world_to_beam*vec4(world_position,1.0)).xyz;
	// Recover sub-tick travel from the interpolated body, even in the
	// reflected camera. The shutter closes over the same angle in both.
	metres = odometer.x-dot(MODEL_MATRIX[3].xz-odometer.zw,MODEL_MATRIX[2].xz);
}

float inside(float d) {
	return clamp(0.5-d/max(0.0001,fwidth(d)),0.0,1.0);
}
float stripe(float d,float w) {
	return max(0.0,inside(d-w)-inside(d+w));
}
#include "res://shaders/freight_wheel.gdshaderinc"
#include "res://shaders/tire_stamp.gdshaderinc"
vec3 alloy(int kind) {
	float r = kind==0 ? 0.322 : 0.343;
	float axle = p.z<0.0 ? -1.35 : 1.46;
	vec2 disc = (p.yz-vec2(r-0.020,axle))/r;
	float t = length(disc);
	float spokes = kind==0 ? 6.0 : 10.0;
	float turns = (atan(disc.y,disc.x+1e-6)+mod(metres/r,TAU))/TAU;
	float phase = turns*spokes;
	float footprint = max(fwidth(t)*spokes/(TAU*max(t,0.08)),0.003);
	float pitch = max(footprint,spokes*odometer.y/(TAU*r*120.0));
	float holes = 1.0-coverage(phase,pitch,clamp((kind==1 ? 0.20 : 0.16)/max(t,0.16),0.0,1.0));
	float face = smoothstep(0.20,0.265,t)*(1.0-smoothstep(0.586,0.623,t));
	float bolts = 5.0;
	float lug = coverage(turns*bolts,pitch*bolts/spokes,0.25)*stripe(t-0.17,0.024);
	float value = 0.40-0.32*holes*face-0.29*lug+0.20*stripe(t-0.655,0.013);
	value -= 0.18*stripe(t-0.613,0.01)+0.21*inside(t-0.096);
	return vec3(0.97,0.985,1)*value;
}

void fragment() {
	int tag = int(UV.x);
	int k = int(model_paint.w);
	vec2 face = vec2((fract(UV.x)-0.125)/0.75,UV.y);
	vec3 rubber = vec3(0.050,0.057,0.066);
	vec3 steel = vec3(0.49,0.53,0.56);
	vec3 color = model_paint.rgb;
	vec3 lit = vec3(0);
	float gloss = 0.0;
	float metal = 0.12;
	float rough = 0.50;
	float bead = 0.0;
	float window = 0.0;
	if (tag==0 || tag==14 || tag==15) {
		gloss = 1.0;
		rough = 0.35;
		metal = 0.37;
		if (tag==14 || tag==15) {
			float belt = k==0 ? 0.482 : (k==1 ? 0.563 : 0.646);
			float joint = stripe(p.y-belt,0.007);
			if (tag==14) {
				float z = p.z;
				if (k==2 && abs(z+3.033)<0.521 && abs(p.y-1.048)<0.141) {
					vec2 door = vec2(0.5-sign(p.x)*(z+3.033)/1.042,0.5-(p.y-1.048)/0.282);
					vec4 company = texture(vinyl,(vec2(287,29)+door*vec2(833,220))/vec2(2048,1024));
					color = mix(color,vec3(0.80,0.84,0.83),company.a);
				}
				float front = k==0 ? -0.975 : (k==1 ? -1.758 : -3.682);
				float b = k==0 ? 0.070 : (k==1 ? -0.421 : -2.226);
				float back = k==0 ? 1.13 : 1.19;
				float gap = min(abs(z-front),min(abs(z-b),abs(z-back)));
				float bottom = k==2 ? 0.659 : 0.270;
				joint = max(joint,inside(gap-0.004)*inside(bottom-p.y));
				joint = max(joint,stripe(p.y-bottom,0.004)*inside(front-z)*inside(z-back));
				color += vec3(0.18)*stripe(p.y-belt+0.011,0.004);
			} else if (k<2 && p.z>0.0) {
				joint = max(joint,stripe(abs(p.x)-(k==1 ? 0.622 : 0.654),0.004)*inside(belt-p.y));
			}
			if (k==1) { color = mix(color,0.27*steel+0.35*color,inside(p.y-belt)); }
			color *= mix(0.45,1.0,smoothstep(0.18,0.56,p.y))*(1.0-0.80*joint);
			gloss *= (1.0-joint)*smoothstep(0.17,0.47,p.y);
		}
	} else if (k==2 && (tag==6 || tag==7 || tag==20 || tag==21)) {
		vec2 disc = p.yz-vec2(0.36,truck_axle(p.z));
		float radius = max(0.001,length(disc));
		float turns = (atan(disc.y,disc.x+1e-7)+metres/0.380)/TAU;
		float pixel = max(0.0004,fwidth(radius)*0.63);
		vec2 angular_gradient = vec2(-disc.y,disc.x)/(TAU*radius*radius);
		float sample_turns = abs(dot(angular_gradient,dFdx(disc)))+abs(dot(angular_gradient,dFdy(disc)));
		float shutter = max(odometer.y/(TAU*0.380*120.0),sample_turns);
		if (tag==6) {
			// Viewed from outside, the same embossing reads correctly on
			// both sides; a row's integral follows its actual rolling phase.
			float hand = -sign(p.x);
			float band = clamp((radius-0.276)/0.074,0.006,0.994);
			// Texture y increases inward on the casing.
			vec2 uv = vec2(hand*turns,1.0-band);
			vec2 dx = vec2(hand*dot(angular_gradient,dFdx(disc)),-dFdx(band));
			vec2 dy = vec2(hand*dot(angular_gradient,dFdy(disc)),-dFdy(band));
			float stamp = shutter_stamp(casing_stamp,uv,dx,dy,odometer.y/(TAU*0.380*120.0));
			float relief = stamp*0.00085;
			vec3 u = cross(dFdy(VERTEX),NORMAL);
			vec3 v = cross(NORMAL,dFdx(VERTEX));
			float det = dot(dFdx(VERTEX),u);
			NORMAL = normalize(max(1e-10,abs(det))*NORMAL-sign(det)*(dFdx(relief)*u+dFdy(relief)*v));
			color = vec3(0.068,0.072,0.078)*freight_tyre(disc,turns,shutter)*(1.0+0.29*stamp)*(1.0-0.30*rubber_film);
			metal = 0.0;
			rough = mix(0.83-0.12*stamp,0.31+0.08*stamp,rubber_film);
			gloss = 0.43*rubber_film;
		} else if (tag==20) {
			vec3 eye = transpose(mat3(VIEW_MATRIX*MODEL_MATRIX))*VIEW;
			float solid;
			color = freight_disc(disc,eye.yz/max(0.19,abs(eye.x)),turns,shutter,pixel,solid);
			vec3 slope = mat3(VIEW_MATRIX*MODEL_MATRIX)*vec3(0.0,pressing_gradient(disc,turns,shutter));
			NORMAL = normalize(NORMAL-solid*(slope-NORMAL*dot(slope,NORMAL)));
			metal = mix(0.18,0.50,solid);
			rough = mix(0.82,0.41,solid);
			gloss = 0.62*solid;
		} else if (tag==21) {
			float mount = smoothstep(0.061,0.083,radius);
			color = mix(vec3(0.30,0.315,0.315),vec3(0.15,0.17,0.18),mount);
			if (p.z<0.0) {
				color = mix(color,vec3(0.135,0.076,0.035),inside(radius-0.019));
				color += vec3(0.16)*stripe(radius-0.024,0.0025);
			} else {
				float width = circle_chord(radius,0.062,0.0075,8.0);
				color += vec3(0.23)*cutout(8.0*turns,max(0.002,8.0*shutter),vec2(-width,width));
			}
			rough = 0.38;
			metal = 0.70;
			gloss = 0.90;
		} else {
			color = vec3(0.57,0.585,0.595);
			rough = 0.32;
			metal = 0.70;
			gloss = 0.95;
		}
	} else if (tag>=17) {
		color = tag==17 ? rubber*0.65 : (tag==18 ? vec3(0.31,0.205,0.146) : vec3(0.095,0.098,0.115));
		metal = 0.0;
		rough = 0.95;
	} else if (tag==1 || tag==6) {
		color = tag==1 ? rubber : rubber*1.42;
		rough = 0.86;
		metal = 0.0;
	} else if (tag==2 || tag==7 || tag==12 || tag==16) {
		color = tag==7 ? alloy(k) : steel;
		metal = 0.74;
		rough = tag==7 ? 0.37 : 0.23;
		if (tag==16) {
			float line = abs(face.x-0.5-0.44*(face.y-0.5));
			color *= 0.23+0.91*stripe(line-0.116,0.064);
		}
		if (tag==12) { window = 1.0; gloss = 1.7; }
	} else if (tag==8 || tag==9 || tag==13) {
		// Clear indicator/reverse bars beside the lit reflectors. Mip the
		// flutes to their mean when individual prisms become subpixel.
		float x = p.x>0.0 ? face.x : 1.0-face.x;
		float y = face.y;
		float rib = cos(p.y*1220.0)*(1.0-smoothstep(0.001,0.004,fwidth(p.y)));
		bool vertical = k==1 && tag==8;
		float u = vertical ? y : x;
		float v = vertical ? x : y;
		float centre = vertical ? 0.5 : (tag==9 ? 0.416 : 0.48);
		float pitch = vertical ? 0.304 : (tag==9 ? 0.195 : 0.171);
		float ratio = vertical ? 2.39 : (tag==9 ? 2.35 : 3.34);
		float d = length(vec2((abs(u-centre)-pitch)*ratio,v-0.5));
		float core = 1.0-smoothstep(0.04,0.48,d);
		float rim = stripe(d-0.33,0.033);
		vec3 hue = tag==9 ? vec3(1,0.92,0.78) : vec3(1,0.039,0.010);
		float power = 0.21 + 0.70*core+0.33*rim;
		if (tag==9) { power = 0.23+1.22*core+0.39*rim; }
		if (tag==8) { power *= 1.0+1.31*braking; }
		if (tag==13) { power = 0.045+(p.y>1.0 ? 1.1*braking : 0.0); }
		if (tag!=13 && (vertical ? abs(y-0.51)<0.141 : x>0.824)) {
			hue = vec3(0.98,0.38,0.074);
			power = 0.049;
		}
		if (tag==8 && (vertical ? abs(y-0.427)<0.056 : x<0.137)) {
			hue = vec3(0.60,0.64,0.65);
			power = 0.024;
		}
		color = hue*(0.26+0.027*rib);
		float ridge = stripe(abs(fract(y*9.0)-0.5)-0.042,0.041);
		lit = hue*power*(0.958+0.11*rib+0.14*ridge);
		if (tag==8) { lit += power*core*vec3(0.08,0.104,0.026); }
		rough = 0.24;
		bead = 0.21;
	} else if (tag==10) {
		vec2 coord = vec2(p.z>0.0 ? face.x : 1.0-face.x, 1.0-face.y);
		color = texture(plates,(vec2(float(fleet_plate),0.0)+coord)/vec2(8,1)).rgb;
		lit = color*(p.z>0.0 ? 0.20+0.26*face.y : 0.0);
		bead = 0.34;
	} else {
		float bars = stripe(fract(face.y*(k==2 ? 4.0 : 6.0)+0.5)-0.5,0.104);
		color = mix(rubber,steel,bars*(p.y>0.492 ? 0.83 : 0.26));
		float trim = min((0.5-abs(face.x-0.5))*5.0,0.5-abs(face.y-0.5));
		color = mix(color,steel,inside(trim-0.032));
		metal = 0.45;
	}
	mat3 frame = mat3(INV_VIEW_MATRIX);
	if (coastal && gloss>0.01) {
		vec3 ray = frame*reflect(-VIEW,NORMAL);
		float f = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),5.0);
		float strength = mix(mix(0.064,0.17,window),0.84,f);
		strength = OUTPUT_IS_SRGB ? sqrt(strength)*mix(0.61,0.94,window) : strength;
		lit += varnish(ray,mix(0.049,0.018,window),window>0.5)*strength*gloss;
	}
	float floor_shade = smoothstep(-0.025,0.235,p.y);
	color *= 0.46+0.54*floor_shade;
	if (coastal) {
		lit += fleet_return(frame,NORMAL,VIEW,color*(1.0-0.36*metal),bead);
	}
	ALBEDO = color;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.31;
	EMISSION = lit;
}
