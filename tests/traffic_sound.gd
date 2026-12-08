extends SceneTree
## Drive the listener past a real scheduled truck without scoring an overtake.
const Sound = preload("res://traffic_sound.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_test")

func check(ok: bool, detail: String) -> void:
	if ok: print("PASS: ",detail)
	else:
		push_error(detail)
		failed = true

func _test() -> void:
	var game = load("res://game.tscn").instantiate()
	var path := "user://passing-sound-%d.save"%OS.get_process_id()
	game.profiles.path = path
	game.profiles.legacy_path = path+".old"
	root.add_child(game)
	game.set_physics_process(false)
	game._start_harbor(false)
	var fleet = game.traffic
	var row: Dictionary = fleet.active[2]
	var truck: Node3D = row.node
	var heading := -truck.global_basis.z
	var speed := heading*74.0
	game.track.weather.wetness = 0.86
	fleet.listen(truck.to_global(Vector3(-3.7,1.10,25)),speed,true,8.0,0.0,true)
	var voice := row.emitter as Sound
	var approaching := voice.motor.pitch_scale
	var wet := voice.road_mix[0].get_sync_stream_volume(1)
	var first := voice.tyres[0].position
	check(voice.motor.playing and voice.outlet.playing and voice.tyres.all(func(patch):return patch.playing) and game.near==0 and not row.counted,"the truck is audible before the scoring line")
	check(voice.tyres.size()==6 and is_equal_approx(first.z,fleet.AXLES[2][0]) and is_equal_approx(voice.tyres[5].position.z,fleet.AXLES[2][2])
			and voice.tyres[2].position.x<0 and voice.tyres[3].position.x>0 and voice.outlet.position.x< -0.9,
			"the diesel has six fixed contact positions and a separate exhaust behind the cab")
	fleet.listen(truck.to_global(Vector3(3.7,1.10,-25)),speed,true,9.0,0.0,true)
	var leaving := voice.motor.pitch_scale
	check(approaching>leaving*1.17 and voice.tyres[0].position==first,"the moving listener hears the Doppler change without moving a source between wheels")
	check(is_equal_approx(Sound.doppler(Vector3.FORWARD,heading*31.0,heading*31.0),1.0),"pacing the truck produces no Doppler shift")
	row.s = (game.track.tunnel_start+game.track.tunnel_end)*0.5
	fleet._position(row)
	fleet.listen(truck.to_global(Vector3(-3.7,1.10,0)),speed,true,10.0,0.0,true)
	check(wet-voice.road_mix[0].get_sync_stream_volume(1)>28.0 and voice.road_mix[0].get_sync_stream_volume(0)>-8.0,"water spray falls away on the sheltered pavement while rolling contact remains")
	var room: Array = game.track.find_children("*","Area3D",true,false).filter(func(area): return area.reverb_bus_enabled)
	var bus := AudioServer.get_bus_index(preload("res://port_reverb.gd").SPATIAL_BUS)
	check(room.size()>0 and room[0].audio_bus_name==Sound.BUS and AudioServer.get_bus_send(bus)==Sound.BUS and fleet.glass_filter.gain<0.24,"both the dry path and tunnel return reach the closed-window filter")
	row.s = game.track.tunnel_start+18.0
	var field = game.track.weather
	var fore: Vector4 = field.traffic_water(game.track,row,first.z,field.traffic_contact(row,first.z))
	var aft_z := voice.tyres[5].position.z
	var aft: Vector4 = field.traffic_water(game.track,row,aft_z,field.traffic_contact(row,aft_z))
	fleet._position(row)
	fleet.listen(truck.to_global(Vector3(0,1.10,3)),Vector3.ZERO,false,10.2,0.0,true)
	check(fore.x<aft.x-0.12 and absf(voice.road_mix[0].get_sync_stream_volume(1)-
			linear_to_db(0.53*fore.x+0.82*(1.0-exp(-fore.z/1.65))))<0.01,
			"the leading axle enters the dry portal first and uses the same measured water as its visible spray")
	var shaft = row.powertrain
	for i in 45: shaft.advance(1.0/60,row.speed,-2.0)
	fleet.listen(truck.to_global(Vector3(0,1.10,3)),Vector3.ZERO,false,10.4,0.0,true)
	var coast := voice.outlet.volume_db
	for i in 45: shaft.advance(1.0/60,row.speed,1.1)
	fleet.listen(truck.to_global(Vector3(0,1.10,3)),Vector3.ZERO,false,11.0,0.0,true)
	check(voice.outlet.volume_db>coast+9.0,"the exhaust responds to traction demand at the same road speed")
	check_shifts(fleet)
	fleet.listen(truck.to_global(Vector3(0,1.1,100)),speed,false,11.0,0.0,true)
	check(not voice.motor.playing and not voice.outlet.playing and voice.tyres.all(func(patch):return not patch.playing)
			and is_equal_approx(fleet.glass_filter.gain,1.0),"leaving earshot stops every loop and the exterior camera opens the filter")
	fleet.listen(truck.global_position,speed,false,12.0,0.0,true)
	fleet.listen(truck.global_position,speed,false,12.1,0.0,false)
	check(not voice.sounding and not voice.motor.playing,"the results screen silences a nearby vehicle")
	game.free()
	DirAccess.remove_absolute(path)
	quit(int(failed))

func check_shifts(fleet) -> void:
	for type in 3:
		var shaft := preload("res://traffic_powertrain.gd").new(type,fleet.ROLL_RADIUS[type],0.0,2.4,0)
		var shifts := 0
		var drop := 0.0
		var last_shift := 0
		var before := shaft.rpm
		var step := 0.0
		for i in 1800:
			var old := shaft.rpm
			var gear := shaft.gear
			shaft.advance(1.0/60,minf(36,i/60.0*1.45),1.45)
			if shaft.gear>gear:
				shifts+=1
				before=old
				last_shift=i
			if shifts>0 and i-last_shift<42: drop=maxf(drop,before-shaft.rpm)
			step=maxf(step,absf(shaft.rpm-old))
		check(shifts>=3 and drop>280.0 and step<165.0,"traffic drivetrain %d upshifts with a continuous audible fall in crank speed"%type)
