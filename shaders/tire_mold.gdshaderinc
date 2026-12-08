#include "res://shaders/tire_stamp.gdshaderinc"
uniform sampler2D mold_map : filter_linear_mipmap,repeat_enable;
uniform float fit_row;
uniform float exposure_turns;
uniform float wet_rubber;
uniform float rim;
varying vec3 tire_point;
float mold_height(vec3 point) {
	float facing = sign(point.x);
	float angle = facing*atan(point.y,-point.z+1e-8)/TAU;
	float radial = (length(point.yz)-rim)/(nominal_radius-rim);
	float row = (fit_row+clamp((radial-0.09)/0.70,0.008,0.992))*0.25;
	// Angles wrap at the seam. Use the local polar derivative, not the
	// discontinuous screen derivative of atan, to choose the spatial mip.
	vec2 tangent = facing*vec2(-point.z,point.y)/(TAU*max(0.001,dot(point.yz,point.yz)));
	vec2 dx = vec2(dot(tangent,dFdx(point.yz)),dFdx(row));
	vec2 dy = vec2(dot(tangent,dFdy(point.yz)),dFdy(row));
	return shutter_stamp(mold_map,vec2(angle,row),dx,dy,exposure_turns);
}
void finish_tire(vec3 view_position, inout vec3 normal, inout vec3 base, inout float rough) {
	float relief = mold_height(tire_point)*smoothstep(0.065,0.100,abs(tire_point.x));
	vec3 u = cross(dFdy(view_position),normal);
	vec3 v = cross(normal,dFdx(view_position));
	float det = dot(dFdx(view_position),u);
	vec3 slope = 0.00048*(dFdx(relief)*u+dFdy(relief)*v);
	normal = normalize(max(abs(det),1e-10)*normal-sign(det)*slope);
	base *= (1.0+0.15*relief)*(1.0-0.28*wet_rubber);
	rough = mix(rough-0.07*relief,0.29+0.06*(1.0-relief),wet_rubber);
}
