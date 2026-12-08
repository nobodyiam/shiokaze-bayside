#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/harbor_shadow.gdshaderinc"
#include "res://shaders/sunbreak.gdshaderinc"
uniform bool after_dark;
// XYZ gives the actual roadside source. The sign of W selects its colour.
uniform vec4 street_lamps[3];
vec3 water_light(vec3 position_m, vec3 view_ray) {
	vec3 light = port_swatch(after_dark ? vec3(0.265,0.32,0.43) : vec3(0.61,0.62,0.67));
	// Forward scattering picks out the far wheel plume as we turn into
	// the light. Filter across a few metres to soften moving shadows.
	float phase = max(0.0,(mat3(to_light)*view_ray).z);
	float through = 1.0-blocked_light(light_coord(position_m),2.2,after_dark);
	vec3 key = after_dark ? vec3(0.35,0.41,0.54) : vec3(1.56,0.94,0.44);
	light += key*pow(phase,6.0)*through*cloud_transmission(position_m,after_dark);
	for (int i=0;i<3;i++) {
		vec4 source = street_lamps[i];
		vec3 ray = source.xyz-position_m;
		vec3 tint = source.w>0.0 ? vec3(1.0,0.77,0.54) : vec3(0.73,0.87,1.0);
		light += tint*abs(source.w)*clamp(ray.y,0.0,4.6)/(12.0+dot(ray,ray));
	}
	vec3 lamp = (s30_world_to_beam*vec4(position_m,1.0)).xyz;
	if (s30_dipped_power>0.0 && lamp.z< -0.5 && lamp.z> -62.0 && abs(lamp.x)<0.84*abs(lamp.z)+s30_lamp_span) {
		float flux = s30_optic(lamp+vec3(s30_lamp_span,0,0),s30_left_depth)+s30_optic(lamp-vec3(s30_lamp_span,0,0),s30_right_depth);
		light += vec3(1.0,0.85,0.63)*min(0.75,0.15*s30_dipped_power*flux/(14.0+dot(lamp,lamp)));
	}
	return light;
}
