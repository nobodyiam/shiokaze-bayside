extends SceneTree
## Run with --write-movie /tmp/dock.avi --fixed-fps 60. Trim 20 seconds
## starting at the printed bridge cue. All controls use the normal input map.
const Pilot = preload("res://tests/pilot.gd")
const DT := 1.0 / 60.0
var game
var pilot := Pilot.new()
var ticks := 0
var last_section := ""
var frame_times: Array[float] = []
var previous_time := 0
var slowest_ms := 0.0
var slowest_station := 0.0
var skips_at_bridge := -1
var previous_s := -1.0
var previous_gear := 0
var clip_tick := -1
var drift_pass := "--drift" in OS.get_cmdline_user_args()
var brake_entry := "--brake-entry" in OS.get_cmdline_user_args()
var grip_entry := "--grip-entry" in OS.get_cmdline_user_args()
var water_line := "--water-line" in OS.get_cmdline_user_args()
var unwind_entry := "--unwind" in OS.get_cmdline_user_args()
var brake_peak := Vector2.ZERO
var valve_cycles := 0
var valve_open := false
var power_exit := "--power-exit" in OS.get_cmdline_user_args()
var exit_spin := Vector2.ZERO
var top_end := "--top-end" in OS.get_cmdline_user_args()
var sunbreak := "--sunbreak" in OS.get_cmdline_user_args()
var freight_pass := "--freight" in OS.get_cmdline_user_args()
var drift_start := -1
var peak_slip := 0.0
var pursuit := "--pursuit" in OS.get_cmdline_user_args() or "--passenger" in OS.get_cmdline_user_args() or "--wheel-camera" in OS.get_cmdline_user_args()

# Inspect wheel contact and suspension travel under real-time interpolation.
# Run after the driving camera. Keep the same controls, physics and mix.
class LowCamera extends Node:
	func _physics_process(_dt: float) -> void:
		var race = get_parent()
		var s: float = race.route_s
		if s<400.0:
			return
		var body: Transform3D = race.car.global_transform
		var tunnel := smoothstep(859,1150,s)*(1.0-smoothstep(1510,1778,s))
		var side := Vector3(-3.78,0.64,3.85).lerp(Vector3(-3.27,0.59,5.12),smoothstep(715,899,s))
		side = side.lerp(Vector3(-1.43,0.68,7.12),smoothstep(1820,2010,s))
		race.camera.global_position = body*side.lerp(Vector3(0.30,0.91,8.95),tunnel)
		race.camera.fov = lerpf(37.0,32.0,tunnel)
		race.camera.look_at(body*Vector3(0,lerpf(0.60,1.16,tunnel),lerpf(0.56,0.0,tunnel)))
		race.harbor_track.reflect_wet_road(race.camera)

# Framed on the front contact patch during heavy braking. The body and the rim
# stay visible together, so a stopped wheel can be read against moving asphalt.
class BrakeWheel extends Node:
	func _physics_process(_dt: float) -> void:
		var race = get_parent()
		var s: float = race.route_s
		if s<1180.0: return
		var hub: Vector3 = race.car.uprights[0].position
		var eye := Vector3(-2.95,0.83,4.20)
		var aim := Vector3(-0.2,0.60,0.0)
		var close := smoothstep(1430.0,1675.0,s)*(1.0-smoothstep(1815.0,1910.0,s))
		eye = eye.lerp(hub+Vector3(-1.83,0.34,-0.79),close)
		aim = aim.lerp(hub+Vector3(0.06,0.01,0.26),close)
		race.camera.global_position = race.car.global_transform*eye
		race.camera.fov = lerpf(47.0,40.0,close)
		race.camera.look_at(race.car.global_transform*aim)
		race.harbor_track.reflect_wet_road(race.camera)

class WaterCamera extends Node:
	func _physics_process(_dt: float) -> void:
		var race = get_parent()
		var s: float = race.route_s
		var orbit := -0.29+2.60*smoothstep(1442.0,1644.0,s)-2.34*smoothstep(1740.0,1925.0,s)
		var near_wheel := smoothstep(1500.0,1665.0,s)*(1.0-smoothstep(1740.0,1880.0,s))
		var eye := Vector3(2.90*sin(orbit),lerpf(1.42,0.65,near_wheel),6.40*cos(orbit))
		var aim := Vector3(0.39*near_wheel,0.60,-0.46*near_wheel)
		race.camera.global_position = race.car.global_transform*eye
		race.camera.look_at(race.car.global_transform*aim)
		race.camera.fov = lerpf(47.0,39.0,near_wheel)
		race.harbor_track.reflect_wet_road(race.camera)

