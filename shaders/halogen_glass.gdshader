shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_back,shadows_disabled;
#include "res://shaders/dipped_distribution.gdshaderinc"
#include "res://shaders/sealed_beam.gdshaderinc"
uniform int lamp_model; // 0 S30, 1 964, 2 R32
uniform float main_beam;
varying vec3 p;
varying vec3 body_eye;

void vertex() {
	p = VERTEX;
	body_eye = transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
}

void fragment() {
	if (p.z>-1.35) { discard; }
	vec3 sight = normalize(body_eye-p);
	float handed = sign(p.x);
	float forward = max(0.0,-sight.z);
	float in_beam = dipped_aperture(sight);
	float main_return = main_beam*step(0.0,-sight.z)*main_distribution(sight.xy/max(0.001,-sight.z));
	float light;
	if (lamp_model==2) {
		// Both projectors sit behind the same rectangular cover.
		vec2 lens = vec2(abs(p.x)-0.639,p.y-0.556)/0.050;
		vec2 bulb = lens+vec2(handed*sight.x,sight.y)*0.34;
		float dist = length(bulb);
		float ring = exp(-85.0*(dist-0.78)*(dist-0.78));
		float pupil = exp(-3.3*dot(bulb,bulb));
		light = (0.32*ring+pupil)*(0.35*forward+4.1*in_beam);
		vec2 inner = bulb-vec2(-0.156/0.050,0);
		light += exp(-3.3*dot(inner,inner))*main_return*4.1;
	} else {
		in_beam = mix(in_beam,0.38*in_beam,main_beam)+main_return;
		bool z = lamp_model==0;
		vec3 centre = vec3(handed*(z?0.626:0.636),z?0.636:0.690,z?-1.825:-1.673);
		float tilt = z ? 0.25 : 0.53;
		vec3 axis = normalize(vec3(handed*0.045,sin(tilt),-cos(tilt)));
		vec3 across = normalize(vec3(1,0,0)-axis*axis.x);
		vec3 up = cross(across,axis);
		vec2 point = vec2(dot(p-centre,across),dot(p-centre,up));
		if (z) {
			if (dot(p-centre,axis)<0.013) { discard; }
			vec3 incoming = -vec3(dot(sight,across),dot(sight,up),dot(sight,axis));
			light = sealed_return(point,incoming,in_beam,forward,main_beam);
		} else {
			vec2 lens = point/0.133;
			vec2 bulb = lens+0.48*vec2(sight.x,sight.y);
			float phase = lens.x*12.0;
			float ribs = 0.5+0.5*cos(TAU*phase)*(1.0-smoothstep(0.16,0.68,fwidth(phase)));
			float filament = exp(-7.6*bulb.x*bulb.x-31.0*bulb.y*bulb.y);
			float rim = length(bulb)-0.67;
			float bowl = (0.14+0.56*ribs*ribs)*(0.75+0.42*exp(-104.0*rim*rim));
			float glass = 1.0-smoothstep(0.88,1.02,length(lens));
			light = glass*(bowl+1.63*filament)*(0.78*forward*forward+3.45*in_beam);
		}
	}
	ALBEDO = vec3(1.0,0.81,0.55)*light;
	ALPHA = 1.0;
}
