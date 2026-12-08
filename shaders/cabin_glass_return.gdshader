shader_type spatial;
render_mode unshaded,cull_front,depth_draw_never,fog_disabled;
#include "res://shaders/s30_screen.gdshaderinc"
global uniform bool port_night;
uniform sampler2D cabin_view : hint_screen_texture,filter_linear_mipmap,repeat_disable;
uniform sampler2D cabin_depth : hint_depth_texture,filter_nearest,repeat_disable;
// Limits in coachwork metres, enclosing the dashboard below the screen.
uniform vec3 pad_low = vec3(-0.72,0.68,-0.41);
uniform vec3 pad_high = vec3(0.72,0.95,-0.10);
varying vec3 at;
varying vec3 side;
varying mat3 shell_view;

void vertex() {
	at = VERTEX;
	side = NORMAL;
	shell_view = mat3(MODELVIEW_MATRIX);
}

// Project a distance along the reflected ray. Screen-space perspective varies
// as 1/w. Only view z is needed from the depth buffer to test an intersection.
float depth_error(float t, vec2 screen, vec2 uv_step, vec2 clip_w, vec2 view_z, vec4 depth_z,
		float far_clip, out vec2 uv) {
	uv = screen+uv_step*t/(clip_w.x+t*clip_w.y);
	if (any(lessThan(uv,vec2(0.0))) || any(greaterThan(uv,vec2(1.0)))) { return -1000.0; }
	float z = mix(far_clip,1.0,textureLod(cabin_depth,uv,0.0).r);
	float seen_z = (depth_z.x*z+depth_z.y)/(depth_z.z*z+depth_z.w);
	return seen_z-view_z.x-t*view_z.y;
}

// Reconstruct points on the source's visible face. The windscreen and the
// driver can see opposite sides of the same thin dial or metal flange.
vec3 surface_point(vec2 uv,vec2 ndc,mat4 inverse_projection,float far_clip) {
	float depth = textureLod(cabin_depth,uv,0.0).r;
	vec4 p = inverse_projection*vec4(ndc,mix(far_clip,1.0,depth),1.0);
	return p.xyz/p.w;
}

