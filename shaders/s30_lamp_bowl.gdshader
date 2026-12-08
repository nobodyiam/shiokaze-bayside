shader_type spatial;
render_mode unshaded,cull_back;
#include "res://shaders/dock_probes.gdshaderinc"
#include "res://shaders/sealed_beam.gdshaderinc"
uniform sampler2D beads : filter_linear_mipmap,repeat_enable;
uniform float water_film;
varying vec3 local;
varying vec3 body_eye;
void vertex() {
	local = VERTEX;
	body_eye = transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	float side = sign(local.x);
	vec3 centre = vec3(side*0.626,0.636,-1.825);
	vec3 axis = normalize(vec3(side*0.045,sin(0.25),-cos(0.25)));
	vec3 u = normalize(vec3(1,0,0)-axis*axis.x);
	mat3 basis = mat3(u,cross(u,axis),axis);
	vec3 p = transpose(basis)*(local-centre);
	vec3 eye = normalize(transpose(basis)*(body_eye-local));
	vec2 cover = p.xy+eye.xy*(0.032-p.z)/max(0.16,eye.z);
	float blur = max(length(dFdx(cover)),length(dFdy(cover)))/LENS_R;
	float detail = 1.0-smoothstep(0.024,0.125,blur);
	vec3 n1,n2;
	prism_normals(cover,detail,n1,n2);
	vec3 water = texture(beads,cover/0.258).rgb;
	n1 = normalize(n1+vec3(water.xy-0.5,0.0)*water_film*0.48);
	vec3 inside = refract(refract(-eye,n1,1.0/1.51),n2,1.51);
	vec3 n = normalize(vec3(-p.xy,2.0*BOWL_F));
	vec3 mirror = reflect(inside,n);
	// A ray which meets the wall of the bucket or the black shield cannot
	// return the bright sky. The missed aperture darkens the outer annulus.
	vec3 exit_p = p+mirror*(0.019-p.z)/max(0.055,mirror.z);
	float mouth = (1.0-smoothstep(0.126,0.137,length(exit_p.xy)))*smoothstep(0.02,0.14,mirror.z);
	float hit = (BOWL_BACK+BOWL_F+0.016-p.z)/max(0.055,mirror.z);
	float shield = hit>0.0 ? smoothstep(0.009,0.013,length(p.xy+hit*mirror.xy)) : 1.0;
	vec3 f1,f2;
	prism_normals(exit_p.xy,detail,f1,f2);
	vec3 returned = refract(refract(mirror,-f2,1.0/1.51),-f1,1.51);
	float transmission = smoothstep(0.1,0.75,dot(returned,returned))*mouth*shield;
	vec3 ray = normalize(mat3(MODEL_MATRIX)*basis*(returned+vec3(0,0,0.0001)));
	float s = dot(world_position.xz-portal.xz,road_forward);
	float enclosed = dock_enclosure(s,tunnel_length);
	float lod = clamp(log2(max(1.0,length(fwidth(ray))*108.0)),1.6,5.6);
	vec3 incident = vec3(0.0);
	if (enclosed<1.0) { incident = (1.0-enclosed)*dock_probe(ray,s,lod).rgb; }
	if (enclosed>0.0) { incident += enclosed*vault_reflection(ray,s)+ceiling_reflection(ray,s,0.063); }
	vec3 steel = vec3(0.036,0.040,0.043);
	ALBEDO = steel+transmission*(vec3(0.056,0.062,0.067)+0.87*incident);
}
