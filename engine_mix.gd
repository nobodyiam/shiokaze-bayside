extends RefCounted
## Procedural exhaust, intake and road noise. The Z uses one 720° inline-six cycle.
var phase_a:=0.0
var phase_b:=0.0
var load_level:=0.0
var on:=false
var rpm:=0.0
var throttle := 0.0
var terminal_load := 0.0
var sustained := 0.0
var silencer_low := 0.0
var silencer_body := 0.0
var voice := 0
var shifting := false
var rev_match := 0.0
const CYCLE_SIZE := 4096
var power_cycle := PackedFloat32Array()
var coast_cycle := PackedFloat32Array()
var rendered_rpm := 0.0
var crank := 0.0
var manifold := 0.0
var boost := 0.0
var release_air := 0.0
var compressor_ring := Vector2.ZERO
var source_gain := 1.0
var valve_low := 0.0
var valve_high := 0.0
var wind_low := 0.0
var air_pressure := Vector2.ONE
var wake_shear := Vector2.ZERO
var buffet_gain := Vector2.ZERO
var buffet_body := Vector2.ZERO
var port_air := Vector2.ZERO
var passing_air := Vector2.ZERO
var window_gain := Vector2.ZERO
var window_rumble := Vector2.ZERO
var cabin := false
var cabin_mix := 0.0
var cabin_low := Vector2.ZERO
var cabin_pole := 0.32
var cabin_return := Vector2.ZERO
var cabin_delay := Vector2i.ZERO
var window_body := Vector2.ZERO
var cabin_line := PackedFloat32Array()
var cabin_cursor := 0
var cabin_motor := Vector3.ZERO
var ear_delay_target := 0.0
var ear_delay := 0.0
var far_ear_low := 0.0
var exhaust_pressure := 0.0
var exhaust_flow := 0.0
var cycle_gain := 1.0
var intake_low := 0.0
var exhaust_low := 0.0
var road_speed := 0.0
const Exhaust = preload("res://exhaust_recordings.gd")
var recordings: Array[Exhaust] = []
var outlet := preload("res://s30_outlet.gd").new()
var driven_slip := 0.0
var listener_x := 0.0
var wall_profile := Vector4(7.08,7.08,0,0)
var wall_delay := Vector2.ZERO
var wall_gain := Vector2.ZERO
var enclosed := 0.0
var spray_level := 0.0
var puddle_mm := Vector2.ZERO
var arch_water := Vector2.ZERO
var wet_noise := 0.0
var sample_clock := 0
var last_joint_time := -10.0
var last_joint_sample := 0
var last_front_station := -1.0
var last_front_sample := 0
var joint_start := PackedInt64Array([-100000,-100000])
var pending_joint := PackedFloat64Array([-1.0,-1.0])
var buffer_capacity := 0
var output_lead_seconds := 0.0
var joint_strength := Vector2.ZERO
var deck := preload("res://deck_contact_sound.gd").new()
var tunnel_mix := 0.0
var in_port := false
var geometric_returns := false
var early := preload("res://port_echo_taps.gd").new()
var bore := preload("res://port_reverb.gd").new()
var scrub := 0.0
var shoulder_slip := 0.0
var shoulder_gain := Vector2.ZERO
var load_transfer := 0.0
var contact := preload("res://tire_sound.gd").new()
var patches := preload("res://wheel_patch_audio.gd").new()
var located_tyres := false
var noise := RandomNumberGenerator.new()
var echo_line := PackedFloat32Array()
var echo_index := 0
var playback:AudioStreamGeneratorPlayback
const RATE=22050.0
const HALF_EAR_SPAN := 0.088
const EAR_TRANSIT := 2.0*HALF_EAR_SPAN*RATE/343.0

# The worker has no scene-tree dependencies. Lock at block boundaries so
# the physics scheduler sees a consistent sample clock and queue depth.
var mutex := Mutex.new()
var quitting := false
const TARGET_FRAMES := 1280
const MAX_BLOCK := 384

func prepare() -> void:
	outlet.prepare()
	contact.load_surface()
	patches.prepare(contact.road)
	_build_six_cycles()
	for index in Exhaust.LOOPS.size():
		recordings.append(Exhaust.new(index))
	deck.fit(0.305,2.305)
	echo_line.resize(2663)
	cabin_line.resize(512)

