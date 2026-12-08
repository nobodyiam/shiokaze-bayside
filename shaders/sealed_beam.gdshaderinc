// Reverse a ray from the pressed glass to a paraboloid and its finite coil.
// All lengths are in the same lamp-local metres as the round S30 assembly.
const float LENS_R = 0.136;
const float BOWL_F = 0.052;
const float BOWL_BACK = -0.065;

void prism_normals(vec2 at, float resolved, out vec3 face, out vec3 back_normal) {
	vec2 uv = at/LENS_R;
	float zone = clamp(floor(3.0*(uv.y+1.0)),0.0,5.0);
	float lateral = abs(uv.x);
	float pitch = mix(8.5,12.0,step(2.0,zone)*step(zone,3.0));
	float flute = 2.0*fract(uv.x*pitch+0.22*mod(zone,2.0))-1.0;
	// Each vertical cylindrical flute fans part of the reflector sideways.
	// Horizontal prism bands bend the rising physical lamp axis back down.
	float spread = 0.37+0.29*lateral+0.09*step(3.0,zone);
	face = normalize(vec3(0.064*at/(LENS_R*LENS_R),1.0));
	vec2 prism = vec2(spread*flute*resolved,-0.48-0.058*(zone-2.5)+0.040*uv.y);
	back_normal = normalize(vec3(face.xy/face.z+prism,1.0));
}

float coil_image(vec2 at, vec3 incoming, float beam, float main) {
	vec2 uv = at/LENS_R;
	vec3 face,back_normal;
	prism_normals(at,1.0,face,back_normal);
	vec3 glass = refract(incoming,face,1.0/1.51);
	vec3 ray = refract(glass,back_normal,1.51);
	if (ray.z>=-0.05) { return 0.0; }
	vec3 start = vec3(at,0.048-0.032*dot(uv,uv))+glass*(0.0038/max(0.4,-glass.z));
	float a = dot(ray.xy,ray.xy);
	float b = 2.0*dot(start.xy,ray.xy)-4.0*BOWL_F*ray.z;
	float c = dot(start.xy,start.xy)-4.0*BOWL_F*(start.z-BOWL_BACK);
	float travel = -2.0*c/max(0.0001,b+sqrt(max(0.0,b*b-4.0*a*c)));
	vec3 bowl = start+travel*ray;
	float edge = 1.0-smoothstep(0.94,0.968,length(bowl.xy)/LENS_R);
	vec3 normal = normalize(vec3(-bowl.xy,2.0*BOWL_F));
	vec3 bounce = reflect(ray,normal);
	// The dipped coil sits off the focus. The unshielded main filament
	// lies on the reflector axis and behind it in the same lamp.
	vec3 to_coil = vec3(0.0,mix(0.002,0.0,main),BOWL_BACK+BOWL_F-0.003*main)-bowl;
	vec3 miss = to_coil-bounce*dot(to_coil,bounce);
	// The lamp has an axial coil and a small shield in front of it.
	float z = max(abs(miss.z)-0.0024,0.0);
	float distance_sq = dot(miss.xy,miss.xy)+z*z;
	float hotspot = exp(-distance_sq/0.000009);
	float shoulder = exp(-distance_sq/0.000088);
	float cap = length(start.xy+ray.xy*((BOWL_BACK+BOWL_F+0.017-start.z)/ray.z));
	float visible = smoothstep(0.009,0.013,cap);
	return edge*visible*((2.6+3.4*beam)*hotspot+(0.26+0.46*beam)*shoulder);
}

float sealed_return(vec2 point, vec3 incoming, float beam, float forward, float main) {
	vec2 dx = dFdx(point);
	vec2 dy = dFdy(point);
	float footprint = max(length(dx),length(dy))/LENS_R;
	float average = 0.09*forward*forward+0.53*beam;
	float rim = 1.0-smoothstep(0.94,0.976,length(point)/LENS_R);
	float resolved = 1.0-smoothstep(0.026,0.15,footprint);
	float fine = average;
	if (resolved>0.0) {
		fine = (coil_image(point-0.29*dx+0.19*dy,incoming,beam,main)
			+coil_image(point+0.29*dx-0.19*dy,incoming,beam,main))*0.5;
		fine += 0.021*forward*forward+0.082*beam;
	}
	return rim*mix(average,fine,resolved);
}
