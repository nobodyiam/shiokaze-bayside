shader_type spatial;

uniform sampler2D patina : repeat_enable, filter_linear_mipmap_anisotropic;
global uniform bool port_night;
uniform bool work_lights = false;
uniform mat4 frame_from_world;
uniform vec3 gantry;
uniform vec3 deck;
uniform vec3 apron;
varying vec3 metres;
varying flat vec3 half_size;
varying flat vec3 axis_x;
varying flat vec3 axis_y;
varying flat vec3 axis_z;
varying vec3 world_p;
varying flat vec3 face;
varying flat float plate;

#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	half_size = 0.5*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	metres = VERTEX*2.0*half_size;
	axis_x = normalize(MODELVIEW_MATRIX[0].xyz);
	axis_y = normalize(MODELVIEW_MATRIX[1].xyz);
	axis_z = normalize(MODELVIEW_MATRIX[2].xyz);
	world_p = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	plate = INSTANCE_CUSTOM.r;
}

float wash(vec3 delta,vec3 n) {
	float distance2 = dot(delta,delta);
	float incidence = max(dot(delta,n)*inversesqrt(max(1.0,distance2)),0.0);
	return (0.085+incidence)/(1.0+distance2*0.034);
}

void fragment() {
	// Model-space metre distances keep the bevel narrow on a long plate girder.
	float radius = min(0.055,0.28*min(half_size.x,min(half_size.y,half_size.z)));
	vec3 edge = max(abs(metres)-half_size+radius,vec3(0.0));
	vec3 local_n = sign(metres)*normalize(edge+vec3(0.00001));
	NORMAL = normalize(axis_x*local_n.x+axis_y*local_n.y+axis_z*local_n.z);
	vec2 horizontal = vec2(face.z,-face.x);
	vec2 uv = abs(face.y)>0.88 ? world_p.xz : vec2(dot(world_p.xz,horizontal/max(length(horizontal),0.01)),world_p.y);
	vec3 wear = texture(patina,uv/vec2(4.0,5.5)).rgb;
	float dirt = (0.25+0.75*plate)*wear.g;
	vec3 n = abs(local_n);
	float edge_width = clamp(3.0*(1.0-max(n.x,max(n.y,n.z))),0.0,1.0)*plate;
	float chips = smoothstep(0.53,0.78,wear.b)*edge_width;
	vec3 enamel = COLOR.rgb*(0.89+0.17*wear.r);
	enamel = mix(enamel,vec3(0.31,0.22,0.17),dirt*0.25);
	ALBEDO = mix(enamel,vec3(0.39,0.39,0.35),chips*0.63);
	ROUGHNESS = clamp(0.48+0.22*wear.r+0.08*dirt-chips*0.17,0.33,0.79);
	METALLIC = 0.22+0.28*chips;
	if (work_lights) {
		vec3 p = (frame_from_world*vec4(world_p,1.0)).xyz;
		vec3 side = normalize(mat3(frame_from_world)*face);
		side.z *= sign(p.z);
		p.z = abs(p.z);
		float amber = wash(deck-p,side)*smoothstep(26.25,28.2,p.y)*1.48;
		amber += wash(apron-p,side)*(1.0-smoothstep(23.0,24.1,p.y));
		float cool = wash(gantry-p,side)*smoothstep(12.56,14.2,p.y)*(1.0-smoothstep(25.8,27.1,p.y));
		vec3 lux = amber*vec3(1.0,0.71,0.39)+cool*vec3(0.65,0.91,1.08);
		EMISSION = ALBEDO*sqrt(max(lux,vec3(0.0)))*(port_night ? 0.86 : 0.34);
	}
	cloud_surface_specular = 0.5;
}
