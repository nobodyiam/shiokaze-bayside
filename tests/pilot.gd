extends RefCounted
## Scripted test driver. Models acceleration and steering inertia; never uses the brake.
var goal:=0.0
var remaining:=0.0

func steer(game,dt:float)->float:
	remaining-=dt
	if remaining<=0.0:
		remaining=0.10
		var highest:=-1e18
		for target in [-3.85,-2.14,0.0,2.14,3.85]:
			var score:=_forecast(game,target) - absf(target-game.lateral)*1.0 - absf(target-goal)*0.45
			if score>highest:
				highest=score
				goal=target
	return _command(goal,game.lateral,game.lateral_v)

func _command(target:float,x:float,v:float)->float:
	return clampf((target-x)*1.65-v*.26,-1.0,1.0)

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
	var score:=0.0
	for k in range(1,111):
		var t:=k*STEP
		v=move_toward(v,top,float(spec["accel"])*lerpf(1.0,0.56,v/top)*STEP)
		var rate:=lerpf(2.4,8.35,clampf(v/73.0,0,1))*response
		echo=lerpf(echo,_command(target,x,xv),1.0-exp(-STEP*11.5))
		xv=move_toward(xv,echo*rate,STEP*(22.0+float(spec["grip"])*1.8))
		x+=xv*STEP
		s+=v*STEP
		if absf(x)>5.14:
			score-=160
		for a in active:
			var z:=absf(float(a["s"])+float(a["speed"])*t-s)
			var separation:=absf(float(a["x"])-x)
			var lateral_min:=float(a["w"])+.88
			var fore:=float(a["l"])+2.22
			if z<fore+2.7 and separation<lateral_min+.16:
				score-=80.0/(0.30+t)
			elif z<fore+7.2 and separation<lateral_min+.73:
				score-=0.86
	return score