func fit_cabin(seat: Vector3, motor: Vector3, half_width: float) -> void:
	cabin_motor = motor
	aim_cabin(Transform3D(Basis.IDENTITY,seat))
	# First side-glass returns relative to the engine's direct arrival.
	var direct := seat.distance_to(motor)
	for i in 2:
		var wall := half_width*(-1.0 if i==0 else 1.0)
		var image := Vector3(2.0*wall-motor.x,motor.y,motor.z)
		var path := seat.distance_to(image)
		cabin_delay[i] = clampi(roundi((path-direct)*RATE/343.0),1,511)
		cabin_return[i] = 0.16*direct/path
	var cutoff := clampf(2100.0/maxf(0.82,direct),970.0,2250.0)
	cabin_pole = 1.0-exp(-TAU*cutoff/RATE)

func aim_cabin(head: Transform3D) -> void:
	# Signed extra path, in samples, from the engine bay to the farther ear.
	var centre := cabin_motor-head.origin
	var half_span := head.basis.x*HALF_EAR_SPAN
	ear_delay_target = ((centre+half_span).length()-(centre-half_span).length())*RATE/343.0

func serve() -> void:
	while true:
		mutex.lock()
		if quitting:
			mutex.unlock()
			return
		var queued := buffer_capacity-playback.get_frames_available()
		var frames := mini(mini(buffer_capacity,TARGET_FRAMES)-queued,MAX_BLOCK)
		if frames>0:
			playback.push_buffer(render(frames/RATE,frames))
		mutex.unlock()
		if frames<MAX_BLOCK:
			OS.delay_usec(4500)

func clear_road_audio() -> void:
	outlet.clear()
	driven_slip = 0.0
	scrub = 0.0
	shoulder_slip = 0.0
	shoulder_gain = Vector2.ZERO
	contact.tread_low = Vector2.ZERO
	contact.tread_band = Vector2.ZERO
	contact.clear()
	patches.clear()
	patches.phase = 0.0
	patches.cursor = 0
	contact.roll_phase = 0.0
	puddle_mm = Vector2.ZERO
	arch_water = Vector2.ZERO
	last_joint_time = -10.0
	last_front_station = -1.0
	joint_start.fill(-100000)
	pending_joint.fill(-1.0)
	joint_strength = Vector2.ZERO
	tunnel_mix = 0.0
	air_pressure = Vector2.ONE
	wake_shear = Vector2.ZERO
	buffet_gain = Vector2.ZERO
	buffet_body = Vector2.ZERO
	port_air = Vector2.ZERO
	passing_air = Vector2.ZERO
	window_gain = Vector2.ZERO
	window_rumble = Vector2.ZERO
	window_body = Vector2.ZERO
	cabin_mix = 0.0
	cabin_low = Vector2.ZERO
	cabin_line.fill(0.0)
	cabin_cursor = 0
	ear_delay = ear_delay_target
	far_ear_low = 0.0
	wall_delay = Vector2.ZERO
	wall_gain = Vector2.ZERO
	wall_profile = Vector4(7.08,7.08,0,0)
	enclosed = 0.0
	echo_line.fill(0.0)
	manifold = 0.0
	boost = 0.0
	release_air = 0.0
	compressor_ring = Vector2.ZERO
	valve_low = 0.0
	valve_high = 0.0
	source_gain = 1.0
	early.clear()
	bore.clear()
	rev_match = 0.0
	exhaust_low = 0.0
	rendered_rpm = 0.0

