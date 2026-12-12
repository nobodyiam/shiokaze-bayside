extends RefCounted
## Scripted driver for traffic and corner entry.
var goal:=0.0
var remaining:=0.0
var brake_for_corners := false
const CORNER_RESERVE := 0.84
const APPROACH_DECEL := 4.5
const SAFE_HALF_WIDTH := 5.14

func pedals(game) -> Vector2:
	brake_for_corners = true
	var pace: float = game.harbor_track.approach_pace(game.route_s,game.car.spec,CORNER_RESERVE,APPROACH_DECEL)
	var error: float = pace-game.speed_value
	var slip: float = game.axle_slip.wheelspin.length()/maxf(5.0,game.speed_value)
	var correction := maxf(smoothstep(0.055,0.18,slip),smoothstep(0.025,0.12,absf(game.axle_slip.angle)))
	var brake := clampf((-error-0.22)*0.32,0.0,0.85)
	if brake>0.0 and not game.car.spec.antilock:
		# Ease off as the first front wheel approaches peak slip. Waiting
		# for both fronts to lock spends the steering reserve in the bend.
		var first: float = maxf(game.brakes.wheel_slip.x,game.brakes.wheel_slip.y)
		var correction_pedal: float = 2.8*(game.brakes.PEAK_SLIP-first)
		brake = minf(brake,clampf(game.brake_pressure+correction_pedal,0.0,1.0))
	var gas := minf(clampf(0.45+error*0.64,0.0,1.0),1.0-0.84*correction)
	# A fast lane change can spend the remaining corner grip. Lift while
	# the lateral velocity can still be arrested before the outside rail.
	if absf(game.lateral_v)>0.5:
		var s: float = game.route_s
		var bend: float = game.track.curvature_at(s)
		var bank: float = game.track.bank_at(s)
		var grip: float = game.track.tyre_grip(game.car.spec,game.speed_value,bend,bank,game.track.weather.local_film,game.track.vertical_profile(s))
		var direction := signf(game.lateral_v)
		var road: float = bend*game.speed_value*game.speed_value*cos(bank)-9.81*sin(bank)
		var reserve := maxf(0.5,grip-direction*road)
		var stop: float = direction*(game.lateral+0.16*game.lateral_v)+game.lateral_v*game.lateral_v/(2.0*reserve)
		gas *= 1.0-smoothstep(SAFE_HALF_WIDTH-0.60,SAFE_HALF_WIDTH,stop)
	return Vector2(0.0 if brake>0.04 else gas,brake)

func steer(game,dt:float)->float:
	remaining-=dt
	if remaining<=0.0:
		remaining=0.10
		var highest:=-1e18
		var bend: float = game.track.curvature_at(game.route_s+0.9*game.speed_value)
		var corner_load := smoothstep(4.0,9.0,absf(bend)*game.speed_value*game.speed_value)
		for target in [-3.85,-2.14,0.0,2.14,3.85]:
			var score:=_forecast(game,target) - absf(target-game.lateral)*1.0 - absf(target-goal)*0.45
			# Leave runout on the outside of a loaded corner when traffic allows.
			score -= corner_load*maxf(0.0,signf(bend)*target)*2.8
			if score>highest:
				highest=score
				goal=target
	return hold_lane(game,goal)

func hold_lane(game, target: float) -> float:
	var correction: float = 0.65*game.axle_slip.angle+0.18*game.axle_slip.rate
	var command := clampf(_command(target,game.lateral,game.lateral_v)-correction,-1.0,1.0)
	if game.track!=game.harbor_track or absf(game.axle_slip.angle)>0.08: return command
	# Unwind before asking a saturated front tyre to tighten the line.
	# Solve the steering request at the available lateral acceleration.
	var bend: float = game.track.curvature_at(game.route_s)
	var bank: float = game.track.bank_at(game.route_s)
	var speed: float = game.speed_value
	var grip: float = game.track.tyre_grip(game.car.spec,speed,bend,bank,game.track.weather.local_film,game.track.vertical_profile(game.route_s))
	var budget := minf(8.8+0.33*float(game.car.spec.grip),grip)
	var response := 8.0+0.45*float(game.car.spec.grip)
	var lane_rate := lerpf(2.4,8.35,clampf(speed/73.0,0.0,1.0))*(0.92+0.36*(float(game.car.spec.turn)-1.0))
	var road := bend*speed*speed
	var load_share: float = game.ROAD_YAW_SCALE*0.68*lerpf(0.5,1.0,game.sound.throttle)
	var turn := budget*tanh(((command*lane_rate-game.lateral_v)*response+road*load_share)/budget)
	var needed := (turn-road)*cos(bank)+9.81*sin(bank)
	if command*needed>0.0 and absf(needed)>0.98*grip:
		var limit := road+(signf(needed)*0.98*grip-9.81*sin(bank))/cos(bank)
		var lock: float = (game.lateral_v+(budget*atanh(clampf(limit/budget,-0.995,0.995))-road*load_share)/response)/lane_rate
		command = signf(command)*clampf(lock*signf(command),0.0,absf(command))
	return command

