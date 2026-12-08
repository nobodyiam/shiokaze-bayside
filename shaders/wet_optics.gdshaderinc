uniform sampler2D reflected_scene : filter_linear,repeat_disable,hint_default_black;
uniform bool has_mirror;
uniform float mirror_y_scale = 1.0;
uniform float wet_color_rows = 1.0;

float wet_inverse_depth(vec2 uv,ivec2 gate,int color_h) {
	ivec2 shelf = ivec2(gate.x/2,gate.y-color_h);
	ivec2 p = ivec2(clamp(uv*vec2(shelf),vec2(0),vec2(shelf)-1.0));
	vec3 code = texelFetch(reflected_scene,p+ivec2(0,color_h),0).rgb;
	vec3 digits = round(clamp((code-0.18)/0.70,vec3(0),vec3(1))*15.0);
	float packed = dot(digits,vec3(256,16,1));
	return packed>0.5 ? 4.0*exp2((1.0-packed)*(11.0/4094.0)) : 0.0;
}

// Screen displacement of a reflected ray up to the actual subject behind
// the water. Mirroring the ray across the road puts it in the main view.
vec2 wet_project(vec3 ray,vec3 point,vec2 focal,bool ortho,float inverse_z) {
	float g = -point.z;
	vec2 direction = ray.xy/max(0.03,-ray.z);
	if (ortho) {
		return focal*direction*max(0.0,1.0/max(1.0/512.0,inverse_z)-g);
	}
	return focal*(direction-point.xy/max(0.02,g))*clamp(1.0-g*inverse_z,0.0,1.0);
}

vec4 wet_level(int level,ivec2 gate,int height) {
	if (level==0) { return vec4(vec2(0.0),vec2(ivec2(gate.x,height))); }
	int x = gate.x/2;
	for (int i=2;i<level;i++) {
		int div = 1<<i;
		x += (gate.x+div-1)/div;
	}
	int div = 1<<level;
	return vec4(ivec4(x,height,(gate.x+div-1)/div,(height+div-1)/div));
}
vec3 wet_energy(vec3 rgb) {
	return mix(rgb/12.92,pow((rgb+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),rgb));
}
vec3 wet_texel(vec2 uv,vec4 rect,vec2 texel) {
	vec2 pixel = rect.xy+clamp(uv*rect.zw,vec2(0.5),rect.zw-0.5);
	vec3 light = textureLod(reflected_scene,pixel*texel,0.0).rgb;
	return OUTPUT_IS_SRGB ? wet_energy(light) : light;
}
vec3 wet_filtered(vec2 uv,vec4 low,vec4 high,float weight,vec2 texel) {
	vec3 rgb = wet_texel(uv,low,texel);
	if (weight>0.002) { rgb = mix(rgb,wet_texel(uv,high,texel),weight); }
	return rgb;
}