func approach_axle(front: bool, station: float, seconds_to_hit: float, speed_mps: float, axle_interval := 0.0) -> void:
	if playback==null:
		return
	var axle := 0 if front else 1
	if station<0.0:
		if pending_joint[axle]>=0.0 and joint_start[axle]+deck.first[axle]>=sample_clock:
			joint_start[axle] = -100000
			pending_joint[axle] = -1.0
		return
	if pending_joint[axle]==station and joint_start[axle]+deck.first[axle]<sample_clock:
		return
	# Samples already submitted to Godot will play before the next block.
	# Update the prediction until the attack actually enters that block.
	var queued := buffer_capacity-playback.get_frames_available()
	# The generator has already handed one block to the mixer. That block and
	# the device's output queue are downstream of get_frames_available().
	var mix_period := clampf(AudioServer.get_time_since_last_mix()+AudioServer.get_time_to_next_mix(),0.0,0.05)
	var lead := seconds_to_hit-output_lead_seconds-mix_period
	var prediction := sample_clock-queued+roundi(lead*RATE)
	if not front and axle_interval>0.0 and axle_interval<0.08:
		# Both wheels cross one strip within a few physics ticks. Use the same
		# mixer clock for their attacks even if another output block was queued
		# between the two predictions.
		var paired := -1
		if pending_joint[0]==station:
			paired = joint_start[0]
		elif last_front_station==station:
			paired = last_front_sample
		if paired>=0:
			var rear_sample := paired+roundi(axle_interval*RATE)
			if absi(rear_sample-prediction)<roundi(0.05*RATE):
				prediction = rear_sample
	joint_start[axle] = maxi(sample_clock,prediction)
	joint_strength[axle] = smoothstep(0.0,46.0,speed_mps)
	pending_joint[axle] = station

func strike_axle(front: bool, time_s: float, speed_mps: float, station: float) -> void:
	var axle := 0 if front else 1
	if front:
		last_front_station = station
		last_front_sample = joint_start[0] if pending_joint[0]==station else sample_clock
	if pending_joint[axle]==station:
		pending_joint[axle] = -1.0
		last_joint_time = time_s
		last_joint_sample = joint_start[axle]
		return
	var at_sample := sample_clock
	if time_s>=last_joint_time and time_s-last_joint_time<0.35:
		# Preserve sub-tick axle spacing when the mixer and physics run at different rates.
		at_sample = maxi(sample_clock,last_joint_sample+roundi((time_s-last_joint_time)*RATE))
	joint_start[axle] = at_sample
	joint_strength[axle] = smoothstep(0,46,speed_mps)
	last_joint_time = time_s
	last_joint_sample = at_sample

func _build_six_cycles() -> void:
	# Pressure at the collector: six exhaust events every two crank revolutions.
	# Slight differences between runners put energy below the firing frequency.
	var runners := [1.0,0.82,0.94,0.86,1.04,0.77]
	power_cycle.resize(CYCLE_SIZE)
	coast_cycle.resize(CYCLE_SIZE)
	for i in CYCLE_SIZE:
		var cycle := float(i)/CYCLE_SIZE
		var event := cycle*6.0
		var tooth := fmod(event,1.0)
		var pressure := sin(TAU*tooth) + 0.42*sin(TAU*2.0*tooth-0.45) + 0.24*sin(TAU*3.0*tooth-0.85)
		var edge := exp(-tooth*7.5)*sin(TAU*tooth*6.0)
		var body := 0.25*sin(TAU*cycle*3.0) + 0.12*sin(TAU*cycle*2.0)
		power_cycle[i] = (pressure*0.41 + edge*0.30)*runners[floori(event)] + body
		coast_cycle[i] = sin(TAU*event)*0.20 + sin(TAU*event*2.0+0.7)*0.085 + body*0.68

func _six_sample(step: float, hiss: float) -> float:
	crank += step
	if crank>=CYCLE_SIZE:
		crank -= CYCLE_SIZE
		cycle_gain = noise.randf_range(0.94,1.06)
	var i := int(crank)
	var j := (i+1) % CYCLE_SIZE
	var weight := crank-i
	var loaded := lerpf(power_cycle[i],power_cycle[j],weight)
	var coast := lerpf(coast_cycle[i],coast_cycle[j],weight)
	# Port turbulence follows the exhaust pulses, intake and wastegate sit above it.
	intake_low += 0.23*(hiss-intake_low)
	wind_low += 0.045*(hiss-wind_low)
	var rasp := intake_low*absf(loaded)*manifold*0.43
	var collector := lerpf(coast,loaded*cycle_gain,manifold)
	# An exhaust resonance around 540 Hz stays at pipe pitch as firing pitch rises.
	exhaust_flow += 0.154*(collector-exhaust_pressure-0.66*exhaust_flow)
	exhaust_pressure += 0.154*exhaust_flow
	return (collector*0.88+exhaust_flow*0.25+rasp)*load_level