# Track the loaded outside front tyre after the portal. Move behind the
# bumper before crossing lanes so the pass never intersects the coachwork.
class WheelCamera extends Node:
	func _physics_process(_dt: float) -> void:
		var race = get_parent()
		var s: float = race.route_s
		if s<510.0: return
		var body: Transform3D = race.car.global_transform
		var bridge := smoothstep(716,1004,s)
		var eye := Vector3(-2.39,0.42,-2.16).lerp(Vector3(-2.43,0.55,3.54),bridge)
		var aim := Vector3(-0.49,0.39,-1.03).lerp(Vector3(-0.42,0.48,1.00),bridge)
		var gate := smoothstep(990,1196,s)
		eye = eye.lerp(Vector3(-0.46,0.83,6.80),gate)
		aim = aim.lerp(Vector3(0.0,0.86,0.42),gate)
		var pass_truck := smoothstep(1290,1512,s)
		eye = eye.lerp(Vector3(2.70,0.62,3.24),pass_truck)
		aim = aim.lerp(Vector3(0.45,0.48,0.83),pass_truck)
		var corner := smoothstep(1555,1816,s)
		eye = eye.lerp(Vector3(2.38,0.38,-1.99),corner)
		aim = aim.lerp(Vector3(0.57,0.35,-1.05),corner)
		# The Turbo draws alongside on the right at the end of the run.
		var duel := smoothstep(1880,1968,s)
		eye = eye.lerp(Vector3(-0.49,0.71,-4.58),duel)
		aim = aim.lerp(Vector3(-0.18,0.64,-0.98),duel)
		race.camera.global_position = body*eye
		race.camera.look_at(body*aim)
		race.camera.fov = 40.0+4.0*gate-5.0*corner
		race.harbor_track.reflect_wet_road(race.camera)

# Optional continuous inspection pass for this specific driving line.
# Stay within the parapets and tuck back in before passing the box truck.
class Walkaround extends Node:
	func _physics_process(_dt: float) -> void:
		frame(get_parent())

	static func frame(race) -> void:
		var s: float = race.route_s
		if s<595.0 or s>2120.0:
			return
		var body: Transform3D = race.car.global_transform
		var arc := smoothstep(716.0,1098.0,s)
		var angle := deg_to_rad(151.0)*(1.0-arc)
		var shoulder := Vector3(sin(angle),0.0,cos(angle))
		var gate := smoothstep(946.0,1146.0,s)
		var wheel := smoothstep(1224.0,1420.0,s)*(1.0-smoothstep(1508.0,1650.0,s))
		var exit_side := smoothstep(1727.0,1860.0,s)*(1.0-smoothstep(1870.0,2026.0,s))
		var station := shoulder*lerpf(5.45,7.44,gate)
		station.y = lerpf(0.74,1.32,gate)
		station = station.lerp(Vector3(-2.28,0.57,4.64),wheel)
		station = station.lerp(Vector3(2.21,0.79,5.32),exit_side)
		var centre := gate*(1.0-wheel)*(1.0-exit_side)
		var target := Vector3(0.0,lerpf(0.64,1.08,centre),0.61*shoulder.z)
		# Ease in beside the bumper as the truck's left lens comes into
		# view. Stay inside the player's lane until the truck is behind.
		var passing := smoothstep(1016.0,1162.0,s)*(1.0-smoothstep(1176.0,1318.0,s))
		station = station.lerp(Vector3(1.13,0.69,5.04),passing)
		target = target.lerp(Vector3(0.08,0.77,1.06),passing)
		race.camera.global_position = body*station
		race.camera.look_at(body*target)
		race.camera.fov = lerpf(35.5,37.0,gate)
		race.harbor_track.reflect_wet_road(race.camera)

