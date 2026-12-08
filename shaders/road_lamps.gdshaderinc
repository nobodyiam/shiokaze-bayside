// Fixed road luminaires. Each row gives the candidate indices, aperture
// positions, and measured housing dimensions in road/world coordinates.
uniform sampler2D mast_apertures : filter_nearest,repeat_disable;
uniform float mast_power;
uniform sampler2D mast_shapes : filter_linear,repeat_disable;
uniform int mast_count;
uniform vec4 mast_casters[14]; // body tilt, sprung height, vehicle silhouette
#include "res://shaders/lamp_aperture.gdshaderinc"
// Signed silhouette distances from the actual body, glass openings, wheels
// and freight box. Each of the four neighbouring light directions has
// its own projected ray coordinate; interpolating UVs would move the car.
float mast_outline(int az,int elevation,int model,vec3 p,float gate) {
	float angle = TAU*float(az)/32.0;
	float tilt = radians(4.0+86.0*float(elevation)/7.0);
	vec2 back = vec2(sin(angle),cos(angle));
	vec2 local = vec2(dot(p.xz,vec2(back.y,-back.x)),sin(tilt)*dot(p.xz,back)-cos(tilt)*p.y)/gate;
	if (max(abs(local.x),abs(local.y))>=0.5) { return 0.5; }
	vec2 tile = vec2(ivec2(az%32,elevation+model*8));
	vec2 uv = (tile+clamp(local+0.5,vec2(0.5/64.0),vec2(1.0-0.5/64.0)))/(vec2(textureSize(mast_shapes,0))/64.0);
	return textureLod(mast_shapes,uv,0.0).r-0.5;
}
float mast_visibility(vec3 ground,vec3 arm) {
	float clear = 1.0;
	for (int j=0;j<mast_count;j++) {
		vec4 frame = fleet_frame[j];
		vec2 delta = ground.xz-frame.xy;
		vec2 extent = fleet_hull[j].xy;
		vec4 pose = mast_casters[j];
		int model = int(pose.w+0.5);
		float roof = model==5 ? 3.12 : (model==4 ? 1.95 : 1.58);
		vec2 reach = arm.xz*(roof/max(arm.y,0.1));
		float t = clamp(-dot(delta,reach)/max(dot(reach,reach),0.00001),0.0,1.0);
		vec2 near = delta+reach*t;
		if (dot(near,near)>dot(extent,extent)+1.4) { continue; }
		vec3 right = normalize(vec3(frame.z,pose.x,frame.w));
		vec3 back = vec3(-frame.w,pose.y,frame.z);
		back = normalize(back-right*dot(right,back));
		mat3 local = transpose(mat3(right,cross(back,right),back));
		vec3 pos = local*vec3(delta.x,ground.y-pose.z,delta.y);
		float gate = model==5 ? 9.6 : 6.0;
		pos.y -= model==5 ? 1.5 : 0.8;
		vec3 ray = normalize(local*arm);
		// Pivot adjacent views around the ray at the car. Reprojecting
		// the distant road point instead makes a long truck shadow split.
		pos -= ray*dot(pos,ray);
		float phi = fract(atan(ray.x,ray.z)/TAU)*32.0;
		float beta = clamp((degrees(asin(clamp(ray.y,-1.0,1.0)))-4.0)*7.0/86.0,0.0,7.0);
		int a = int(floor(phi));
		int e = min(6,int(floor(beta)));
		float lo = mix(mast_outline(a,e,model,pos,gate),mast_outline(a+1,e,model,pos,gate),fract(phi));
		float hi = mix(mast_outline(a,e+1,model,pos,gate),mast_outline(a+1,e+1,model,pos,gate),fract(phi));
		float edge = mix(lo,hi,beta-float(e));
		float penumbra = max(gate/128.0,0.22*roof/arm.y);
		clear *= smoothstep(-penumbra,penumbra,edge);
	}
	return clear;
}
vec3 road_lighting(vec3 p,float station,vec3 eye,vec2 tilt,float sigma,float covered,vec3 pigment,float rough,vec3 normal) {
	ivec2 dims = textureSize(mast_apertures,0);
	int cell = clamp(int(floor(station/8.0)),0,dims.x-1);
	ivec2 ids = ivec2(texelFetch(mast_apertures,ivec2(cell,0),0).rg);
	vec3 sum = vec3(0);
	vec3 view = normalize(eye-p);
	float nv = max(0.012,dot(view,normal));
	vec3 albedo = OUTPUT_IS_SRGB ? wet_energy(pigment) : pigment;
	float alpha2 = pow(clamp(rough,0.43,0.92),4.0);
	for (int i=ids.x;i<ids.y;i++) {
		vec4 pose = texelFetch(mast_apertures,ivec2(i,1),0);
		vec4 unit = texelFetch(mast_apertures,ivec2(i,2),0);
		vec3 arm = vec3(pose.x-p.x,unit.y-p.y,pose.y-p.z);
		float rr = dot(arm,arm);
		if (rr>2304.0) { continue; }
		float inv = inversesqrt(rr);
		vec3 l = arm*inv;
		float nl = max(0.0,dot(l,normal));
		// The prismatic street lens sends more light along the road and
		// suppresses near-horizontal emission and spill behind the verge.
		vec2 across = pose.zw;
		vec2 along = vec2(-across.y,across.x);
		float inward = dot(l.xz,across)*unit.x;
		float shield = smoothstep(0.103,0.225,nl)*(0.19+0.81*smoothstep(-0.45,0.12,inward));
		float throw_along = dot(l.xz,along);
		float beam = (0.58+1.50*throw_along*throw_along+0.59*max(inward,0.0))*shield;
		if (beam<0.0001) { continue; }
		float vis = mast_visibility(p,arm);
		vec3 lamp = unit.x>0.0 ? vec3(1.0,0.624,0.319) : vec3(0.651,0.784,0.831);
		float luminance = mast_power*beam*vis*540.0;
		float solid = unit.z*unit.w*max(0.0,l.y)/rr;
		vec3 h = normalize(view+l);
		float nh = max(dot(h,normal),0.001);
		float vh = clamp(dot(view,h),0.0,1.0);
		float f = 0.035+0.965*pow(1.0-vh,5.0);
		float den = 1.0+(alpha2-1.0)*nh*nh;
		float d = alpha2/(PI*den*den);
		float g = 0.5/max(0.001,nl*sqrt(alpha2+(1.0-alpha2)*nv*nv)+nv*sqrt(alpha2+(1.0-alpha2)*nl*nl));
		sum += lamp*luminance*solid*nl*(albedo/PI+(1.0-covered)*f*d*g);
		if (covered<0.009) { continue; }
		vec2 slope = h.xz/max(0.001,h.y);
		if (length(slope-tilt)>4.4*sigma+0.12) { continue; }
		vec2 half_slope = slope-tilt;
		float u = inv/max(0.012,l.y+view.y);
		vec2 du = unit.z*u*(across-dot(l.xz,across)*(l.xz-slope*l.y));
		vec2 dv = unit.w*u*(along-dot(l.xz,along)*(l.xz-slope*l.y));
		float image = wet_lamp(half_slope,du,dv,sigma);
		// The planar color buffer carries the visible lens up to display
		// white. Add only its excess radiance to the water return.
		float visible_normal = min(2.0,vh/(nv*nh));
		sum += lamp*(max(0.0,luminance-1.0)*image*covered*water_fresnel(vh)*visible_normal);
	}
	return sum;
}
