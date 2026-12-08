#include "res://shaders/headlamp_field.gdshaderinc"
varying vec3 s30_lamp_space;

// Squared chord length approximates squared observation angle at small
// separations. A narrow central return sits over a broader scattering lobe.
float s30_retro(vec3 from_lamp, vec3 eye, vec3 normal) {
	vec3 toward = -normalize(from_lamp);
	vec3 chord = eye-toward;
	float angle2 = dot(chord,chord);
	float core = 1.0/(1.0+780.0*angle2);
	float lobe = 0.86*core*core+0.14/(1.0+82.0*angle2);
	return lobe*smoothstep(0.0,0.026,dot(toward,normal));
}

vec3 s30_irradiance(mat3 view_to_world, vec3 normal, vec3 view, float beads) {
	vec3 p = s30_lamp_space;
	float ahead = -p.z;
	float throw_m = mix(86.0,s30_depth_far,s30_main_beam);
	if (s30_dipped_power<=0.0 || ahead<=0.18 || ahead>=(beads>0.0 ? s30_depth_far : throw_m) || abs(p.x)>0.88*ahead+s30_lamp_span || abs(p.y)>0.43*ahead) {
		return vec3(0);
	}
	vec3 l = p+vec3(s30_lamp_span,0,0), r=p-vec3(s30_lamp_span,0,0);
	vec2 flux = vec2(s30_optic(l,s30_left_depth),s30_optic(r,s30_right_depth))*s30_dipped_power;
	vec3 toward = -normalize(p);
	mat3 beam_from_view = mat3(s30_world_to_beam)*view_to_world;
	vec3 n = beam_from_view*normal;
	float response = (flux.x+flux.y)*max(dot(n,toward),0.0)*(1.0-smoothstep(0.71*throw_m,throw_m,ahead));
	if (beads>0.0) {
		vec3 eye = beam_from_view*view;
		float visible_range = 1.0-smoothstep(0.75*s30_depth_far,s30_depth_far,ahead);
		response += beads*visible_range*dot(flux,vec2(s30_retro(l,eye,n),s30_retro(r,eye,n)));
	}
	return vec3(1.0,0.85,0.65)*response/(14.0+dot(p,p));
}

vec3 s30_surface(mat3 view_to_world, vec3 normal, vec3 view, vec3 base, float beads) {
	return base*s30_irradiance(view_to_world,normal,view,beads);
}