vec3 wet_radiance(vec2 screen,vec3 p,vec3 view,mat3 surface,mat4 proj,vec2 slope,float roughness,vec3 reference_up,float height_above_plane) {
	ivec2 gate = textureSize(reflected_scene,0);
	int height = int(round(wet_color_rows*float(gate.y)));
	vec2 color_size = vec2(ivec2(gate.x,height));
	vec2 texel = 1.0/vec2(gate);
	vec2 uv = vec2(screen.x,(1.0-screen.y)*mirror_y_scale/wet_color_rows);
	vec2 focal = 0.5*vec2(proj[0][0],-proj[1][1]*mirror_y_scale/wet_color_rows);
	bool ortho = proj[3][3]>0.5;
	if (ortho) { view=vec3(0.0,0.0,1.0); }
	vec3 up = surface[2];
	vec3 n = normalize(up+surface[0]*slope.x+surface[1]*slope.y);
	// Trace from the pavement's true height above the mirror camera's
	// tangent plane, including bank and curvature away from that camera.
	vec3 start = p-2.0*height_above_plane*reference_up;
	uv += focal*(ortho ? start.xy-p.xy : start.xy/max(0.03,-start.z)-p.xy/max(0.03,-p.z));
	p = start;
	vec3 ray = reflect(reflect(-view,n),reference_up);
	// March from the water to the first surface along the reflected
	// screen coordinate. The stored depths are axial, so perspective
	// interpolation is linear in inverse distance.
	float inverse_z = wet_inverse_depth(uv,gate,height);
	vec2 far_shift = wet_project(ray,p,focal,ortho,0.0);
	vec2 shift = wet_project(ray,p,focal,ortho,inverse_z);
	// Crossing a stored range cell can reveal a different surface.
	// Oversampling its constant depth only repeats the same lookup.
	vec2 cells = abs(far_shift)*vec2(ivec2(gate.x/2,gate.y-height));
	float pixels = max(cells.x,cells.y);
	if (pixels>0.65) {
		float at_candidate = wet_inverse_depth(uv+shift,gate,height);
		float residual = length((shift-wet_project(ray,p,focal,ortho,at_candidate))*color_size);
		// If there is a depth edge between the flat sample and this hit,
		// locate the front-most crossing. At infinity a foreground strip
		// can lie between two samples of sky, so check the path as well.
		if (residual>0.65 || (pixels>2.0 && inverse_z==0.0)) {
			int steps = clamp(int(ceil(pixels*1.35)),2,20);
			shift = far_shift;
			inverse_z = 0.0;
			float prev = 0.0;
			for (int k=1;k<=steps;k++) {
				float next = float(k)/float(steps);
				float sample_z = wet_inverse_depth(uv+far_shift*next,gate,height);
				float hit = ortho ? clamp((1.0/max(sample_z,1.0/512.0)+p.z)/(512.0+p.z),0.0,1.0) : clamp(1.0+p.z*sample_z,0.0,1.0);
				if (sample_z>0.0 && hit<=next) {
					float target = max(prev,hit);
					vec2 trial = far_shift*target;
					float checked = wet_inverse_depth(uv+trial,gate,height);
					if (checked>0.0 && abs(checked-sample_z)<0.08*sample_z) {
						inverse_z = checked;
						shift = trial;
						break;
					}
				}
				prev = next;
			}
		}
	}
	uv += shift;
	// Differentiate reflection about the mean water normal. The two
	// projected slopes form an ellipse that turns with camera roll.
	float incidence = max(dot(view,n),0.0);
	vec3 t = normalize(surface[0]-n*dot(n,surface[0]));
	vec3 b = normalize(cross(n,t));
	vec3 ds = reflect(2.0*(incidence*t+dot(view,t)*n),reference_up);
	vec3 dt = reflect(2.0*(incidence*b+dot(view,b)*n),reference_up);
	float axial = max(-ray.z,0.03);
	float travel = ortho ? max(0.0,1.0/max(inverse_z,1.0/512.0)+p.z) : clamp(1.0+p.z*inverse_z,0.0,1.0);
	vec2 scale = focal*color_size*roughness*travel/axial;
	vec2 x = scale*(ds.xy+ray.xy*(ds.z/axial));
	vec2 y = scale*(dt.xy+ray.xy*(dt.z/axial));
	float a = x.x*x.x+y.x*y.x;
	float c = x.y*x.y+y.y*y.y;
	float cov = x.x*x.y+y.x*y.y;
	float disc = sqrt(max(0.0,(a-c)*(a-c)+4.0*cov*cov));
	float major2 = 0.5*(a+c+disc);
	vec4 base = vec4(0,0,color_size);
	if (major2<0.13) { return wet_texel(uv,base,texel); }
	float minor2 = max(0.0,0.5*(a+c-disc));
	float sigma2 = max(minor2,major2*0.074);
	float footprint = clamp(sqrt(1.0+12.0*sigma2),1.0,32.0);
	int low = footprint<4.0 ? 0 : min(4,int(floor(log2(footprint))));
	int high = max(2,low+1);
	float lo = float(1<<low);
	float hi = float(1<<high);
	float blend = (footprint*footprint-lo*lo)/(hi*hi-lo*lo);
	vec4 lower = wet_level(low,gate,height);
	vec4 upper = wet_level(high,gate,height);
	vec2 axis = abs(cov)>0.00001 ? normalize(vec2(cov,major2-a)) : (a>c ? vec2(1,0) : vec2(0,1));
	vec2 step_uv = axis*sqrt(max(0.0,major2-sigma2))/color_size;
	vec3 center = wet_filtered(uv,lower,upper,blend,texel);
	if (major2-sigma2<0.14) { return center; }
	vec3 middle = wet_filtered(uv+step_uv,lower,upper,blend,texel)+wet_filtered(uv-step_uv,lower,upper,blend,texel);
	vec3 ends = wet_filtered(uv+2.0*step_uv,lower,upper,blend,texel)+wet_filtered(uv-2.0*step_uv,lower,upper,blend,texel);
	return 0.375*center+0.25*middle+0.0625*ends;
}

float water_fresnel(float cosine) {
	float c = clamp(cosine,0.0,1.0);
	float n = 1.333;
	float t = sqrt(n*n-1.0+c*c);
	float rs = (c-t)/(c+t);
	float rp = (n*n*c-t)/(n*n*c+t);
	return 0.5*(rs*rs+rp*rp);
}
