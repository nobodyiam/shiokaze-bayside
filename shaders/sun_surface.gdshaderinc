#include "res://shaders/sunbreak.gdshaderinc"
// Keep the shadow map and spotlight attenuation. Only the directional
// light needs a correction from the driver's cloud cover to the receiver's.
global uniform vec2 port_key_fraction;
varying float cloud_surface_specular;
varying vec4 sun_path_uv;

void light() {
	float nl = max(dot(NORMAL,LIGHT),0.0);
	if (nl>0.0) {
		float power = ATTENUATION;
		if (LIGHT_IS_DIRECTIONAL && port_front.z>0.01) {
			float beam = cloud_beam(sun_path_uv,port_key_fraction.y>0.5);
			power *= mix(0.075,1.0,beam)/max(0.075,port_key_fraction.x);
		}
		vec3 half_dir = normalize(VIEW+LIGHT);
		float nv = max(dot(NORMAL,VIEW),0.0001);
		float nh = max(dot(NORMAL,half_dir),0.0);
		float lh = clamp(dot(LIGHT,half_dir),0.0,1.0);
		float fd90 = 2.0*ROUGHNESS*lh*lh-0.5;
		float burley = (1.0+fd90*pow(1.0-nl,5.0))*(1.0+fd90*pow(1.0-nv,5.0));
		vec3 irradiance = LIGHT_COLOR*(power*nl/PI);
		DIFFUSE_LIGHT += irradiance*burley;
		float alpha = max(ROUGHNESS*ROUGHNESS,0.008);
		float a2 = alpha*alpha;
		float den = (1.0-nh*nh)+a2*nh*nh;
		float smith = nl*sqrt(nv*nv*(1.0-a2)+a2)+nv*sqrt(nl*nl*(1.0-a2)+a2);
		vec3 f0 = mix(vec3(0.16*cloud_surface_specular*cloud_surface_specular),ALBEDO,METALLIC);
		vec3 fresnel = f0+(1.0-f0)*pow(1.0-lh,5.0);
		SPECULAR_LIGHT += irradiance*fresnel*SPECULAR_AMOUNT*(0.5*a2/max(0.00000001,den*den*smith));
	}
}
