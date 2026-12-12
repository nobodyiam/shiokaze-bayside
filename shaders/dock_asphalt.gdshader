shader_type spatial;
uniform vec4 wet_reference = vec4(0.0,1.0,0.0,0.0);
render_mode cull_disabled;
#include "res://shaders/dock_lamps.gdshaderinc"
#include "res://shaders/portal_irradiance.gdshaderinc"
#include "res://shaders/surface_water.gdshaderinc"
#include "res://shaders/road_paint.gdshaderinc"
#include "res://shaders/deck_joint.gdshaderinc"
uniform vec2 portals;
uniform vec2 gallery_span;
uniform vec3 turn_marks[9];
varying float outside_edge;
uniform vec4 joint_stations = vec4(-2000.0);
uniform vec2 tide_joints = vec2(-2000.0);
varying flat float joint_station;
uniform sampler2D scan_short : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D scan_long : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float scan_blend;
uniform sampler2D asphalt_rough : repeat_enable, filter_linear_mipmap_anisotropic;
#include "res://shaders/wet_optics.gdshaderinc"
uniform float retained_water = 0.7;
uniform sampler2D road_storage : repeat_disable,filter_linear_mipmap,hint_default_black;
uniform sampler2D tire_paths : repeat_enable,filter_linear;
uniform float contact_clock;
uniform vec2 rubber_span = vec2(1e8,-1e8);
varying vec3 world;
#include "res://shaders/fleet_road.gdshaderinc"
#include "res://shaders/road_lamps.gdshaderinc"
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	outside_edge = 0.0;
	for (int i=0;i<9;i++) {
		vec3 turn = turn_marks[i];
		outside_edge += turn.z*smoothstep(turn.x-28.0,turn.x,UV.y)*(1.0-smoothstep(turn.y-12.0,turn.y,UV.y));
	}
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	joint_station = joint_stations.x;
	for (int i=1;i<4;i++) {
		if (abs(UV.y-joint_stations[i])<abs(UV.y-joint_station)) { joint_station = joint_stations[i]; }
	}
	for (int i=0;i<2;i++) {
		if (abs(UV.y-tide_joints[i])<abs(UV.y-joint_station)) { joint_station = tide_joints[i]; }
	}
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
vec3 contact_surface(vec2 metres, float lane, float feather, float reservoir, bool water, bool marked) {
	vec2 extent = vec2(textureSize(tire_paths,0));
	float cleared = 0.0;
	float deposit = 0.0;
	float slope = 0.0;
	// Both axles of every racer can take different lines. Background
	// traffic stays within its own lane, so only one other row is needed.
	int axles = (int(extent.y)-3)/2;
	for (int i=0; i<=axles; i++) {
		if (i==axles && !water) { break; }
		float row = i==axles ? float(axles+1)+clamp(lane,-1.0,1.0) : float(i);
		vec4 wheel = textureLod(tire_paths,(vec2(metres.y,row)+0.5)/extent,0.0);
		float age = contact_clock-wheel.z;
		if (abs(wheel.w-metres.y)>0.025 || age<0.0 || (age>4.0 && (!marked || i==axles))) {
			continue;
		}
		vec2 offset = metres.x-wheel.xy;
		bool left = abs(offset.x)<abs(offset.y);
		float lateral = left ? offset.x : offset.y;
		// A puddle feeds the cleared tread from its edges. The thinner
		// surface film takes longer to refill.
		float fill = smoothstep(0.0,mix(4.0,1.65,reservoir),age);
		float swept = 0.124;
		if (i<axles) {
			vec4 section = textureLod(tire_paths,(vec2(metres.y,row+float(axles+3))+0.5)/extent,0.0);
			swept = (left ? section.x : section.y)+0.009;
			float edge = abs(lateral)-swept;
			if (marked) {
				float rubber = left ? section.z : section.w;
				deposit = max(deposit,rubber*(1.0-smoothstep(-feather,feather,edge)));
			}
		}
		if (!water || age>4.0) { continue; }
		float width = swept*(1.0-0.55*fill);
		float edge = abs(lateral)-width;
		cleared = max(cleared,(1.0-fill)*(1.0-smoothstep(-feather,feather,edge)));
		float wave = (abs(lateral)-swept-0.030-0.42*age)/(0.030+0.09*age+feather);
		slope += sign(lateral)*wave/(1.0+wave*wave*wave*wave)*(1.0-smoothstep(0.02,0.80,age));
	}
	return vec3(cleared,slope,deposit);
}
vec2 impact_ring(vec2 tile, float phase) {
	// A fixed pair per cell keeps the impact stationary while its ring expands.
	// Keep the full set of road lights within the GL fragment sampler budget.
	vec2 cell = mod(floor(tile),64.0);
	vec2 seed = vec2(hash(cell),hash(cell+vec2(23.0,17.0)));
	float life = fract(phase*(0.79+0.25*seed.y)+seed.x);
	vec2 radial = fract(tile)-0.5-(seed-0.5)*0.21;
	float r = length(radial);
	float front = (r-0.46*life)/0.054;
	float crest = front/(1.0+front*front*front*front);
	// Each expanding front loses energy before reaching its neighbours.
	crest *= smoothstep(0.0,0.09,life)*(1.0-life)*(1.0-smoothstep(0.30,0.39,r));
	return crest*radial/max(0.014,r);
}
vec4 exposed_scan(vec2 uv,vec2 dx,vec2 dy) {
	vec4 sample_field = textureGrad(scan_short,uv,dx,dy);
	if (scan_blend>0.0) {
		sample_field = mix(sample_field,textureGrad(scan_long,uv,dx,dy),scan_blend);
	}
	if (!OUTPUT_IS_SRGB) {
		float c = sample_field.r;
		sample_field.r = c<=0.04045 ? c/12.92 : pow((c+0.055)/1.055,2.4);
	}
	return sample_field;
}