func _command(target:float,x:float,v:float)->float:
	return clampf((target-x)*0.78-v*0.52,-1.0,1.0)

func _forecast(game,target:float)->float:
	const STEP:=1.0/45.0
	var x:float=game.lateral
	var xv:float=game.lateral_v
	var v:float=game.speed_value
	var s:float=game.route_s
	var echo:float=game.steer_echo
	var spec:Dictionary=game.car.spec
	var top:float=spec["top"]
	var response:=0.92+float(spec["turn"]-1.0)*0.36
	var active:Array=[]
	for a in game.traffic.active:
		if absf(float(a["s"])-s)<206.0:
			active.append(a)
	for other in game.rivals:
		var distance: float = game.track.station_gap(s,other.s)
		if absf(distance)<206.0:
			active.append({"s":s+distance,"x":other.x,"speed":other.pace,"w":1.02,
				"l":other.body_gap+1.5,"target_x":other.target_lane*game.track.LANE_WIDTH})
	var score:=0.0
	var lateral_limit := 8.4
	var bend := 0.0
	var pace := top
	var road_grip := lateral_limit
	var crossfall := 0.0
	var bank_cos := 1.0
	var film := 0.0
	var load_share: float = game.ROAD_YAW_SCALE
	var port: bool = game.track==game.harbor_track
	var drive_cap := 9.9*(1.0-float(spec.balance.y)+0.11)
	if spec.rear_drive<0.9:
		drive_cap = 9.0 if spec.rear_drive>0.1 else 5.2
	for k in range(1,152):
		var t:=k*STEP
		if port and k%12==1:
			bend = game.track.curvature_at(s)
			var bank: float = game.track.bank_at(s)
			crossfall = 9.81*sin(bank)
			bank_cos = cos(bank)
			film = game.track.weather.road_film(s,game.track)
			road_grip = game.track.tyre_grip(spec,v,bend,bank,film,game.track.vertical_profile(s))
			if brake_for_corners:
				pace = game.track.approach_pace(s,spec,CORNER_RESERVE,APPROACH_DECEL)
		var aero_load := 1.0+float(spec.get("aero_grip",0.0))*v*v/9.81
		var drive := minf(drive_cap*aero_load,float(spec.accel)*30.0/maxf(v,1.0))
		v = move_toward(v,pace,(APPROACH_DECEL if v>pace else maxf(0.0,drive-0.15-0.00020*v*v))*STEP)
		var rate:=lerpf(2.4,8.35,clampf(v/73.0,0,1))*response
		echo=lerpf(echo,_command(target,x,xv),1.0-exp(-STEP*8.0))
		var budget := minf(8.8+0.33*float(spec.grip),road_grip)
		var line := bend*v*v*load_share*0.68*(0.5 if v>pace else 1.0)
		var turn := budget*tanh(((echo*rate-xv)*(8.0+0.45*float(spec.grip))+line)/budget)
		var tyre_request := (turn-bend*v*v)*bank_cos+crossfall
		var push := smoothstep(1.0,1.7,absf(tyre_request)/road_grip)*maxf(0.0,echo*signf(tyre_request))
		var delivered := clampf(tyre_request,-road_grip,road_grip)*(1.0-push*lerpf(0.1,0.21,film)*float(spec.balance.y))
		xv += STEP*(turn+(delivered-tyre_request)/bank_cos)
		x+=xv*STEP
		s+=v*STEP
		if absf(x)>SAFE_HALF_WIDTH:
			score-=160
		for a in active:
			var z:=absf(float(a["s"])+float(a["speed"])*t-s)
			var lane := float(a["x"])
			if a.has("target_x"):
				lane = move_toward(lane,float(a.target_x),4.5*t)
			var separation:=absf(lane-x)
			var lateral_min:=float(a["w"])+.88
			var fore:=float(a["l"])+2.22
			if z<fore+5.0 and separation<lateral_min+0.3:
				score-=80.0/(0.30+t)
			elif z<fore+7.2 and separation<lateral_min+.73:
				score-=0.86
	return score
