shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, fog_disabled;
#include "res://shaders/dock_probes.gdshaderinc"
#include "res://shaders/following_beam.gdshaderinc"
uniform vec4 enamel : source_color;
uniform bool glazing;
uniform sampler2D bead_field : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float water_film = 0.0;
#include "res://shaders/s30_runoff.gdshaderinc"
varying vec3 body_position;
varying vec3 body_normal;
void vertex() {
	body_position = VERTEX;
	body_normal = NORMAL;
	world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world_position);
	// The bead field is fixed to each body panel. Its mip chain integrates small
	// drops into a smooth lobe at race distance instead of flickering specks.
	vec3 up_local = normalize(body_normal);
	vec3 u_axis = abs(up_local.x)>0.78 ? vec3(0,0,1) : vec3(1,0,0);
	u_axis = normalize(u_axis-up_local*dot(u_axis,up_local));
	vec3 v_axis = normalize(cross(up_local,u_axis));
	vec2 wet_uv = vec2(dot(body_position,u_axis),dot(body_position,v_axis));
	vec3 drops = texture(bead_field,wet_uv/0.32).rgb;
	vec3 slope = mat3(MODEL_MATRIX)*(u_axis*(drops.r-0.5)+v_axis*(drops.g-0.5));
	vec3 wet_n = normalize(n+slope*water_film*(glazing ? 1.4 : 0.78));
	float bead_cover = drops.b*water_film*0.42;
	vec4 stream = vec4(0.0);
	if (glazing && front_pane(body_position,up_local)) {
		stream = front_water(body_position,water_film);
		vec3 drop = mat3(MODEL_MATRIX)*(u_axis*(stream.x*screen_hand)+screen_rise*stream.y);
		wet_n = normalize(n+drop);
		bead_cover = stream.z;
	} else if (glazing && door_pane(body_position,up_local)) {
		vec2 chart = door_chart(body_position);
		float film = body_position.x<0.0 ? side_film.x : side_film.y;
		float lod = max(0.0,log2(max(0.0007,length(fwidth(chart))*0.53)*2075.0));
		vec4 water = pane_water(chart,film,1.0,lod,true,true,true);
		vec3 drop = vec3(0,water.y,water.x);
		wet_n = normalize(n+mat3(MODEL_MATRIX)*(drop-up_local*dot(drop,up_local)));
		stream = vec4(water.xyz,film);
		bead_cover = water.z;
	}
	vec3 ray = reflect(-eye,n);
	vec3 bead_ray = reflect(-eye,wet_n);
	float s = dot(world_position.xz-portal.xz,road_forward);
	float cover = dock_enclosure(s,tunnel_length);
	vec3 lamp = vec3(0.0);
	if (cover>0.0) {
		lamp = mix(ceiling_reflection(ray,s,glazing ? 0.013 : 0.048),
			ceiling_reflection(bead_ray,s,0.045),bead_cover);
	}
	vec3 port = vec3(0.0);
	float weight = 1.0;
	if (cover<1.0) {
		ray = normalize(mix(ray,bead_ray,bead_cover));
		vec4 nearby = dock_probe(ray,s,glazing ? 0.65 : 1.45);
		port = nearby.rgb;
		weight = nearby.a;
	}
	float facing = clamp(dot(n,eye),0.0,1.0);
	float grazing = pow(1.0-facing,5.0);
	float fresnel = glazing ? mix(0.079,1.0,grazing) : mix(0.085,0.83,grazing);
	vec3 room = cover>0.0 ? vault_reflection(ray,s) : vec3(0.0);
	vec3 reflection = mix(port,room,cover)+lamp;
	if (glazing) {
		// The hatch is smoked, the windshield and quarter lights are clearer.
		float hatch = smoothstep(0.78,0.87,body_position.z)*smoothstep(0.60,0.75,up_local.y);
		float transmission = exp(-(mix(0.27,0.57,hatch)+0.42*stream.z)/max(0.36,facing));
		float opacity = 1.0-transmission*(1.0-fresnel);
		vec3 tint = vec3(0.023,0.046,0.052)*mix(1.0,0.61,cover);
		vec3 return_light = reflection*fresnel;
		if (OUTPUT_IS_SRGB) {
			// Compatibility blends onto the dark cabin in display space.
			// Approximate linear addition around the transmitted black level.
			float behind = transmission*mix(port_night ? 0.078 : 0.132,0.025,cover);
			return_light = sqrt(reflection*reflection*fresnel+behind*behind)-behind;
		}
		vec3 radiance = return_light+tint*(opacity-fresnel);
		float glint = stream.z*max(0.0,stream.y-0.27*stream.x);
		radiance += (0.014*stream.w+0.11*stream.z+0.59*glint)
			*(reflection*0.62+(port_night ? vec3(0.18,0.27,0.34) : vec3(0.68,0.65,0.57)));
		opacity = max(opacity,min(0.96,max(radiance.r,max(radiance.g,radiance.b))));
		vec3 color = radiance/max(0.001,opacity);
		if (hatch>0.2) {
			float width = max(fwidth(body_position.x),0.0006);
			float line = abs(fract(body_position.x/0.092+0.5)-0.5)*0.092;
			float wire = (1.0-smoothstep(0.00042,width*0.55+0.00042,line))*min(1.0,0.0011/width);
			color = mix(color,vec3(0.18,0.099,0.06)+0.46*color,wire);
			opacity += (1.0-opacity)*wire;
		}
		ALBEDO = color;
		ALPHA = opacity;
	} else {
		// The direct PBR pass supplies the enamel colour and the broad highlight.
		float strength = fresnel*mix(weight,1.0,cover);
		float hot = max(lamp.r,max(lamp.g,lamp.b));
		vec3 varnish = reflection*strength;
		if (OUTPUT_IS_SRGB) {
			vec3 outside = port_night ? vec3(0.023,0.038,0.073) : vec3(0.049,0.077,0.153);
			vec3 base = mix(outside,vec3(0.014,0.028,0.074),cover)*(1.0-fresnel);
			vec3 shine = sqrt(reflection*reflection*strength+base*base)-base;
			varnish = mix(varnish,shine,mix(0.78,0.84,cover));
		}
		float exterior = max(smoothstep(1.73,1.96,body_position.z),smoothstep(0.68,0.77,abs(body_position.x)));
		if (fleet_size>0 && exterior>0.0) {
			varnish += exterior*following_beam(world_position,n,eye,enamel.rgb*0.37,0.32);
		}
		float opacity = clamp(max(strength*(1.0+hot),max(varnish.r,max(varnish.g,varnish.b))),0.0,0.96);
		ALBEDO = varnish/max(0.001,opacity);
		ALPHA = opacity;
	}
}
