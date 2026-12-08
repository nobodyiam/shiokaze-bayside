shader_type spatial;
render_mode unshaded,cull_front,depth_draw_never,fog_disabled;
uniform sampler2D road_view : hint_screen_texture,filter_linear_mipmap,repeat_disable;
uniform sampler2D road_depth : hint_depth_texture,filter_nearest,repeat_disable;
uniform float water_film;
uniform bool moving_drops = true;
#include "res://shaders/s30_runoff.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// The border fallback below only samples the captured scene. Declaring the
// unused port probes can displace the depth sampler on 16-unit GL hardware.
global uniform bool port_night;
#else
#include "res://shaders/dock_probes.gdshaderinc"
#endif
varying vec3 at;
varying vec3 side;
varying mat3 shell_view;

void vertex() {
	at = VERTEX;
	side = NORMAL;
	shell_view = mat3(MODELVIEW_MATRIX);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	world_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
#endif
}

vec2 pupil_offset(vec3 axis, vec3 ray, vec3 n, bool door) {
	vec3 step_m = axis-ray*dot(axis,n)/max(0.12,dot(ray,n));
	return door ? step_m.zy : vec2(step_m.x*screen_hand,dot(step_m,screen_rise));
}

float inside_frame(vec2 uv) {
	vec2 margin = min(uv,1.0-uv);
	return smoothstep(0.0,0.014,min(margin.x,margin.y));
}

vec3 bead_radiance(vec3 water_ray, vec3 n_out, vec3 position_view, vec2 uv, vec2 uv_scale,
		vec2 ndc, mat4 projection, mat4 inverse_projection, mat3 view_world, float far_clip, float spread, float image_scale) {
	float facing = max(0.0,dot(water_ray,n_out));
	float k = 1.0-1.333*1.333*(1.0-facing*facing);
	float band = max(0.004,spread*1.4);
	float transmitted = smoothstep(-band,band,k);
	vec3 trim = port_night ? vec3(0.021,0.025,0.032) : vec3(0.068,0.073,0.079);
	if (transmitted<0.001) { return trim; }
	float ca = sqrt(max(0.001,k));
	vec3 out_ray = normalize(1.333*(water_ray-facing*n_out)+ca*n_out);
	float rs = (1.333*facing-ca)/max(0.001,1.333*facing+ca);
	float rp = (facing-1.333*ca)/max(0.001,facing+1.333*ca);
	float fresnel = 0.5*(rs*rs+rp*rp);
	vec4 clip = projection*vec4(out_ray,0.0);
	vec2 far_uv = uv+uv_scale*(clip.xy/max(0.001,clip.w)-ndc);
	float available = inside_frame(far_uv)*step(0.01,clip.w);
	vec2 sample_uv = far_uv;
	float span = 1.0;
	// A blade just past the glass subtends a very different angle from a
	// distant lamp. Test this near hit before looking into the far scene.
	float direct_depth = textureLod(road_depth,uv,0.0).r;
	vec4 straight = inverse_projection*vec4(0,0,mix(far_clip,1.0,direct_depth),1.0);
	float z = straight.z/max(0.00001,straight.w);
	float t = (z-position_view.z)/min(-0.001,out_ray.z);
	bool near_hit = false;
	if (direct_depth>0.0 && t>=-0.004 && t<2.6 && out_ray.z< -0.02) {
		clip = projection*vec4(position_view+max(0.0,t)*out_ray,1.0);
		vec2 candidate = uv+uv_scale*(clip.xy/clip.w-ndc);
		float depth = textureLod(road_depth,candidate,0.0).r;
		vec4 hit = inverse_projection*vec4(0,0,mix(far_clip,1.0,depth),1.0);
		if (inside_frame(candidate)>0.0 && abs(hit.z/max(hit.w,0.00001)-z)<0.019+0.07*t) {
			sample_uv = candidate;
			available = inside_frame(sample_uv);
			span = clamp((z-position_view.z)/min(-0.001,z),0.0,1.0);
			near_hit = true;
		}
	}
	if (!near_hit && available>0.0) {
		float depth = textureLod(road_depth,far_uv,0.0).r;
		vec4 hit = inverse_projection*vec4(0,0,mix(far_clip,1.0,depth),1.0);
		z = hit.z/max(0.00001,hit.w);
		t = (z-position_view.z)/min(-0.001,out_ray.z);
		if (t>0.0 && depth>0.0) {
			clip = projection*vec4(position_view+t*out_ray,1.0);
			sample_uv = uv+uv_scale*(clip.xy/clip.w-ndc);
			available *= inside_frame(sample_uv);
			span = clamp((z-position_view.z)/min(-0.001,z),0.0,1.0);
		} else if (depth>0.0) {
			available = 0.0;
		}
	}
	float lod = max(0.0,log2(max(1.0,image_scale*span*spread*0.52/max(0.40,ca))));
	vec3 seen = vec3(0.0);
	if (available<1.0) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		// Keep the refraction pass within Compatibility's screen/depth
		// sampler budget. Extend the nearest visible border into its fringe.
		vec2 border = clamp(far_uv,vec2(0.007),vec2(0.993));
		float distance_out = length(far_uv-border);
		vec3 edge = textureLod(road_view,border,lod+4.0*distance_out).rgb;
		seen = mix(edge,trim,smoothstep(0.01,0.22,distance_out));
#else
		vec3 ray = view_world*out_ray;
		float station = dot(world_position.xz-portal.xz,road_forward);
		float cover = dock_enclosure(station,tunnel_length);
		if (cover<1.0) { seen += (1.0-cover)*dock_probe(ray,station,clamp(lod-1.6,0.1,5.0)).rgb; }
		if (cover>0.0) { seen += cover*(vault_reflection(ray,station)+ceiling_reflection(ray,station,0.026)); }
#endif
	}
	if (available>0.0) { seen = mix(seen,textureLod(road_view,sample_uv,lod).rgb,available); }
	return mix(trim,seen,transmitted*(1.0-fresnel));
}

