// The GL scene stores the working colors of these materials in sRGB. Add
// independent diffuse returns in linear light before the camera's film curve.
vec3 portal_diffuse(vec3 lit,vec3 pigment,vec3 irradiance) {
	if (irradiance==vec3(0.0)) { return lit; }
	if (OUTPUT_IS_SRGB) {
		vec3 linear_lit = mix(lit/12.92,pow((lit+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),lit));
		vec3 albedo = mix(pigment/12.92,pow((pigment+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),pigment));
		vec3 radiance = linear_lit+albedo*irradiance;
		return mix(12.92*radiance,1.055*pow(radiance,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),radiance));
	}
	return lit+pigment*irradiance;
}
