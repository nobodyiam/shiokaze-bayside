shader_type spatial;

global uniform bool port_night;
uniform sampler2D paint : source_color,filter_linear_mipmap_anisotropic;
uniform bool hull = false;
uniform vec3 deck[2];
uniform vec3 rail[4];
varying vec3 metres;
varying vec3 face;

void vertex() {
	metres = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 lux = vec3(0.0);
	vec3 amber = vec3(1.0,0.60,0.28);
	ALBEDO = COLOR.rgb;
	if (hull) {
		ALBEDO *= texture(paint,UV).rgb;
		// Hooded deck-edge lamps rake the plating. Their footprint widens
		// down the shell and falls off faster where the bow turns away.
		for (int i=0;i<4;i++) {
			vec3 d = rail[i]-metres;
			float r2 = dot(d,d);
			float reach = inversesqrt(max(1.0,r2));
			float cone = smoothstep(0.08,0.82,(d.y+0.32*d.z)*reach);
			lux += amber*(5.4*cone*max(dot(d,face)*reach,0.0)/(1.0+0.084*r2));
		}
	} else {
		for (int i=0;i<2;i++) {
			vec3 d = deck[i]-metres;
			float r2 = dot(d,d);
			float diffuse = max(dot(d,face)*inversesqrt(max(r2,1.0)),0.0);
			lux += amber*(0.06+diffuse)/(1.0+r2*0.053);
		}
		// Occlusion beneath the two accommodation decks.
		float gallery = step(26.0,metres.x)*step(metres.x,41.0)*step(abs(metres.z),7.0);
		float awning = min(abs(11.11-metres.y),abs(14.10-metres.y));
		ALBEDO *= 1.0-0.46*gallery*(1.0-smoothstep(0.0,1.2,awning));
	}
	METALLIC = hull ? 0.32 : 0.22;
	ROUGHNESS = hull ? 0.53 : 0.62;
	EMISSION = ALBEDO*sqrt(lux)*(port_night ? 0.95 : 0.42);
}
