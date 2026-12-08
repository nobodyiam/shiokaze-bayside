shader_type spatial;
render_mode depth_draw_never;
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/diffuse_light.gdshaderinc"
uniform float travel_m;
varying flat vec4 finish;
varying flat vec3 half_extent;
varying flat vec3 eye;
varying vec3 box;
varying flat vec3 tangent;

void vertex() {
	finish = INSTANCE_CUSTOM;
	if (finish.a==2.0 && MODEL_MATRIX[3].y>0.72) {
		finish.a = 0.0;
	}
	vec3 extent = vec3(length(MODELVIEW_MATRIX[0].xyz),
		length(MODELVIEW_MATRIX[1].xyz),length(MODELVIEW_MATRIX[2].xyz));
	tangent = MODELVIEW_MATRIX[2].xyz/extent.z;
	eye = transpose(mat3(MODELVIEW_MATRIX))*(-MODELVIEW_MATRIX[3].xyz)/extent;
	half_extent = extent*0.5;
	// The shutter sweeps a box along the tangent of the local road section.
	VERTEX.z *= 1.0+travel_m/extent.z;
	box = VERTEX*extent;
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

vec2 bounds(float x, float r, float dz, float dx) {
	if (abs(dx)<0.00001) {
		return vec2(-1e6,1e6);
	}
	float scale = dz/dx;
	return vec2(-x*scale-r*abs(scale),-x*scale+r*abs(scale));
}

void fragment() {
	// Intersect the eye ray with the X and Y slabs, starting at the shaded
	// point to retain precision. Expand the resulting Z interval by the
	// original half-depth. Its overlap with the shutter is the fraction of
	// time the ray actually hits the fitting, even at grazing angles.
	vec3 d = eye-box;
	vec2 a = bounds(box.x,half_extent.x,d.z,d.x);
	vec2 b = bounds(box.y,half_extent.y,d.z,d.y);
	vec2 z = box.z+vec2(max(a.x,b.x),min(a.y,b.y));
	float sweep = max(0.00001,travel_m);
	vec2 time = clamp((z+vec2(-half_extent.z,half_extent.z))/sweep,-0.5,0.5);
	float coverage = travel_m<0.00001 ? 1.0 : max(time.y-time.x,0.0);
	float beads = finish.a==2.0 ? 0.92 : 0.0;
	float power = finish.b*(finish.a==2.0 ? 0.15 : 1.0);
	// Average the bead return between the approaching face and its side.
	vec3 toward = sign(d.z)*tangent;
	float edge = d.z>0.0 ? z.y : z.x;
	float main = clamp((edge-sign(d.z)*half_extent.z)/sweep,time.x,time.y);
	float end = d.z>0.0 ? main-time.x : time.y-main;
	float weight = min(1.0,end/max(0.001,coverage));
	vec3 optic = normalize(mix(NORMAL,toward,weight));
	ALBEDO = COLOR.rgb;
	if (finish.a==3.0) {
		// The approach-facing lens returns light. Its steel carrier can
		// occupy most of the shutter interval on a close side pass.
		float face = weight*step(0.0,d.z);
		ALBEDO = mix(vec3(0.12,0.13,0.13),COLOR.rgb,face);
		beads = 58.0*face;
	}
	ROUGHNESS = finish.g;
	METALLIC = finish.r;
	EMISSION = portal_diffuse(ALBEDO*power,ALBEDO,s30_irradiance(mat3(INV_VIEW_MATRIX),optic,VIEW,beads));
	ALPHA = coverage;
}