void fragment() {
	float x = UV.x;
	float s = UV.y-portals.x;
	float inside = dock_enclosure(s,portals.y-portals.x);
	vec2 scan = UV/4.04;
	float d = dock_lamp_distance(s);
	vec2 dx = dFdx(scan), dy = dFdy(scan);
	vec4 finish = exposed_scan(scan,dx,dy);
	// Cold-milled repair rectangles. The centre and length vary from bay to bay.
	float block = floor(UV.y/94.0);
	float random = hash(vec2(block,2.0));
	vec2 patch_xy = vec2(x-(floor(random*3.0)-1.0)*3.68,mod(UV.y,94.0)-30.0-24.0*random);
	vec2 lip = abs(patch_xy)-vec2(1.47+0.20*random,4.6+9.0*hash(vec2(block,8.0)));
	float edge = max(lip.x,lip.y)+0.036*sin(UV.y*2.3+x*6.0);
	float footprint = max(fwidth(edge),0.024);
	footprint += lip.y>lip.x ? 0.5*travel_m : 0.0;
	float patch = 1.0-smoothstep(-footprint,footprint,edge);
	float seal = min(1.0,0.07/footprint)*(1.0-smoothstep(0.035,0.035+footprint,abs(edge)));
	float repair = patch*step(0.24,random);
	if (repair>0.0) {
		// The resurfaced strip has its own aggregate and microsurface.
		// Reversing the chart reverses both components of its tangent normal.
		vec4 overlay = exposed_scan(vec2(0.37,0.64)-scan,-dx,-dy);
		overlay.gb = 1.0-overlay.gb;
		overlay.r *= 0.8;
		finish = mix(finish,overlay,repair);
	}
	float grain = finish.r;
	vec2 grit = finish.gb*2.0-1.0;
	float rough = finish.a;
	float shoulder = smoothstep(3.2,5.9,abs(x));
	float lane = floor((x+1.84)/3.68);
	float exit_braking = smoothstep(portals.y-91.0,portals.y-18.0,UV.y)*(1.0-smoothstep(portals.y+80.0,portals.y+210.0,UV.y));
	float wander = (noise2(vec2(UV.y*0.018,lane*6.7))-0.5)*0.46
		+ 0.13*sin(UV.y*0.032+lane*1.6)-0.26*exit_braking;
	float tire_distance = abs(abs(x-lane*3.68-wander)-0.75);
	float wheel_track = 1.0-smoothstep(0.13,0.46,tire_distance);
	float rubber = wheel_track*(0.34+0.66*exit_braking)*smoothstep(0.22,0.66,rough);
	// Shallow depressions cross the wheel paths; the verge holds water longer.
	// Use a second, rotated scan to break up water edges at aggregate scale.
	float aggregate = texture(asphalt_rough,vec2(-scan.y,scan.x)*0.63+0.27).r;
	float pocket = road_pocket(UV,aggregate);
	float shelter = smoothstep(0.0,36.0,s)*(1.0-smoothstep(portals.y-portals.x-23.0,portals.y-portals.x,s));
	vec2 supply = vec2(opening_rate(opening_cells(world.xz-port_front.xy),port_front.w),retained_water);
	if (shower_clock.y>0.0) {
		supply = mix(supply,textureLod(shower_field,shower_uv(world.xz),0.0).rg,shower_clock.y);
	}
	float exposed_water = supply.y*(1.0-shelter*0.98);
	float film = exposed_water*clamp(0.36+0.67*pocket+0.10*shoulder-0.09*wheel_track,0.0,1.0);
	// Tires carry two damp lines beyond the point where the open deck dries.
	film += wheel_track*shelter*supply.y*0.27*(exp(-abs(s)/17.0)+exp(-abs(portals.y-UV.y)/12.0));
	// Quarter-metre cross sections and half-metre stations share the same
	// baked outlets as all four contacts. Keep derivatives across page seams.
	vec2 atlas_size = vec2(textureSize(road_storage,0));
	float page = floor(UV.y/256.0);
	vec2 grid = UV*vec2(4.0,2.0);
	vec2 address = vec2(grid.x+32.5+64.0*page,grid.y-512.0*page+8.5)/atlas_size;
	float capacity = 16.0*textureGrad(road_storage,address,dFdx(grid)/atlas_size,dFdy(grid)/atlas_size).r;
	float depth_mm = max(0.0,capacity*exposed_water-1.6*(1.0-exposed_water))*smoothstep(0.08,0.27,exposed_water);
	float boundary = min(0.32,0.28*fwidth(depth_mm));
	float pool = smoothstep(0.30-boundary,1.70+boundary,depth_mm+0.20*(0.5-aggregate));
	float dist = length(CAMERA_POSITION_WORLD-world);
	float feather = 0.014+0.55*fwidth(x);
	float fresh_rubber = 0.0;
	bool marked = UV.y>=rubber_span.x && UV.y<=rubber_span.y;
	if ((marked || exposed_water>0.045) && dist<85.0) {
		vec3 displaced = contact_surface(UV,lane,feather,pool,exposed_water>0.045,marked)*(1.0-smoothstep(38.0,85.0,dist));
		fresh_rubber = displaced.z*(0.68+0.32*rough);
		film *= 1.0-0.27*displaced.x;
		pool *= 1.0-0.93*displaced.x;
		depth_mm *= 1.0-0.90*displaced.x;
		grit.x += pool*displaced.y*0.84;
	}
	float showers = pool*supply.x*(1.0-inside);
	float resolved = 1.0-smoothstep(0.012,0.065,length(fwidth(UV)));
	vec2 swell = vec2(0.0);
	if (showers*resolved>0.005) {
		swell = impact_ring(UV*2.73,contact_clock*2.15);
		swell += impact_ring(UV*3.27+5.38,contact_clock*2.54);
		swell *= showers*resolved;
	}
	vec3 tar = vec3(0.82,0.86,0.91)*(0.068+0.27*grain);
	tar *= (1.0-0.42*film)*(1.0-0.17*repair-0.24*seal*step(0.24,random));
	tar *= (1.0-rubber*0.25)*(1.0-0.59*fresh_rubber);
	ALBEDO = tar;
	float relief = mix(0.38,0.06,pool);
	NORMAL_MAP = vec3((grit+0.053*swell/relief)*0.5+0.5,1.0);
	NORMAL_MAP_DEPTH = relief;
	ROUGHNESS = mix(clamp(0.48+0.36*rough-rubber*0.08-film*0.08,0.45,0.85),0.22+0.06*rough,pool)
		+0.036*showers*(1.0-resolved);
	SPECULAR = mix(0.31,0.54,pool);
	vec2 stripe = lane_paint(UV);
	// Reflective kerb strips beyond the continuous white edge. Integrate
	// the short bars over shutter travel, just like the centre dashes.
	float gallery = smoothstep(gallery_span.x-6.0,gallery_span.x,UV.y)*(1.0-smoothstep(gallery_span.y,gallery_span.y+6.0,UV.y));
	float shoulder_aa = max(0.001,fwidth(x));
	float kerb = clamp((0.23-abs(abs(x)-6.02))/shoulder_aa+0.5,0.0,1.0)*abs(outside_edge);
	float exposure = max(0.001,length(vec2(fwidth(UV.y),travel_m)));
	float bar = painted_span(UV.y+abs(x)*0.84,exposure,7.0,0.63);
	vec3 enamel = x*outside_edge>0.0 ? vec3(1.0,0.29,0.025) : vec3(0.035,0.79,0.64);
	stripe.x = max(stripe.x,kerb);
	float beads = 0.0;
	float painted = 0.0;
	if (stripe.x>0.0) {
		float scuff = smoothstep(0.50,0.75,rough+stripe.y*0.18);
		vec3 binder = vec3(0.84,0.86,0.80)*(1.0-scuff*0.30)*(1.0-0.79*fresh_rubber);
		binder = mix(binder,enamel,kerb*bar);
		painted = stripe.x*(1.0-0.11*pool);
		ALBEDO = mix(ALBEDO,binder,painted);
		ROUGHNESS = mix(ROUGHNESS,0.47+scuff*0.16-pool*0.24,painted);
		NORMAL_MAP_DEPTH *= 1.0-0.81*painted;
		SPECULAR = mix(SPECULAR,0.40,painted);
		// Depressions drown the beads first. A tyre clearing the film
		// uncovers the worn marking along the same path as the reflection.
		float submerged = clamp(0.56*film+0.66*pool,0.0,1.0);
		beads = painted*(1.0-0.60*scuff)*mix(1.65,0.15,submerged)*binder.g/max(ALBEDO.g,0.001);
	}
	float wash = exp(-d*d/42.0);
	ROUGHNESS = mix(ROUGHNESS,0.40,0.57*fresh_rubber*(1.0-pool));
	EMISSION = tar*(0.12*(1.0-painted)) + ALBEDO*inside*wash*dock_lamp_color(s)*0.91;
	if (kerb>0.0) {
		EMISSION = portal_diffuse(EMISSION,ALBEDO,vec3(kerb*(0.20+0.22*bar)));
	}
	if (gallery>0.0) {
		// The two open rows of illuminated ribs cast alternating pools of
		// light. As the road dries, their long reflections close up.
		float z = UV.y-gallery_span.x;
		float pool_z = abs(mod(z+8.0,16.0)-8.0);
		float rib = exp(-0.15*pool_z*pool_z);
		float rail = exp(0.44*(abs(x)-6.0));
		vec3 spill = mix(vec3(0.035,0.89,1.0),vec3(1.0,0.36,0.076),smoothstep(-2.8,2.8,x));
		vec3 flux = spill*rail*(0.60+1.15*rib)+vec3(0.36,0.45,0.55)*(0.12+0.28*rib);
		EMISSION = portal_diffuse(EMISSION,ALBEDO,flux*gallery);
	}
	if (inside>0.0) {
		EMISSION += inside*ALBEDO*(shoulder_color(s)*(0.21+0.11*shoulder)+refuge_wash(x,s));
		float depth = min(s,portals.y-UV.y);
		if (depth>=0.0 && depth<96.0) {
			vec4 sky = portal_irradiance(s,portals.y-portals.x,9.0,(7.08-x)/14.16);
			EMISSION = portal_diffuse(EMISSION,ALBEDO,sky.rgb);
		}
		// Shoulder strips leave a broken sheen on the old, compacted wheel
		// paths. A dry rough road spreads the return across many luminaires.
		vec3 view_local = vec3(dot(VIEW,TANGENT),dot(VIEW,NORMAL),dot(VIEW,BINORMAL));
		float y = max(view_local.y,0.012);
		float hit = s-5.34*view_local.z/y;
		float miss = abs(x*y-5.34*view_local.x)-5.87*y;
		float width = 0.14+0.47*rough+1.9*y;
		float lobe = exp(-miss*miss/(width*width));
		float sheen = 0.15*lobe*(0.32+0.48*wheel_track+0.52*repair+grain);
		sheen *= (1.0-smoothstep(0.38,0.85,y))*smoothstep(0.014,0.10,y);
		EMISSION += inside*shoulder_color(hit)*sheen*dock_enclosure(hit,portals.y-portals.x);
		// The raised maintenance walkway shelters the gutter.
		float occlusion = inside*smoothstep(5.85,6.28,abs(x));
		EMISSION *= 1.0-0.76*occlusion;
		ALBEDO *= 1.0-0.59*occlusion;
	}
	vec2 joint_uv = vec2(x,UV.y-joint_station);
	vec2 pixel_m = max(fwidth(UV),vec2(0.0001));
	if (abs(joint_uv.y)<0.220+0.5*(pixel_m.y+travel_m)) {
		float heads;
		vec4 parts = deck_joint_areas(joint_uv,pixel_m,travel_m,heads);
		float joint = min(1.0,dot(parts,vec4(1)));
		float polish = smoothstep(0.10,0.78,wheel_track);
		vec3 steel = mix(vec3(0.30,0.315,0.32),vec3(0.51,0.52,0.52),polish);
		vec3 hardware = steel*parts.x+vec3(0.023,0.026,0.025)*parts.y
			+vec3(0.117,0.115,0.107)*parts.z+vec3(0.083,0.081,0.076)*parts.w;
		hardware += heads*(vec3(0.245,0.238,0.218)-steel);
		ALBEDO = ALBEDO*(1.0-joint)+hardware;
		EMISSION = EMISSION*(1.0-joint)+0.085*hardware;
		METALLIC = 0.84*parts.x+0.46*parts.w;
		ROUGHNESS = ROUGHNESS*(1.0-joint)+parts.x*mix(0.47,0.28,polish)+dot(parts.yzw,vec3(0.92,0.81,0.64));
		ROUGHNESS += heads*(0.54-mix(0.47,0.28,polish));
		NORMAL_MAP_DEPTH *= 1.0-joint;
		beads *= 1.0-joint;
		// The dark opening drains into the trough beneath the two steel banks.
		// Neither sky reflections nor rain rings can bridge the opening.
		float drained = 1.0-parts.y-parts.w;
		film *= drained;
		pool *= drained;
		swell *= drained;
	}
	EMISSION = portal_diffuse(EMISSION,ALBEDO,s30_irradiance(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,beads));
	// Water spans painted dashes, asphalt and their boundary continuously.
	// Mix the substrate and the reflected scene in linear light.
	float covered = film*mix(0.34+0.16*stripe.x,0.98,pool);
	// Where the stored water overtops the aggregate it presents a
	// continuous reflecting surface, even on a lightly wetted deck.
	// A displaced tyre track can expose the substrate again.
	covered = mix(covered,1.0,pool*smoothstep(1.7,6.0,depth_mm));
	vec2 slope = grit*mix(0.014,0.0023,pool)*(1.0-0.28*stripe.x)+0.029*swell;
	float sigma = mix(0.021+0.021*rough,0.0018+0.0009*rough,pool)+0.006*showers*(1.0-resolved);
	mat3 to_world = mat3(INV_VIEW_MATRIX);
	vec2 across = (to_world*TANGENT).xz;
	vec2 along = (to_world*BINORMAL).xz;
	// A film follows the deck. The free surface of a filled rut seeks level.
	vec3 level = mat3(VIEW_MATRIX)*vec3(0,1,0);
	slope += pool*vec2(dot(level,TANGENT),dot(level,BINORMAL))/max(0.5,dot(level,NORMAL));
	vec2 pixel_x = dFdx(world.xz), pixel_y = dFdy(world.xz);
	if (pool>0.015 && dist<95.0) {
		vec3 waves = pool_slopes(world.xz,contact_clock,pixel_x,pixel_y,along*travel_m);
		float wet = pool*(1.0-smoothstep(64.0,95.0,dist));
		slope += wet*vec2(dot(waves.xy,across),dot(waves.xy,along));
		sigma = sqrt(sigma*sigma+0.5*wet*wet*waves.z);
	}
	vec3 reflected_light = vec3(0.0);
	if (has_mirror && film>0.025 && dist<202.0 && (CAMERA_VISIBLE_LAYERS & 16u)!=0u) {
		float amount = covered*water_fresnel(dot(PROJECTION_MATRIX[3][3]>0.5 ? vec3(0,0,1) : VIEW,NORMAL))*(1.0-smoothstep(130.0,202.0,dist));
		vec3 scene = wet_radiance(SCREEN_UV,VERTEX,VIEW,mat3(TANGENT,BINORMAL,NORMAL),PROJECTION_MATRIX,slope,sigma,mat3(VIEW_MATRIX)*wet_reference.xyz,dot(world,wet_reference.xyz)-wet_reference.w);
		float transmission = 1.0-amount;
		float gain = OUTPUT_IS_SRGB ? pow(transmission,1.0/2.2) : transmission;
		ALBEDO *= gain;
		EMISSION *= gain;
		reflected_light = scene*amount;
	}
	vec3 bed_normal = to_world*NORMAL;
	vec2 tilt = bed_normal.xz/max(0.1,bed_normal.y)+across*slope.x+along*slope.y;
	if (fleet_size>0 && dist<80.0) {
		reflected_light += fleet_sheen(CAMERA_POSITION_WORLD,world,UV.x,ALBEDO,tilt,sigma,covered,pixel_x,pixel_y)
			*(1.0-smoothstep(63.0,80.0,dist));
	}
	if (mast_power>0.0 && (s<48.0 || s>portals.y-portals.x-48.0)) {
		reflected_light += road_lighting(world,UV.y,CAMERA_POSITION_WORLD,tilt,sigma,covered,ALBEDO,0.48+0.34*rough,bed_normal);
	}
	if (max(max(reflected_light.r,reflected_light.g),reflected_light.b)>0.0) { EMISSION = portal_diffuse(EMISSION,vec3(1.0),reflected_light); }
	cloud_surface_specular = SPECULAR;
}
