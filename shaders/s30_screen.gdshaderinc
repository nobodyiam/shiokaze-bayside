// The joint, sweep and water calculations share a tangent chart in metres.
uniform vec3 screen_origin = vec3(0.0,0.816,-0.437);
uniform vec3 screen_rise = vec3(0.0,0.611162,0.791505);
uniform float screen_hand = 1.0;
uniform bool club_screen = false;

vec3 screen_out() { return vec3(0.0,screen_rise.z,-screen_rise.y); }

bool front_pane(vec3 p, vec3 n) {
	return club_screen ? p.z<0.24 && abs(n.x)<0.40 && n.y>0.45
		: p.z<0.108 && abs(n.x)<0.36 && abs(n.y)>0.53;
}
const float COWL_Y = -0.025;
const vec2 STROKE_RAD = vec2(0.014,1.750);
// Outbound 0 to 1, return 1 to 2. Y is integrated incident rain.
// Z measures travel of freely streaming drops over the pane.
uniform vec3 wipe;

float stroke(float cycle) {
	return mix(STROKE_RAD.x,STROKE_RAD.y,0.5-0.5*cos(PI*cycle));
}
