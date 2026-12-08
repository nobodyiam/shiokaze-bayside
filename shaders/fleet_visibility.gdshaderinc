// Moving emitters in the two road views. The front and rear lenses occupy
// different heights and widths, especially on the six-wheel truck.
uniform vec4 fleet_frame[14];  // x, z, right.x, right.z
uniform vec4 fleet_hull[14];   // half-width and length, lane x, nearby blockers
uniform vec4 fleet_optics[14]; // half-length, front spacing, height, brake
uniform int fleet_size;

// Segment from the pavement to a finite emitter, in the blocker's frame.
// The car sides and the perpendicular to the segment are the separating
// axes. Round the silhouette at the bumpers and feather the penumbra by
// the fraction of the lens subtended at the blocker.
float fleet_clear(vec2 ground, vec2 bulb, vec2 extent) {
	vec2 d = bulb-ground;
	float inv_len = inversesqrt(max(0.0001,dot(d,d)));
	vec2 normal = vec2(d.y,-d.x)*inv_len;
	float radius = extent.y>3.0 ? 0.09 : 0.25;
	float silhouette = dot(abs(normal),extent-radius)+radius;
	float lateral = abs(dot(ground,normal))-silhouette;
	vec2 gap = max(min(ground,bulb),-max(ground,bulb))-extent;
	float edge = max(lateral,max(gap.x,gap.y));
	float fraction = clamp(-dot(ground,d)*inv_len*inv_len,0.0,1.0);
	float soft = 0.016+0.094*fraction;
	return smoothstep(-soft,soft,edge);
}

vec2 fleet_clearance(int i, vec2 ground, float road_x, vec2 p, float reach, float span, int excluded) {
	vec4 frame = fleet_frame[i];
	vec4 hull = fleet_hull[i];
	vec2 offset = vec2(span,-span);
	vec2 result = vec2(1.0);
	// On the inside of a bend, a straight ray can cross the parapet
	// even when both endpoints lie on the deck. Find the lateral
	// extremum of the chord relative to the locally parabolic road.
	float ratio = reach/abs(p.y);
	float bow = (p.x+hull.z-road_x)*ratio*ratio;
	if (abs(bow)>1.2) {
		vec2 start = hull.z+offset;
		vec2 t = clamp(0.5+(road_x-start)/(2.0*bow),vec2(0),vec2(1));
		vec2 crest = mix(start,vec2(road_x),t)+bow*t*(1.0-t);
		result -= smoothstep(vec2(6.28),vec2(6.43),abs(crest));
	}
	int neighbours = int(hull.w) & ~excluded;
	vec2 right = frame.zw;
	vec2 centre = frame.xy+vec2(-right.y,right.x)*sign(p.y)*(abs(p.y)-reach);
	for (int j=0;neighbours>0;j++) {
		bool active_bit = (neighbours & 1)!=0;
		neighbours = neighbours >> 1;
		if (!active_bit) { continue; }
		vec4 blocker = fleet_frame[j];
		mat2 basis = transpose(mat2(blocker.zw,vec2(-blocker.w,blocker.z)));
		vec2 at = basis*(ground-blocker.xy);
		vec2 source = basis*(centre-blocker.xy);
		vec2 arm = basis*(span*right);
		vec2 size = fleet_hull[j].xy;
		result *= vec2(fleet_clear(at,source+arm,size),fleet_clear(at,source-arm,size));
	}
	return result;
}
