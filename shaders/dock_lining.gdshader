shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
#include "res://shaders/dock_lamps.gdshaderinc"

varying vec3 local_position;
uniform float length_m;
uniform float travel_m;
#include "res://shaders/portal_irradiance.gdshaderinc"
uniform sampler2D concrete_scan : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
#include "res://shaders/s30_dipped.gdshaderinc"
void vertex() {
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	local_position = VERTEX;
}

void fragment() {
	float s = -local_position.z;
	float height = local_position.y;
	float ceiling = smoothstep(3.50,3.56,height);
	float span = length(vec2(travel_m,fwidth(s)));
	float y = height-0.52;
	float x = s+mod(floor(y/0.166),2.0)*0.24;
	float grout = max(dock_aperture(x,0.48,0.005,span),dock_aperture(y,0.166,0.005,fwidth(y)));
	vec2 tile = floor(vec2(x/0.48,y/0.166));
	float panel = fract(sin(dot(tile,vec2(23.53,79.7)))*1849.12)-0.5;
	panel *= 1.0-smoothstep(0.05,0.49,max(span,3.0*fwidth(y)));
	float cast = texture(concrete_scan,UV*vec2(0.25,0.36)).r;
	float runoff = texture(concrete_scan,vec2(s*0.16,UV.y*0.038)).g;
	float course = dock_aperture(s,10.0,0.024,span);
	float joint = abs(mod(s+5.0,10.0)-5.0);
	float leaks = exp(-joint*2.9)*runoff;
	float dirt = exp(-max(y,0.0)*1.88)*(0.29+0.75*runoff);
	vec3 porcelain = vec3(0.61,0.59,0.53)*(1.0+0.095*panel-0.59*grout-dirt);
	vec3 vault = vec3(0.27,0.273,0.26)*(0.58+1.08*cast);
	float stripe = 1.0-smoothstep(0.075,0.09,abs(y-0.747));
	stripe += 0.78*(1.0-smoothstep(0.010,0.02,abs(y-0.907)));
	porcelain *= mix(vec3(1.0),vec3(0.16,0.47,0.56),stripe);
	porcelain = mix(porcelain,vault,ceiling)*(1.0-0.59*course-0.34*leaks);
	float d = dock_lamp_distance(s);
	float spread = exp(-d*d / 67.0) * (0.72 + 0.28 * smoothstep(0.0, 4.5, height));
	vec3 light = vec3(0.14,0.14,0.16)+dock_lamp_color(s)*spread*0.47;
	float lateral = abs(local_position.x);
	float q = length(vec2(lateral-5.87,height-5.34));
	float indirect = 0.43/(0.72+q*0.56);
	light += shoulder_color(s)*indirect*(0.72+0.40*shoulder_lens(s,span+q*1.6));
	light += refuge_wash(local_position.x,s)*exp(-abs(height-2.7)*0.42);
	// Darken the vault under the fan hangers, the tray, and the cable runs.
	float dz = max(min(abs(s-86.0),abs(s-212.0))-2.6,0.0);
	float dx = lateral-1.28;
	float fan_shadow = 0.68*exp(-dx*dx*0.87-dz*dz*1.2);
	float cables = exp(-abs(lateral-3.52)*5.9);
	light *= 1.0-ceiling*(fan_shadow+cables*0.46);
	light *= 1.0-0.54*exp(-abs(height-3.56)*8.5);
	light *= mix(0.62,1.0,smoothstep(0.36,1.5,height));
	ALBEDO = porcelain * 0.23;
	EMISSION = porcelain * light;
	if (min(s,length_m-s)<96.0) {
		vec4 flux = portal_irradiance(s,length_m,UV2.x,UV2.y);
		EMISSION = portal_diffuse(EMISSION,porcelain,flux.rgb+portal_direct*flux.a);
	}
	float penumbra = shoulder_lens(s,span+0.75)*exp(-q*q/0.51);
	EMISSION += shoulder_color(s)*penumbra*0.29;
	// The opposite lamp bank glints in the glazed tiles. Slightly different
	// firing angles break up the highlight. At speed the faces blend together.
	vec3 view_local = transpose(mat3(MODEL_MATRIX))*(mat3(INV_VIEW_MATRIX)*VIEW);
	float angle = atan(-view_local.y,max(abs(view_local.x),0.002));
	float miss = angle - atan((5.34-height)/12.95) + 0.065*panel;
	float hit = s+12.95*view_local.z/max(abs(view_local.x),0.001);
	float glint = exp(-miss*miss*70.0)*(0.18+0.06*panel)*(1.0-0.86*grout);
	EMISSION += (1.0-ceiling)*shoulder_color(hit)*glint*dock_enclosure(hit,length_m);
	ROUGHNESS = mix(0.37+0.14*panel+dirt+0.21*grout,0.87,ceiling);
	EMISSION += s30_surface(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,ALBEDO,0.0);
}

void light() {
	// Sun and moon are integrated into the measured aperture field. The
	// work lamps can still light an opaque panel locally.
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR*ATTENUATION*max(0.0,dot(NORMAL,LIGHT))/PI;
	}
}
