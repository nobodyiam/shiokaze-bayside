shader_type spatial;
render_mode cull_disabled,diffuse_lambert_wrap,specular_disabled,alpha_to_coverage;

global uniform vec4 port_front;
global uniform bool port_night;
uniform float travel_m;
uniform sampler2D foliage : source_color,repeat_disable,filter_linear_mipmap_anisotropic;
uniform sampler2D bark : source_color,repeat_enable,filter_linear_mipmap;
varying vec3 leaf_normal;
varying vec3 rest;

void vertex() {
	rest = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	// A common displacement at each twig joint keeps all of its cards
	// attached. Their free ends respond to the gusts over the bridge.
	vec2 p = rest.xz - port_front.xy;
	float wave = sin(dot(p,vec2(0.35,0.21))+rest.y*0.52);
	float gust = sin(dot(p,vec2(0.14,0.075)));
	float tip = sin(dot(p,vec2(1.25,0.83))+rest.y*0.83);
	float flex = UV2.x*(0.32*wave+0.40*gust+0.14*tip+0.44);
	VERTEX += vec3(0.785,0.0,0.619)*flex;
	leaf_normal = mat3(MODELVIEW_MATRIX)*NORMAL;
}

void fragment() {
	ROUGHNESS = 0.96;
	if (UV2.y>0.5) {
		vec3 grain = texture(bark,UV).rgb;
		ALBEDO = vec3(dot(grain,vec3(0.26,0.51,0.23)))*vec3(0.69,0.54,0.46)*COLOR.rgb;
		ALPHA = 1.0;
	} else {
		// Footprint of the radial flow at the edge of the following
		// camera. A shadow map uses the stationary twig silhouette.
		vec2 flow = (FRAGCOORD.xy-0.5*VIEWPORT_SIZE)*(travel_m/max(1.0,abs(VERTEX.z)));
		vec4 twig = texture(foliage,UV);
		// Leave the gaps between needles open. Only filter detail inside
		// the tuft, where enough leaves contribute to the wider sample.
		if (PROJECTION_MATRIX[3][3]<0.5) {
			vec2 width = min(vec2(3.4),sqrt(vec2(1.0)+flow*flow*0.10));
			vec4 blurred = textureGrad(foliage,UV,dFdx(UV)*width.x,dFdy(UV)*width.y);
			twig.rgb = mix(twig.rgb,blurred.rgb,0.61*smoothstep(0.48,0.87,blurred.a));
		}
		// A clump's normals follow its rounded canopy on both sides.
		NORMAL = normalize(leaf_normal);
		float grey = dot(twig.rgb,vec3(0.27,0.57,0.16));
		ALBEDO = mix(twig.rgb,vec3(grey),0.29)*COLOR.rgb;
		vec3 view_ray = normalize(rest-CAMERA_POSITION_WORLD);
		float forward = pow(max(dot(view_ray,vec3(-0.396,0.101,-0.912)),0.0),5.0);
		EMISSION = ALBEDO*(port_night ? vec3(0.025,0.034,0.048) :
			vec3(0.054,0.053,0.062)+vec3(0.47,0.32,0.13)*forward);
		ALPHA = twig.a;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.31;
	ALPHA_ANTIALIASING_EDGE = 0.22;
	ALPHA_TEXTURE_COORDINATE = UV*1024.0;
}