# A second driving line. Pass the truck and the Turbo on the left,
# brake for the first turn, then catch the Turbo on corner exit.
class Pursuit extends Node:
	static func controls(race, pilot, steer: float) -> Vector3:
		var s: float = race.route_s
		var gas := 1.0
		var brake := 0.0
		if s>=458.0 and s<755.0:
			gas = 0.0
			brake = 0.82 if s<518.0 else 0.0
		elif s>=1505.0 and s<1820.0:
			gas = smoothstep(1678.0,1820.0,s)
			brake = 0.88*smoothstep(1527.0,1547.0,s)*(1.0-smoothstep(1664.0,1678.0,s))
		if s>675.0 and s<1950.0:
			steer = pilot._command(-2.88*smoothstep(710,875,s),race.lateral,race.lateral_v)
		return Vector3(gas,brake,steer)

	func _physics_process(_dt: float) -> void:
		frame(get_parent())

	static func frame(race) -> void:
		var s: float = race.route_s
		if s<595.0:
			return
		var body: Transform3D = race.car.global_transform
		var angle := deg_to_rad(148.0)*(1.0-smoothstep(710,1042,s))
		var shoulder := Vector3(sin(angle),0.0,cos(angle))
		var eye := shoulder*5.52+Vector3.UP*0.65
		var aim := Vector3(0,0.63,0.47*shoulder.z)
		# Trail the last bumper as the Turbo crosses the frame. The
		# camera cannot collide with the truck in the outside lane.
		var chase := smoothstep(970,1164,s)
		var lead: float = race.track.station_gap(s,race.rivals[0].s) if not race.rivals.is_empty() else 0.0
		# Ease through zero relative distance when the cars trade places.
		var back := minf(6.0,0.5*(sqrt(lead*lead+2.25)-lead))
		var slide := smoothstep(1135,1310,s)*(1.0-smoothstep(1377,1597,s))
		var behind := Vector3(0.44+4.03*slide,0.94-0.24*slide,7.82+back)
		eye = eye.lerp(behind,chase)
		aim = aim.lerp(Vector3(1.26,0.79,0.62+back*0.63),chase)
		var exit := smoothstep(1532,1688,s)
		var bank := smoothstep(1688,1850,s)
		eye = eye.lerp(Vector3(0.38+2.20*bank,1.27-0.55*bank,7.04-1.09*bank),exit)
		aim = aim.lerp(Vector3(0.25,0.99-0.29*bank,0.29),exit)
		var finish := smoothstep(1882,2024,s)
		eye = eye.lerp(Vector3(0.43,0.93,8.65),finish)
		aim = aim.lerp(Vector3(0.96,0.84,0.24),finish)
		race.camera.global_position = body*eye
		race.camera.look_at(body*aim)
		race.camera.fov = 36.2 + 3.6*chase - 3.7*exit + 13.0*finish
		race.harbor_track.reflect_wet_road(race.camera)

# Cabin inspection from a rigid passenger-side camera, using the same inputs and interior mix.
class Passenger extends Node:
	func _ready() -> void:
		get_parent().sound.cabin = true

	func _physics_process(_dt: float) -> void:
		var race = get_parent()
		var shell: Transform3D = race.car.coachwork.global_transform
		race.camera.global_position = shell*Vector3(-0.385,1.103,0.060)
		race.camera.look_at(shell*Vector3(0.35,0.990,0.232),shell.basis.y)
		race.camera.fov = 43.0
		race.harbor_track.reflect_wet_road(race.camera)

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	game = load("res://game.tscn").instantiate()
	game.profiles.path = "user://dock-capture-%d.save" % OS.get_process_id()
	game.profiles.legacy_path = game.profiles.path + ".old"
	root.add_child(game)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--car="):
			var slot := arg.trim_prefix("--car=").to_int()-1
			if slot<0 or slot>=game.buttons.size():
				push_error("Choose a garage car from 1 to 5")
				quit(2)
				return
			game.buttons[slot].pressed.emit()
	game.profiles.current().level = 0 if pursuit else 1
	if "--night" in OS.get_cmdline_user_args():
		game.time_button.pressed.emit()
	if drift_pass or power_exit or brake_entry or grip_entry or water_line or unwind_entry or sunbreak or top_end:
		game._start_harbor(false)
	else:
		game.harbor_button.pressed.emit()
	var passenger_seat := "--passenger" in OS.get_cmdline_user_args()
	if "--cockpit" in OS.get_cmdline_user_args() and not passenger_seat:
		game._cycle_camera()
		game._cycle_camera()
	var orbit := "--walkaround" in OS.get_cmdline_user_args()
	if passenger_seat:
		var passenger := Passenger.new()
		passenger.process_physics_priority = 1
		game.add_child(passenger)
	elif water_line and not game.cockpit:
		var camera := WaterCamera.new()
		camera.process_physics_priority = 1
		game.add_child(camera)
	elif "--brake-wheel" in OS.get_cmdline_user_args() and not game.cockpit:
		var brake_camera := BrakeWheel.new()
		brake_camera.process_physics_priority = 1
		game.add_child(brake_camera)
	elif "--wheel-camera" in OS.get_cmdline_user_args():
		var wheel_camera := WheelCamera.new()
		wheel_camera.process_physics_priority = 1
		game.add_child(wheel_camera)
	elif not game.cockpit and (pursuit or orbit or "--low-camera" in OS.get_cmdline_user_args()):
		var camera: Node = Pursuit.new() if pursuit else (Walkaround.new() if orbit else LowCamera.new())
		camera.process_physics_priority = 1
		game.add_child(camera)
	# Keep the normal race mix available, and allow an isolated game-audio comparison.
	if "--no-music" in OS.get_cmdline_user_args():
		game.music_on = false
		game.music.stop()
		game._update_hud()
	if "--no-hud" in OS.get_cmdline_user_args():
		game.menu.get_parent().hide()
		for other in game.rivals: other.tag.hide()
		game.replay.nameplate.hide()
	physics_frame.connect(_drive)
	process_frame.connect(_measure)
	RenderingServer.frame_post_draw.connect(_bend_draw)

