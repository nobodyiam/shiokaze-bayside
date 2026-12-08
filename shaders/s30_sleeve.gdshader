shader_type spatial;
#include "res://shaders/s30_twill.gdshaderinc"
uniform bool seam;
uniform float seam_roughness;
uniform float seam_specular;
instance uniform vec2 elbow_turn = vec2(1.0,0.0);
uniform float elbow_z;

void vertex() {
	// Both imported joints rotate about the same hinge. In the upper arm's
	// frame the first skin transform is identity and the second rotates in YZ.
	float forearm = dot(BONE_WEIGHTS,vec4(equal(BONE_INDICES,uvec4(1u))));
	vec2 cs = mix(vec2(1,0),elbow_turn,forearm);
	mat2 bend = mat2(vec2(cs.x,cs.y),vec2(-cs.y,cs.x));
	VERTEX.yz = bend*(VERTEX.yz-vec2(0,elbow_z))+vec2(0,elbow_z);
	float handedness = sign(dot(cross(NORMAL,TANGENT),BINORMAL));
	NORMAL.yz = bend*NORMAL.yz;
	TANGENT.yz = bend*TANGENT.yz;
	NORMAL = normalize(NORMAL);
	TANGENT = normalize(TANGENT);
	BINORMAL = cross(NORMAL,TANGENT)*handedness;
}
void fragment() {
	if (seam) {
		ALBEDO = dye.rgb;
		ROUGHNESS = seam_roughness;
		SPECULAR = seam_specular;
		NORMAL_MAP = vec3(0.5,0.5,1.0);
	} else {
		suit_finish(UV,NORMAL,VIEW,ALBEDO,NORMAL_MAP,ROUGHNESS,SPECULAR);
	}
}