func _update_induction(dt: float, pedal: float) -> void:
	# Exhaust energy spools the turbine under load. A closing throttle can
	# unload the compressor even when an analogue pedal moves in small steps.
	var inlet := maxf(rev_match,pedal)
	var demand := inlet*smoothstep(0.20,0.82,rpm)
	boost = lerpf(boost,demand,1.0-exp(-dt*(2.9 if demand>boost else 4.1)))
	var excess := maxf(0.0,boost-inlet-0.09)
	release_air = lerpf(release_air,excess,1.0-exp(-dt*(31.0 if excess>release_air else 9.0)))

func render(dt: float, n: int) -> PackedVector2Array:
	if n<=0: return PackedVector2Array()
	sustained = lerpf(sustained,terminal_load if on else 0.0,1.0-exp(-dt*4.5))
	tunnel_mix = lerpf(tunnel_mix,enclosed,1.0-exp(-dt*12.0))
	var throttle_plate := maxf(throttle,rev_match)
	# The same pedal movement can arrive in a 384-sample worker block or a
	# different-sized movie frame. Let pressure evolve on the sample clock.
	var sample_dt := dt/n
	var load_target := (0.16+0.24*rpm+0.33*throttle_plate) if on else 0.0
	var load_pole := 1.0-exp(-sample_dt*(29.0 if rev_match>0.0 else 10.0))
	var pedal := throttle if on else 0.0
	var bypass := release_air
	if voice==0:
		_update_induction(dt,pedal)
	var bypass_step := (release_air-bypass)/n
	var requested_load := maxf(rev_match,pedal*(1.0 if voice==0 else 1.0-0.18*sustained))
	var manifold_pole := 1.0-exp(-sample_dt*(34.0 if shifting else 15.0))
	var target_rpm := Exhaust.crank_rpm(voice,rpm)
	if rendered_rpm<=0.0:
		rendered_rpm = target_rpm
	var bank_blend := Exhaust.high_mix(voice,rendered_rpm)
	var bank_step := (Exhaust.high_mix(voice,target_rpm)-bank_blend)/n
	var recorded := recordings[voice]
	var has_coast := not recorded.overrun.is_empty()
	var half_order := Exhaust.HALF_ORDER_PER_RPM[voice]
	# Image-source path length above the direct source/listener path.
	var walls := Vector2(wall_profile.x+listener_x,wall_profile.y-listener_x)
	var delay_target := Vector2(sqrt(25.0+4.0*walls.x*walls.x)-5.0,sqrt(25.0+4.0*walls.y*walls.y)-5.0)*RATE/343.0
	var gain_target := Vector2(wall_profile.z/(1.0+walls.x*0.18),wall_profile.w/(1.0+walls.y*0.18))

	var buffer:=PackedVector2Array()
	buffer.resize(n)
	var chamber_active := in_port and bore.begin_block(n)
	var early_active := geometric_returns and early.begin(n)
	var air_speed := minf(1.0,road_speed)
	var patch_sound := located_tyres and n>0 and patches.begin(n,on)
	var skidding := not located_tyres and contact.begin(n,RATE,scrub if on else 0.0,air_speed,spray_level,load_transfer,driven_slip)
	var rolling := on and road_speed>0.015
	var tread_level := road_speed*smoothstep(0.015,0.22,road_speed)
	var rolling_step := road_speed/(0.20+0.54*road_speed)
	var tread_gain := 0.057*tread_level
	var water_gain := Vector2.ONE*(0.19*tread_level*spray_level)
	# Water ejected against the arches dies away after the tyres leave the
	# pool. Retain some crossfeed through the floor of the cabin.
	var pickup := Vector2(smoothstep(0.35,7.0,puddle_mm.x),smoothstep(0.35,7.0,puddle_mm.y))
	pickup = pickup.lerp(Vector2(pickup.y,pickup.x),0.17 if cabin else 0.08)*tread_level
	var arch_step := Vector2.ZERO
	for side in 2:
		var rate := 45.0 if pickup[side]>arch_water[side] else 11.0
		arch_step[side] = (pickup[side]-arch_water[side])*(1.0-exp(-float(n)*rate/RATE))/maxi(1,n)
	var outside_load := clampf(load_transfer/12.0,-1.0,1.0)*0.20
	var wheel_balance := Vector2(1.0-outside_load,1.0+outside_load)
	var corner_weight := clampf(load_transfer/8.5,-1.0,1.0)*0.68
	var scuff := shoulder_slip*smoothstep(0.08,0.45,road_speed)*(0.86-0.31*spray_level)*(1.0-0.55*scrub)
	var shoulder_target := Vector2(1.0-corner_weight,1.0+corner_weight)*scuff if rolling and not located_tyres else Vector2.ZERO
	var shoulder_step := (shoulder_target-shoulder_gain)*(1.0-exp(-dt*38.0))/maxi(1,n)
	if voice==0: outlet.begin(n)
	# Flow through the compressor inlet excites a narrow band of air noise.
	# Keep its centre sensitive to engine airflow even at regulated boost.
	var inlet_hz := 900.0+1720.0*boost*(0.62+0.38*rpm)
	var inlet_pole := exp(-PI*lerpf(170.0,105.0,boost)/RATE)
	var inlet_angle := TAU*inlet_hz/RATE
	var inlet_feedback := Vector2(2.0*inlet_pole*cos(inlet_angle),-inlet_pole*inlet_pole)
	var inlet_drive := sqrt(6.0*(1.0-inlet_pole*inlet_pole))*sin(inlet_angle)
	var source_target := lerpf(source_gain,db_to_linear(lerpf(-2.2,-1.25,throttle_plate)),1.0-exp(-dt*28.0))
	var source_step := (source_target-source_gain)/maxi(n,1)
	var cabin_end := move_toward(cabin_mix,1.0 if cabin else 0.0,dt*6.0)
	var cabin_step := (cabin_end-cabin_mix)/maxi(n,1)
	var inside := cabin_end>0.0 or cabin_mix>0.0
	var glass_returns := inside and cabin_return!=Vector2.ZERO
	var delay_step_ear := (ear_delay_target-ear_delay)*(1.0-exp(-dt*36.0))/maxi(n,1)
	var rpm_increment := (target_rpm-rendered_rpm)/maxi(1,n)
	# Let the wind keep building past 80 m/s without pushing the tyre mix
	# beyond its calibrated range. A close pass also excites the near window
	# in the tunnel, where the normal crosswind is sheltered.
	var wind_speed := (air_speed+0.22*smoothstep(1.0,1.46,road_speed))*sqrt(0.5*(air_pressure.x+air_pressure.y))
	var wind_pressure := air_speed*air_speed*(1.0+0.45*smoothstep(0.55,1.46,road_speed))
	var buffet_target := wake_shear*air_speed*air_speed+0.58*passing_air if on else Vector2.ZERO
	var buffet_end := buffet_gain.lerp(buffet_target,1.0-exp(-dt*12.0))
	var buffet_step := (buffet_end-buffet_gain)/maxi(1,n)
	var buffeting := maxf(buffet_gain.length_squared(),buffet_end.length_squared())>0.000001
	var air_target := port_air*air_pressure*wind_pressure+1.65*passing_air if on else Vector2.ZERO
	var air_end := window_gain.lerp(air_target,1.0-exp(-dt*12.0))
	var air_step := (air_end-window_gain)/maxi(n,1)
	var open_air := window_gain.length_squared()>0.000001 or air_target.length_squared()>0.000001
	var walls_audible := not geometric_returns and (wall_gain.length_squared()>0.0000001 or gain_target.length_squared()>0.0000001)
	var delay_step := (delay_target-wall_delay)/maxi(1,n)
	var gain_step := (gain_target-wall_gain)/maxi(1,n)
	var harmonics := 0.31 if voice==1 else 0.21
	var z_running := voice==0 and (on or load_level>0.0001)
	for i in n:
		rendered_rpm += rpm_increment
		load_level += load_pole*(load_target-load_level)
		manifold += manifold_pole*(requested_load-manifold)
		bank_blend += bank_step
		bypass += bypass_step
		var overrun_mix := Exhaust.coast_mix(manifold,rendered_rpm) if has_coast else 0.0
		var pipe_bandwidth := lerpf(0.11+0.20*overrun_mix,0.52,manifold)
		var recording_mix := (0.57+0.24*manifold+0.22*overrun_mix) if voice==0 else (0.72+0.18*manifold)
		var v := 0.0
		var wind := 0.0
		var left_air := 0.0
		if voice==0:
			var hiss := noise.randf_range(-1.0,1.0)
			left_air = hiss
			if z_running: v = _six_sample(rendered_rpm*(CYCLE_SIZE/(120.0*RATE)),hiss)
			wind = wind_low*wind_speed*0.24 if on else 0.0
		elif voice<3:
			# The reinforcement and recorded exhaust follow one crank. A
			# separate oscillator produced a beat at constant vehicle speed.
			phase_a=fposmod(phase_a+TAU*rendered_rpm/(40.0*RATE),TAU)
			phase_b=fposmod(phase_b+TAU*rendered_rpm/(120.0*RATE),TAU)
			var pulse:=sin(phase_a)*0.43+sin(phase_a*2.0)*harmonics+sin(phase_a*3.0)*0.095+sin(phase_b)*0.24
			v = pulse*load_level
		var steady_load := bank_blend*(1.0-smoothstep(0.42,0.86,manifold)) if z_running else 0.0
		var exhaust := recorded.sample(rendered_rpm*half_order,bank_blend,overrun_mix,steady_load) if z_running or voice!=0 else 0.0
		# As exhaust flow drops the open-pipe rasp falls away before engine speed.
		exhaust_low += pipe_bandwidth*(exhaust-exhaust_low)
		var exhaust_note := lerpf(exhaust_low,exhaust,0.17+0.65*manifold)
		var pipe := exhaust_note*load_level*(0.83+0.68*manifold)
		v = pipe if voice>=3 else lerpf(v,pipe,recording_mix)
		if voice==0 and on:
			# Intake and bypass sit in front of the driver, independent of the
			# tailpipe load crossfade. The bypass carries air for a short time after lift.
			var inlet_air := inlet_feedback.dot(compressor_ring)+inlet_drive*left_air
			compressor_ring = Vector2(inlet_air,compressor_ring.x)
			valve_high += 0.66*(left_air-valve_high)
			valve_low += 0.17*(valve_high-valve_low)
			v += inlet_air*boost*boost*0.0028+bypass*(valve_high-valve_low)*0.22
			# The pedal changes the source. It must not duck stored reverberation,
			# wheel impacts or coastal wind riding on the same generator.
			source_gain += source_step
			v *= source_gain
		# Separate the body of the tailpipe note from the bright attack
		# retained when the car is pulling through the lower gears.
		silencer_low += 0.31*(v-silencer_low)
		silencer_body += 0.19*(silencer_low-silencer_body)
		v = lerpf(v,0.30*v+0.38*silencer_low+0.49*silencer_body,sustained*0.52 if voice==0 else sustained)
		var radiation := v
		var motor_body := v
		var engine_side := 0.0
		if z_running:
			var pressure := outlet.pressure(rendered_rpm/4200.0,overrun_mix)
			var open := maxf(smoothstep(0.05,0.90,manifold),overrun_mix)*smoothstep(1200,3300,rendered_rpm)
			var tail := lerpf(pipe*source_gain,pressure*load_level*source_gain*(0.80+0.54*manifold),open)
			var direct := outlet.listen(v,tail)
			motor_body *= 1.0-outlet.path.x
			v = 0.5*(direct.x+direct.y)
			engine_side = 0.5*(direct.x-direct.y)
			radiation = tail
		var strike := Vector3.ZERO
		for axle in 2:
			var age := sample_clock-joint_start[axle]
			if age>=deck.first[axle] and age<deck.last[axle] and joint_strength[axle]>0.0:
				strike += deck.sample_axle(axle,age,inside)*joint_strength[axle]
		sample_clock += 1
		var left_wall := 0.0
		var right_wall := 0.0
		if walls_audible:
			wall_delay += delay_step
			wall_gain += gain_step
			left_wall = _wall_tap(wall_delay.x)*wall_gain.x
			right_wall = _wall_tap(wall_delay.y)*wall_gain.y
		var reflections := Vector2(left_wall,right_wall)*0.42
		var excitation := radiation+0.5*(strike.x+strike.y)
		if in_port:
			if early_active: reflections += early.sample(excitation)
			if not geometric_returns: echo_line[echo_index] = excitation
			if chamber_active:
				reflections += bore.sample(excitation)
		else:
			var early := echo_line[(echo_index+echo_line.size()-633)%echo_line.size()]
			var side := echo_line[(echo_index+echo_line.size()-1529)%echo_line.size()]
			var echo := echo_line[echo_index]
			var mid := (echo*0.41+early*0.26)*tunnel_mix
			var width := (side-early)*tunnel_mix*0.22
			reflections += Vector2(mid+width,mid-width)
			echo_line[echo_index] = excitation+echo*0.38*tunnel_mix
		echo_index = (echo_index+1)%echo_line.size()
		var right_air := noise.randf_range(-1,1)
		wet_noise += 0.22*(right_air-wet_noise)
		var center := v + wind
		buffer[i]=Vector2(center+engine_side+strike.x,center-engine_side+strike.y)+reflections
		if rolling:
			buffer[i] += contact.rolling(rolling_step,tread_gain,water_gain+arch_water*0.94,wheel_balance,shoulder_gain)
		shoulder_gain += shoulder_step
		arch_water += arch_step
		if patch_sound:
			buffer[i] += patches.sample()
		elif skidding:
			buffer[i] += contact.sample()
		if open_air or buffeting:
			# Independent boundary-layer pressure at each window, with a deeper
			# buffeting component and a broad air rush above it. Keep exhaust centred.
			if voice!=0:
				left_air = noise.randf_range(-1,1)
			window_rumble.x += 0.032*(left_air-window_rumble.x)
			window_rumble.y += 0.032*(right_air-window_rumble.y)
			if buffeting:
				# Window pressure fluctuates where the body crosses the shear layer.
				buffet_body += 0.017*(window_rumble-buffet_body)
				buffer[i] += buffet_gain*buffet_body*1.85
				buffet_gain += buffet_step
			window_gain += air_step
			if voice==0:
				buffer[i] += window_gain*(window_rumble*0.49+Vector2(intake_low,wet_noise)*0.14)
			else:
				window_body += 0.105*(Vector2(left_air,right_air)-window_body)
				buffer[i] += window_gain*(window_rumble*0.24+window_body*0.09)
		if inside:
			# Airborne sound crosses the closed windows and firewall.
			# Preserve both axle impacts transmitted directly through the chassis.
			cabin_mix += cabin_step
			var outside := buffer[i]-reflections*0.24
			if glass_returns:
				cabin_line[cabin_cursor] = motor_body
				var early := Vector2(cabin_line[(cabin_cursor-cabin_delay.x)&511],cabin_line[(cabin_cursor-cabin_delay.y)&511])
				outside += cabin_return*(early-Vector2.ONE*motor_body)
				# Airborne engine sound reaches the near ear first. The body
				# still conducts low frequencies to both sides of the seat.
				ear_delay += delay_step_ear
				var span := absf(ear_delay)
				var whole := int(span)
				var back := cabin_cursor-whole
				var far := lerpf(cabin_line[back&511],cabin_line[(back-1)&511],span-whole)
				far_ear_low += 0.20*(far-far_ear_low)
				far = lerpf(far,far_ear_low,0.65*span/EAR_TRANSIT)
				outside[0 if ear_delay>0.0 else 1] += 0.74*(far-motor_body)
				cabin_cursor = (cabin_cursor+1)&511
			cabin_low += cabin_pole*(outside-cabin_low)
			buffer[i] = buffer[i].lerp(Vector2.ONE*strike.z+outside*0.24+cabin_low*0.76,cabin_mix)
	if n>0:
		cabin_mix = cabin_end
		source_gain = source_target
		if chamber_active:
			bore.current = bore.target
		buffet_gain = buffet_end
		window_gain = air_end
		wall_delay = delay_target
		wall_gain = gain_target
	return buffer

func _wall_tap(delay: float) -> float:
	var samples := floori(delay)
	var near := posmod(echo_index-samples,echo_line.size())
	var far := posmod(near-1,echo_line.size())
	return lerpf(echo_line[near],echo_line[far],delay-samples)