void fragment() {
	if (!front_pane(at,side)) { discard; }
	vec3 n = normalize(side);
	vec3 incident = normalize(transpose(shell_view)*VERTEX);
	vec3 ray = reflect(incident,n);
	if (ray.y>=-0.18) { discard; }
	vec4 clip = PROJECTION_MATRIX*vec4(VERTEX,1.0);
	vec2 ndc = clip.xy/clip.w;
	vec2 orient = 0.5*sign(vec2(dFdx(SCREEN_UV.x)*dFdx(ndc.x),dFdy(SCREEN_UV.y)*dFdy(ndc.y)));
	// Clip the ray to the cabin. A wheel rim in front of the pad can hide the
	// first estimate; search the bounded interval for a real depth crossing.
	vec3 inv_ray = (2.0*step(vec3(0.0),ray)-1.0)/max(abs(ray),vec3(0.00001));
	vec3 a = (pad_low-at)*inv_ray;
	vec3 b = (pad_high-at)*inv_ray;
	vec3 lo = min(a,b), hi = max(a,b);
	float start = max(0.008,max(lo.x,max(lo.y,lo.z)));
	float end = min(0.95,min(hi.x,min(hi.y,hi.z)));
	if (end<=start) { discard; }
	vec3 vray = shell_view*ray;
	vec4 projected = PROJECTION_MATRIX*vec4(vray,0.0);
	vec2 uv_step = orient*(projected.xy-ndc*projected.w);
	vec2 clip_w = vec2(clip.w,projected.w);
	vec2 view_z = vec2(VERTEX.z,vray.z);
	vec4 depth_z = vec4(INV_PROJECTION_MATRIX[2].z,INV_PROJECTION_MATRIX[3].z,
		INV_PROJECTION_MATRIX[2].w,INV_PROJECTION_MATRIX[3].w);
	vec2 uv = SCREEN_UV;
	// A thin illuminated gauge can lie between two march samples. Start on
	// the fascia and use its actual visible height for a second estimate.
	float along = clamp((mix(pad_low.y,pad_high.y,0.56)-at.y)/ray.y,start,end);
	float error = depth_error(along,SCREEN_UV,uv_step,clip_w,view_z,depth_z,CLIP_SPACE_FAR,uv);
	if (abs(error)>0.003) {
		float eye_y = at.y-(transpose(shell_view)*VERTEX).y;
		float expected_z = view_z.x+along*view_z.y;
		float seen_y = eye_y+(at.y+along*ray.y-eye_y)*(1.0+error/expected_z);
		along = clamp((seen_y-at.y)/ray.y,start,end);
		error = depth_error(along,SCREEN_UV,uv_step,clip_w,view_z,depth_z,CLIP_SPACE_FAR,uv);
	}
	if (abs(error)>0.004) {
		float previous = start;
		float last = depth_error(start,SCREEN_UV,uv_step,clip_w,view_z,depth_z,CLIP_SPACE_FAR,uv);
		along = -1.0;
		for (int i=1;i<=8;i++) {
			float t = mix(start,end,float(i)*0.125);
			float value = depth_error(t,SCREEN_UV,uv_step,clip_w,view_z,depth_z,CLIP_SPACE_FAR,uv);
			if (last*value<=0.0 || abs(value)<0.002) {
				float left = previous, right = t;
				float lval = last, rval = value;
				for (int j=0;j<3;j++) {
					float f = abs(lval)/max(0.000001,abs(lval)+abs(rval));
					along = mix(left,right,clamp(f,0.04,0.96));
					error = depth_error(along,SCREEN_UV,uv_step,clip_w,view_z,depth_z,CLIP_SPACE_FAR,uv);
					if (abs(error)<0.003) { break; }
					if (lval*error>0.0) { left=along; lval=error; } else { right=along; rval=error; }
				}
				if (abs(error)<0.010) { break; }
				along = -1.0;
			}
			last = value;
			previous = t;
		}
	}
	if (along<0.0) { discard; }
	vec3 hit = at+ray*along;
	vec3 margin = min(hit-pad_low,pad_high-hit);
	float confidence = (1.0-smoothstep(0.003,0.010,abs(error)))
		*smoothstep(0.0,0.014,min(margin.x,min(margin.y,margin.z)));
	vec2 edge = min(uv,1.0-uv);
	confidence *= smoothstep(0.0,0.020,min(edge.x,edge.y));
	if (confidence<0.003) { discard; }
	vec2 step_uv = 1.0/vec2(textureSize(cabin_depth,0));
	vec2 sample_ndc = ndc+(uv-SCREEN_UV)/orient;
	vec3 source = surface_point(uv,sample_ndc,INV_PROJECTION_MATRIX,CLIP_SPACE_FAR);
	vec3 px = surface_point(uv+vec2(step_uv.x,0),sample_ndc+vec2(step_uv.x/orient.x,0),INV_PROJECTION_MATRIX,CLIP_SPACE_FAR)-source;
	vec3 py = surface_point(uv+vec2(0,step_uv.y),sample_ndc+vec2(0,step_uv.y/orient.y),INV_PROJECTION_MATRIX,CLIP_SPACE_FAR)-source;
	// At a hood or wheel silhouette the adjacent pixel can be on the road
	// metres away. Use the other neighbour on that axis if it is nearer.
	if (abs(px.z)>0.004) {
		vec3 other = source-surface_point(uv-vec2(step_uv.x,0),sample_ndc-vec2(step_uv.x/orient.x,0),INV_PROJECTION_MATRIX,CLIP_SPACE_FAR);
		if (abs(other.z)<abs(px.z)) { px=other; }
	}
	if (abs(py.z)>0.004) {
		vec3 other = source-surface_point(uv-vec2(0,step_uv.y),sample_ndc-vec2(0,step_uv.y/orient.y),INV_PROJECTION_MATRIX,CLIP_SPACE_FAR);
		if (abs(other.z)<abs(py.z)) { py=other; }
	}
	vec3 normal = cross(px,py);
	normal *= sign(dot(normal,-source))/max(length(normal),1e-14);
	confidence *= smoothstep(0.0,0.07,dot(normal,-vray));
	// Unpolarised Fresnel for air/glass, including the second outer surface
	// of a laminated pane whose interlayer is index-matched to the glass.
	float ci = clamp(abs(dot(incident,n)),0.001,1.0);
	float ct = sqrt(1.0-(1.0-ci*ci)/(1.52*1.52));
	vec2 f = vec2((ci-1.52*ct)/(ci+1.52*ct),(1.52*ci-ct)/(1.52*ci+ct));
	float one = 0.5*dot(f,f);
	// With the eye focused on the road, the nearby virtual dash image is
	// out of focus. Map the pupil footprint back into the source image.
	float virtual_range = length(VERTEX)+along;
	float source_z = max(0.10,-(view_z.x+along*view_z.y));
	float pupil_radius = port_night ? 0.00225 : 0.00165;
	float diameter_px = abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y*pupil_radius*(1.0-virtual_range/40.0)/source_z;
	ALBEDO = textureLod(cabin_view,uv,max(0.70,log2(max(1.0,diameter_px)))).rgb;
	ALPHA = confidence*2.0*one/(1.0+one);
}