var last_draw := 0
var bend_intervals: Array[float] = []
var late := 0

func _bend_draw() -> void:
	# Measure render callbacks separately from idle ticks. These are wall
	# intervals, not GPU timings or the physical monitor refresh times.
	if game.route_s<1680.0 or game.route_s>=1974.0:
		return
	var now := Time.get_ticks_usec()
	if last_draw!=0:
		var ms := (now-last_draw)*0.001
		bend_intervals.append(ms)
		if ms>1000.0/60.0:
			late += 1
	last_draw = now

func _measure() -> void:
	var now := Time.get_ticks_usec()
	if previous_time != 0 and clip_tick>=0 and (ticks-clip_tick)*DT<=20.0:
		var interval_ms := (now-previous_time)/1000.0
		frame_times.append(interval_ms)
		if interval_ms>slowest_ms:
			slowest_ms = interval_ms
			slowest_station = game.route_s
	previous_time = now

func _drive() -> void:
	var s: float = game.route_s
	var cue := 2510.0 if freight_pass else (900.0 if power_exit or brake_entry else 699.0)
	if drift_pass: cue = 964.0
	if grip_entry or water_line or unwind_entry: cue = 1000.0
	if sunbreak and not freight_pass:
		cue = 126.0
	if top_end: cue = 86.0
	if clip_tick<0 and s>=cue:
		clip_tick = ticks
		print("BRIDGE CUE %.5f s | %.1f m" % [ticks*DT,s])
		print("BRIDGE MOVIE FRAME ",Engine.get_process_frames())
	if previous_gear>game.transmission.gear:
		print("DOWNSHIFT %.3f s | %.1f m | %d to %d" % [ticks*DT,s,previous_gear,game.transmission.gear])
	previous_gear = game.transmission.gear
	if previous_s>=0.0 and s>previous_s:
		for axle: float in [game.car.front_station,game.car.rear_station]:
			var station: float = game.track.crossed_joint(previous_s+axle,s+axle)
			if station>=0.0:
				var crossing := (ticks-1+(station-previous_s-axle)/(s-previous_s))*DT
				print("JOINT %.0f m | %s | %.5f s" % [station,"front" if axle>0 else "rear",crossing])
	previous_s = s
	if s>=cue-49.0 and skips_at_bridge<0 and game.sound.playback!=null:
		skips_at_bridge = game.sound.playback.get_skips()
	var gas := 1.0
	var brake := 0.0
	if not (top_end or sunbreak) and s>=458 and s<735:
		gas = 0.0
		brake = 0.84 if s<613 else 0.0
	elif s>=1485 and s<1815:
		gas = 0.0
		if s>=1501 and s<1680:
			brake = 0.88*smoothstep(1501,1515,s)*(1.0-smoothstep(1662,1680,s))
		elif s>=1725:
			gas = smoothstep(1725,1815,s)
	if top_end and s>=845.0 and s<1010.0:
		gas = 0.0
	var steer := pilot.steer(game,DT)
	if (grip_entry or water_line) and s>=1280.0:
		var pedals := pilot.pedals(game)
		gas = pedals.x
		brake = pedals.y
	if water_line and s>1490.0 and s<1760.0:
		steer = pilot.hold_lane(game,2.18)
	if freight_pass and s>=3180.0 and s<3744.0:
		# Carry speed under the railway and ease off for the decreasing radius.
		var target := lerpf(63.0,45.0,smoothstep(3210.0,3532.0,s))
		gas = clampf((target-game.speed_value)*0.22,0.0,0.78)
		brake = clampf((game.speed_value-target)*0.16,0.0,0.87)
	if pursuit:
		var request := Pursuit.controls(game,pilot,steer)
		gas = request.x
		brake = request.y
		steer = request.z
	var handbrake := 0.0
	if unwind_entry and s>=1290.0:
		var approach := sqrt(44.0*44.0+2.0*5.7*maxf(0.0,1625.0-s))
		gas = clampf((approach-game.speed_value)*0.46,0.0,0.72)
		brake = clampf((game.speed_value-approach)*0.40,0.0,0.76)
		if s>=1500.0: steer = pilot.hold_lane(game,-0.65)
		if s>=1742.0 and drift_start<0: drift_start = ticks
		if drift_start>=0:
			var age := ticks-drift_start
			if age<76:
				gas = 0.0
				brake = 0.0
				steer = -1.0 if age<22 else -0.18
				if age in [0,22,50,73]:
					print("UNWIND tick %d time %.2f km/h %.2f lane %.3f handwheel %.1f front %.3f lateral %.3f" %
						[age,ticks*DT,game.speed_value*3.6,game.lateral,rad_to_deg(game.car.rack_angle*game.car.STEERING_RATIO),
						game.axle_slip.side_force.x,game.lateral_acceleration])
			else:
				var pedals := pilot.pedals(game)
				gas = pedals.x
				brake = pedals.y
				steer = pilot.steer(game,DT)
	if brake_entry:
		if s>=1500.0 and drift_start<0:
			steer = pilot.hold_lane(game,3.10)
		if s>=1310.0 and drift_start<0:
			var approach := sqrt(38.0*38.0+2.0*5.8*maxf(0.0,1648.0-s))
			gas = clampf((approach-game.speed_value)*0.45,0.0,0.70)
			brake = clampf((game.speed_value-approach)*0.44,0.0,0.74)
		if s>=1705.0 and drift_start<0:
			drift_start = ticks
			print("BRAKE PEDAL %.4f s | %.2f km/h | lane %.2f" % [ticks*DT,game.speed_value*3.6,game.lateral])
		if drift_start>=0:
			var age := ticks-drift_start
			if age<110:
				gas = 0.0
				brake = 1.0-smoothstep(42,65,age)
				steer = -0.68*smoothstep(14,24,age)*(1.0-smoothstep(65,84,age))
				brake_peak = brake_peak.max(game.brakes.slip)
				var opening: bool = game.brakes.venting.has(true)
				if opening and not valve_open: valve_cycles += 1
				valve_open = opening
			elif s<1890.0:
				steer = pilot.hold_lane(game,-0.45)
				gas = lerpf(0.30,0.72,smoothstep(1770.0,1870.0,s))
				brake = 0.0
			if age==90:
				print("BRAKE RELEASE peak %s recovered %s | %d valve cycles | lane %.2f contacts %d" % [brake_peak,game.brakes.slip,valve_cycles,game.lateral,game.hits])
	if power_exit:
		if s>=1510.0 and drift_start<0:
			steer = pilot._command(3.65,game.lateral,game.lateral_v)
		if s>=1330.0 and drift_start<0:
			# Maintain the same entry speed in each car; use the service brake.
			var approach := sqrt(25.0*25.0+2.0*8.15*maxf(0.0,1683.0-s))
			gas = clampf((approach-game.speed_value)*0.45,0.0,0.68)
			brake = clampf((game.speed_value-approach)*0.50,0.0,1.0)
		if s>=1704.0 and drift_start<0:
			drift_start = ticks
			print("POWER TURN ",ticks*DT," s | ",game.lateral," m lane | ",game.speed_value*3.6," km/h")
		if drift_start>=0:
			var age := ticks-drift_start
			if age<115:
				steer = -0.76 if age<49 else (0.64 if age<77 else 0.0)
				gas = 0.10 if age<9 else (0.99 if age<64 else 0.30)
				brake = 0.0
				peak_slip = maxf(peak_slip,absf(game.axle_slip.angle))
				exit_spin = exit_spin.max(game.axle_slip.wheelspin)
			elif s<1885.0:
				# Open the steering as the car settles and feed the throttle back in.
				steer = pilot.hold_lane(game,-0.45)
				gas = lerpf(0.30,0.68,smoothstep(1760.0,1870.0,s))
				brake = 0.0
			if age==77:
				print("POWER EXIT peak %.2f residual %.2f deg | front/rear %s m/s | contacts %d" % [rad_to_deg(peak_slip),rad_to_deg(game.axle_slip.angle),exit_spin,game.hits])
	if drift_pass:
		if s>=1510.0 and drift_start<0:
			steer = pilot._command(3.55,game.lateral,game.lateral_v)
		if s>=1330.0 and drift_start<0:
			var approach := sqrt(38.5*38.5+2.0*6.8*maxf(0.0,1665.0-s))
			gas = clampf((approach-game.speed_value)*0.45,0.0,0.68)
			brake = clampf((game.speed_value-approach)*0.50,0.0,0.98)
		if s>=1684.0 and drift_start<0:
			drift_start = ticks
			print("TURN IN ",s," lane ",game.lateral," speed ",game.speed_value)
		if drift_start>=0:
			var age := ticks-drift_start
			if age<77:
				steer = -0.90 if age<33 else 0.94
				handbrake = float(age>7 and age<33)
				gas = 0.05 if age<33 else 0.42
				brake = 0.0
				peak_slip = maxf(peak_slip,absf(game.axle_slip.angle))
			if age==77:
				print("COUNTERSTEER peak %.2f residual %.2f deg | contacts %d" % [rad_to_deg(peak_slip),rad_to_deg(game.axle_slip.angle),game.hits])
	for control in [["pad_left",maxf(0,-steer)],["pad_right",maxf(0,steer)],["pad_gas",gas],["pad_brake",brake],["handbrake",handbrake]]:
		if control[1]>0.0:
			Input.action_press(control[0],control[1])
		else:
			Input.action_release(control[0])
	var section: String = game.track.section_name(s)
	if section!=last_section or ticks%60==0:
		print("RUN %.3f s | %.0f m | %s | %d km/h | gear %d | contacts %d" % [ticks*DT,s,section,game.speed_value*3.6,game.transmission.gear,game.hits])
	if top_end and ticks%15==0:
		print("SOURCE %.3f rpm %.4f throttle %.3f terminal %.3f scrub %.3f" % [ticks*DT,game.sound.rpm,game.sound.throttle,game.sound.terminal_load,game.sound.scrub])
	if sunbreak and ticks%60==0:
		print("CLOUD %.2f s | %.1f m | %.4f direct energy" % [ticks*DT,s,game.skylight.light_energy])
	last_section = section
	ticks += 1
	if (sunbreak or top_end or s>=(2116 if pursuit else 1974)) and clip_tick>=0 and ticks-clip_tick>1201:
		print("END FRAME ",Engine.get_process_frames()," | segment audio underruns ",game.sound.playback.get_skips()-skips_at_bridge if game.sound.playback!=null else 0)
		if not frame_times.is_empty():
			frame_times.sort()
			print("frame interval median/p95/p99/max %.1f / %.1f / %.1f / %.1f ms" % [frame_times[frame_times.size()/2],frame_times[int(frame_times.size()*0.95)],frame_times[int(frame_times.size()*0.99)],frame_times.back()])
			print("slowest frame at %.1f m across %d frames" % [slowest_station,frame_times.size()])
		physics_frame.disconnect(_drive)
		process_frame.disconnect(_measure)
		RenderingServer.frame_post_draw.disconnect(_bend_draw)
		if not bend_intervals.is_empty():
			bend_intervals.sort()
			var count := bend_intervals.size()
			print("1680–1974 m post-draw median/p95 %.2f / %.2f ms | over 1/60 s %d of %d" %
				[bend_intervals[count/2],bend_intervals[int(count*0.95)],late,count])
		if "--with-replay" in OS.get_cmdline_user_args():
			game.set_physics_process(false)
			while not game.finished:
				game._run_step(DT,1.0,0.0,pilot.steer(game,DT))
			game.watch_corner.pressed.emit()
			print("REPLAY FIRST ",Engine.get_process_frames()," count ",game.corner_film.frames.size())
			physics_frame.connect(_film_tick)
			return
		_finish()

func _film_tick() -> void:
	if game.corner_film.cursor>=0:
		game.corner_film.advance(game,DT)
		return
	physics_frame.disconnect(_film_tick)
	print("REPLAY END ",Engine.get_process_frames())
	_finish()

func _finish() -> void:
	var save_path: String = game.profiles.path
	game.queue_free()
	await process_frame
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	quit()
