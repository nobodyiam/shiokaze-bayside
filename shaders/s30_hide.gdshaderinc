// The scan carries tangent slopes, roughness and valley occlusion in RGBA.
// Project in part metres so the material stays attached to the upholstery
// on the rotating wheel as well as over the curved instrument brows.
uniform sampler2D hide_grain : filter_linear_mipmap_anisotropic, repeat_enable;

vec4 leather_detail(vec3 p, vec3 n, float repeats) {
	vec3 blend = pow(abs(n),vec3(5.0));
	blend /= max(0.001,blend.x+blend.y+blend.z);
	vec3 q = p*repeats;
	vec4 x = texture(hide_grain,q.zy);
	vec4 y = texture(hide_grain,q.xz);
	vec4 z = texture(hide_grain,q.xy);
	vec3 slope = blend.x*vec3(0.0,x.g-0.5,x.r-0.5)
		+blend.y*vec3(y.r-0.5,0.0,y.g-0.5)
		+blend.z*vec3(z.r-0.5,z.g-0.5,0.0);
	vec3 relief = slope-n*dot(n,slope);
	return vec4(relief,dot(blend,vec3(x.b*x.a,y.b*y.a,z.b*z.a)));
}
