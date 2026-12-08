// World-aligned 60 m elevation posts above local sea level, corrected for
// Earth's curvature at the bay. The lower shelf holds maximum cell heights.
uniform sampler2D ridges : filter_nearest,repeat_disable;
const float TERRAIN_CELL = 60.0;
const int TERRAIN_SIZE = 2048;
const float BAY_SEA_LEVEL = -4.05;

float relief_height(vec4 post) {
	return dot(post.rg,vec2(8160.0,31.875)); // 16-bit eighth-metres
}

float triangular_height(vec4 h,vec2 p) {
	return h.x+dot(h.yz-h.xx,p)+(h.w-h.y-h.z+h.x)*max(p.x+p.y-1.0,0.0);
}

// Intersect the two survey triangles in this cell, including a ridge that
// rises above and falls below the ray between its entry and exit points.
float relief_crossing(vec4 h,vec2 a,vec2 b,float start_y,float end_y) {
	float da = triangular_height(h,a)-start_y;
	float db = triangular_height(h,b)-end_y;
	if (da>=0.0) { return 0.0; }
	float rate = b.x+b.y-a.x-a.y;
	if (abs(rate)>0.00001) {
		float cut = (1.0-a.x-a.y)/rate;
		if (cut>0.0 && cut<1.0) {
			float dc = triangular_height(h,mix(a,b,cut))-mix(start_y,end_y,cut);
			if (dc>=0.0) { return cut*(-da)/(dc-da); }
			if (db>=0.0) { return cut+(1.0-cut)*(-dc)/(db-dc); }
			return -1.0;
		}
	}
	return db>=0.0 ? -da/(db-da) : -1.0;
}

// Returns distance, ground altitude, incident direct light and slope.
// Zero distance is open sky. Distances are measured from this camera or wave.
vec4 terrain_hit(vec3 eye,vec3 ray,bool night) {
	if (ray.y< -0.035 || length(ray.xz)<0.0001) { return vec4(0.0); }
	vec2 origin = (eye.xz-vec2(0.0,-720.0))/TERRAIN_CELL+float(TERRAIN_SIZE/2);
	vec2 dir = ray.xz/TERRAIN_CELL;
	vec2 inverse = 1.0/max(abs(dir),vec2(0.0000001));
	vec2 face = step(vec2(0.0),dir);
	// An image below the mirror plane can only see land beyond the point
	// where its rising ray re-emerges from mean sea level.
	float elevation = eye.y-BAY_SEA_LEVEL;
	if (elevation<0.5 && ray.y<=0.0) { return vec4(0.0); }
	float t = elevation<0.5 ? (0.5-elevation)/max(ray.y,0.000001) : 0.0;
	if (length(eye.xz-vec2(0,-720))<3000.0 && eye.y-BAY_SEA_LEVEL>=-50.0) {
		float bearing = fract(atan(ray.x,-ray.z)/TAU+1.0);
		vec2 bounds = texelFetch(ridges,ivec2(1024+int(floor(bearing*128.0)),3071),0).rg;
		if (ray.y>bounds.y*length(ray.xz) && bounds.y<1.0) { return vec4(0.0); }
		t = max(t,bounds.x*65280.0);
	}
	int level = 8;
	for (int step_i=0;step_i<160;step_i++) {
		vec2 at = origin+dir*t;
		ivec2 cell = ivec2(floor(at));
		if (any(lessThan(cell,ivec2(0))) || any(greaterThanEqual(cell,ivec2(TERRAIN_SIZE-1)))) { break; }
		int width = 1 << level;
		ivec2 tile = cell >> ivec2(level);
		vec2 near_side = vec2(tile*width);
		vec2 travel = abs(near_side+float(width)*face-at)*inverse;
		float stride = min(travel.x,travel.y);
		float y = eye.y-BAY_SEA_LEVEL+t*ray.y;
		float next_y = y+ray.y*stride;
		if (level>0) {
			int offset = TERRAIN_SIZE-(TERRAIN_SIZE >> (level-1));
			vec4 top = texelFetch(ridges,ivec2(offset,TERRAIN_SIZE)+tile,0);
			float upper = relief_height(top);
			if (upper>0.0 && upper>=min(y,next_y)) {
				level--;
				continue;
			}
		} else {
			vec4 a = texelFetch(ridges,cell,0);
			vec4 b = texelFetch(ridges,cell+ivec2(1,0),0);
			vec4 c = texelFetch(ridges,cell+ivec2(0,1),0);
			vec4 d = texelFetch(ridges,cell+ivec2(1),0);
			vec4 h = vec4(relief_height(a),relief_height(b),relief_height(c),relief_height(d));
			vec2 local = at-near_side;
			float fraction = relief_crossing(h,local,local+dir*stride,y,next_y);
			if (fraction>=0.0) {
				vec2 p = clamp(local+dir*(stride*fraction),vec2(0.0),vec2(1.0));
				float ground = triangular_height(h,p);
				if (ground>=0.5) {
					vec2 illum = mix(mix(a.ba,b.ba,p.x),mix(c.ba,d.ba,p.x),p.y);
					vec2 gradient = p.x+p.y<1.0 ? h.yz-h.xx : h.ww-h.zy;
					return vec4(t+stride*fraction,ground,night ? illum.y : illum.x,length(gradient)/TERRAIN_CELL);
				}
			}
		}
		// Move to the adjacent block at its coarsest common boundary.
		// The metric bias is below two centimetres even at the outer tile.
		t += stride+0.016;
		ivec2 next_cell = ivec2(floor(origin+dir*t));
		ivec2 changed = (cell ^ next_cell);
		int crossed = max(changed.x,changed.y);
		level = min(9,int(floor(log2(float(max(crossed,1)))+0.00001)));
		if (t>68500.0) { break; }
	}
	return vec4(0.0);
}
