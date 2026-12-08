#include "res://shaders/coastal_air.gdshaderinc"
uniform sampler2D dusk : filter_linear_mipmap,repeat_enable;
uniform sampler2D cloudbank : filter_linear_mipmap,repeat_enable;
uniform sampler2D moonrise : filter_linear_mipmap,repeat_enable;
#include "res://shaders/bay_terrain.gdshaderinc"
uniform sampler2D skyline : filter_linear_mipmap,repeat_disable;
uniform bool after_dark;
vec3 port_sky_radiance(vec3 d) {
	float shower = mix(port_front.w,0.31,shower_clock.y);
	float h=max(0.0,d.y);
	// Use one shared azimuth for both metered skies and their environment reflections.
	vec2 uv=vec2(fract(atan(d.x,-d.z)/TAU+0.67),acos(clamp(d.y,-1.0,1.0))/PI);
	vec3 c;
	if (after_dark) {
		vec3 moon = texture(moonrise,uv).rgb * 0.047;
		c = pow(moon/(1.0+moon),vec3(0.61))*vec3(0.81,0.90,1.0);
	} else {
		vec3 radiance=mix(texture(dusk,uv).rgb,texture(cloudbank,uv).rgb,0.32+0.66*shower);
		vec3 exposed=radiance*mix(0.21,0.15,shower)*vec3(0.88,0.97,1.11);
		c=pow(exposed/(1.0+exposed),vec3(0.74))*(1.0-0.29*smoothstep(0.04,0.65,h));
	}
	return c;
}

// Air density falls with altitude. Integrate along the line of sight so a
// valley floor can recede into mist while a summit above it retains contrast.
vec3 mountains(vec3 sky,vec3 eye,vec3 d,vec4 hit) {
	if (hit.x<=0.0) { return sky; }
	float altitude = (hit.y-eye.y+BAY_SEA_LEVEL)/850.0;
	float air_column = abs(altitude)<0.001 ? 1.0-altitude*0.5 : (1.0-exp(-altitude))/altitude;
	air_column *= exp(-(eye.y-BAY_SEA_LEVEL)/850.0);
	float trans = exp(-hit.x*0.001*(0.006+air_column*(0.018+0.022*port_front.w)));
	float west = pow(max(dot(d,after_dark ? BAY_MOON : BAY_SUN),0.0),5.0);
	float rock = max(smoothstep(0.52,1.22,hit.w),smoothstep(1650.0,2300.0,hit.y));
	float snow = smoothstep(1880.0,2460.0,hit.y-min(1.7,hit.w)*285.0);
	vec3 diffuse = mix(vec3(0.081,0.135,0.118),vec3(0.25,0.22,0.20),rock);
	diffuse = mix(diffuse,vec3(0.79,0.84,0.88),snow);
	vec3 incident = after_dark ? vec3(0.038,0.057,0.088)+hit.z*vec3(0.15,0.19,0.24)
		: vec3(0.22,0.31,0.42)+hit.z*vec3(1.35,0.88,0.53);
	vec3 haze = after_dark ? mix(vec3(0.019,0.030,0.050),vec3(0.053,0.066,0.081),west)
		: mix(vec3(0.154,0.181,0.226),vec3(0.40,0.244,0.166),west);
	if (port_sunny) {
		haze = vec3(0.51,0.68,0.80);
		incident = vec3(0.53,0.68,0.81)+hit.z*vec3(1.10,1.02,0.84);
	}
	return pow(mix(haze,diffuse*incident,trans),vec3(1.0/2.2));
}

vec4 city_layer(vec2 hit,vec3 d) {
	// Four rows with 16 extra wrapped texels at the sides. Determine the
	// footprint BEFORE folding the UV to avoid a blurry seam as we turn.
	float sector = 4.0*hit.x;
	float height = hit.y*2900.0;
	vec2 xy = vec2(sector*4064.0,(420.0-height)*(400.0/448.0));
	float footprint = max(length(dFdx(xy)),length(dFdy(xy)));
	if (height>402.0 || height < -24.0) { return vec4(0.0); }
	vec2 uv = vec2((fract(sector)*4064.0+16.0)/4096.0,
		(floor(sector)+xy.y/400.0)*0.25);
	vec4 sample_city = textureLod(skyline,uv,clamp(log2(max(1.0,footprint)),0.0,4.0));
	float west = pow(max(dot(d.xz,vec2(-0.39,-0.921)),0.0),5.0);
	vec3 fog = after_dark ? vec3(0.18,0.21,0.27)
		: mix(vec3(0.45,0.48,0.55),vec3(0.70,0.49,0.41),west);
	float moisture = (0.14+0.18*port_front.w+0.09*west)*(1.0-0.38*smoothstep(4.0,190.0,height));
	vec3 flux = sample_city.rgb*(after_dark ? 1.84 : 1.50);
	return vec4(mix(flux,fog*sample_city.a,moisture),sample_city.a);
}

vec3 bay_view(vec3 eye,vec3 d) {
	vec3 c = port_sunny ? daylight_sky(d,0.0) : sky_source(port_sky_radiance(d),d,after_dark,0.0);
	vec4 hit = terrain_hit(eye,d,after_dark);
	c = mountains(c,eye,d,hit);
	float limit = hit.x>0.0 ? hit.x : 100000.0;
	vec3 wall = storm_wall(eye,d);
	vec3 air = front_sample_to(eye,d,after_dark,limit,wall);
	c = cloud_light(c,air,d,after_dark);
	c = air_shafts(c,eye,d,after_dark);
	if (d.y>=0.37) { return rain_curtain(c,air,d,after_dark); }
	vec3 shore = shore_hit(eye,d,vec2(330,-1750),2900.0);
	vec4 city = city_layer(shore.xy,d);
	if (shore.z>=limit) { city=vec4(0.0); }
	if (wall.z>=shore.z) {
		c = rain_curtain(c,air,d,after_dark);
		return city.rgb+(1.0-city.a)*c;
	}
	return rain_curtain(city.rgb+(1.0-city.a)*c,air,d,after_dark);
}
