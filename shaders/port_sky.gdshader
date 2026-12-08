shader_type sky;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/port_sky_light.gdshaderinc"

global uniform vec4 port_observer;
uniform vec3 light_anchor;
uniform float wet_rows;

void sky() {
	vec3 ray = EYEDIR;
	// POSITION invalidates the entire filtered light cube each time one
	// eye replaces the other. Only the wet-road eye is below the surface.
	vec3 eye = port_observer.xyz;
	if (AT_CUBEMAP_PASS) {
		eye = light_anchor;
	} else if (length(fwidth(SCREEN_UV)*vec2(port_observer.w,wet_rows)-vec2(1.0))<0.001) {
		eye.y = -eye.y;
	}
	float far_water = 1.0-smoothstep(-0.0025,-0.0007,ray.y);
	// Beyond the water mesh, continue the reflection on a still sea.
	if (ray.y < -0.0007) {
		eye.y = -8.10-eye.y;
		ray.y = -ray.y;
	}
	vec3 c = bay_view(eye,ray);
	vec3 bay = after_dark ? vec3(0.078,0.102,0.15) : vec3(0.24,0.28,0.33);
	COLOR = port_swatch(mix(c,mix(bay,c,0.32),far_water));
}