void fragment() {
	bool door = door_pane(at,side);
	if (!door && !front_pane(at,side)) { discard; }
	vec3 n = normalize(side);
	if (door ? n.x*at.x<0.0 : dot(n,screen_out())<0.0) { n = -n; }
	vec3 across = door ? vec3(0,0,1)-n*n.z : normalize(vec3(1,0,0)-n*n.x)*screen_hand;
	vec3 rise = door ? vec3(0,1,0)-n*n.y : cross(across,n)*screen_hand;
	vec3 incident = normalize(VERTEX);
	vec3 ray_local = transpose(shell_view)*incident;
	vec2 p = door ? door_chart(at) : pane_chart(at);
	float film = door ? (at.x<0.0 ? side_film.x : side_film.y) : water_film;
	float pixel = max(0.0007,0.53*length(fwidth(p)));
	float pupil = port_night ? 0.00225 : 0.00165;
	vec2 dx = pupil*pupil_offset(transpose(shell_view)[0],ray_local,n,door);
	vec2 dy = pupil*pupil_offset(transpose(shell_view)[1],ray_local,n,door);
	vec4 projected = PROJECTION_MATRIX*vec4(VERTEX,1.0);
	vec2 ndc = projected.xy/projected.w;
	vec2 uv_scale = 0.5*sign(vec2(dFdx(SCREEN_UV.x)*dFdx(ndc.x),dFdy(SCREEN_UV.y)*dFdy(ndc.y)));
	vec4 chart = door ? side_chart : drop_chart;
	vec2 chart_uv = (p-chart.xy)*chart.zw;
	float area = max(max(length(dx),length(dy)),pixel);
	// A moving drop already contains its current swept shape. Only pinned
	// beads need the time since either blade last crossed this point.
	bool fine_near = film>0.011 && textureLod(pinned_beads,bead_uv(bead_tile(p)),max(0.0,log2(3.2*area*2075.0))).b>0.001;
	bool large_near = door ? (area>0.0095 || texture(side_drops,chart_uv).b>0.01)
		: moving_drops && (area>0.0095 || texture(screen_drops,chart_uv).b>0.01);
	if (!fine_near && !large_near) { discard; }
	float rain_since = 1.0;
	if (fine_near && !door) {
		rain_since = min(rain_age(p,driver_wipe,pixel),rain_age(p,passenger_wipe,pixel));
		fine_near = rain_since>0.012;
		if (!fine_near && !large_near) { discard; }
	}
	vec3 water_ray = refract(incident,-normalize(shell_view*n),1.0/1.333);
	// Integrate coverage and the outgoing ray distribution across the eye's
	// pupil. Its variance controls the angular footprint in the scene image.
	float map_lod = max(0.0,log2(max(pixel,0.37*max(length(dx),length(dy)))*2075.0));
	vec2 slope = vec2(0);
	float square = 0.0;
	float covered = 0.0;
	for (int i=0;i<7;i++) {
		float a = float(i)*1.04719755+0.36;
		vec2 tap = i==6 ? p : p+0.77*(dx*cos(a)+dy*sin(a));
		vec4 bead = pane_water(tap,film,rain_since,map_lod,fine_near,large_near,door);
		slope += bead.z*bead.xy;
		square += bead.z*bead.w;
		covered += bead.z;
	}
	if (covered<0.009) { discard; }
	slope /= covered;
	float spread = sqrt(max(0.0,square/covered-dot(slope,slope)));
	vec3 outer = normalize(shell_view*(n+across*slope.x+rise*slope.y));
	ALBEDO = bead_radiance(water_ray,outer,VERTEX,SCREEN_UV,uv_scale,ndc,
		PROJECTION_MATRIX,INV_PROJECTION_MATRIX,mat3(INV_VIEW_MATRIX),CLIP_SPACE_FAR,
		spread,0.5*VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]));
	ALPHA = covered/7.0;
}
