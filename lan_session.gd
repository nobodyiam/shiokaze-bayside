extends Node
## Room membership and round transitions are reliable. Driving data uses separate channels.
signal changed
signal closed(reason: String)
signal listings_changed
signal world_received(frame: Dictionary, correction: Array)
signal controls_received(id: int, sequence: int, samples: PackedVector4Array, digital_mask: int)
signal driver_loaded(id: int)

const GAME_PORT := 39270
const DISCOVERY_PORT := 39271
const CAPACITY := 4
const PROTOCOL := 5 # Bump when the wire format, course or handling rules change.
const SNAPSHOT_CODEC := FileAccess.COMPRESSION_ZSTD
const JOIN_TIMEOUT_MS := 30000
const MAGIC := "shiokaze-bayside-lan"
const COLORS := [Color("#80f3da"),Color("#ffc279"),Color("#9fc4ff"),Color("#eaa9ee")]
enum {LOBBY, LOADING, DRIVING, RESULTS}

var peer: ENetMultiplayerPeer
var socket: PacketPeerUDP
var browsing := false
var listings := {}
var next_search := 0
var next_ping := 0
var clock_offset_ms := 0.0
var clock_sampled := false
var handshake_until := 0
var unregistered := {}
var identity := {}
var room := ""
var room_id := ""
var members := {}
var entrants := {}
var racing := false
var laps := 2
var weather := 0
var phase := LOBBY
var round_id := 0
var scores := {}
var active_port := GAME_PORT
var loading_until := 0
var message := ""

func _ready() -> void:
	multiplayer.connected_to_server.connect(_hello)
	multiplayer.connection_failed.connect(func(): close("Could not connect to room"))
	multiplayer.server_disconnected.connect(func(): close("The host closed the room"))
	multiplayer.peer_disconnected.connect(_disconnected)
	multiplayer.peer_connected.connect(func(id):
		if hosting(): unregistered[id] = Time.get_ticks_msec()+JOIN_TIMEOUT_MS)

func hosting() -> bool:
	return peer!=null and multiplayer.is_server()

func local_id() -> int:
	return multiplayer.get_unique_id() if peer!=null else 0

func browse() -> void:
	if peer: return
	browsing = true
	if socket: return
	socket = PacketPeerUDP.new()
	if socket.bind(0,"0.0.0.0")!=OK:
		socket = null
		message = "Could not look for rooms. Check local network access and try again."
		return
	socket.set_broadcast_enabled(true)
	next_search = 0

func _stop_discovery() -> void:
	if socket: socket.close()
	socket = null
	browsing = false
	listings.clear()

func host(title: String, driver: Dictionary, port := GAME_PORT) -> Error:
	_stop_discovery()
	var candidate := ENetMultiplayerPeer.new()
	var error := candidate.create_server(port,8,3)
	if error!=OK:
		message = "Game port is in use"
		return error
	var discovery := PacketPeerUDP.new()
	error = discovery.bind(DISCOVERY_PORT,"0.0.0.0")
	if error!=OK:
		candidate.close()
		message = "Could not advertise the room. Check local network access and try again."
		return error
	socket = discovery
	peer = candidate
	multiplayer.multiplayer_peer = peer
	multiplayer.server_relay = false
	active_port = port
	room_id = str(ResourceUID.create_id())
	room = title.strip_edges().left(40)
	identity = driver
	members[1] = _member(driver,0)
	phase = LOBBY
	message = ""
	changed.emit()
	return OK

func join(address: String, driver: Dictionary, port := GAME_PORT) -> Error:
	_stop_discovery()
	var candidate := ENetMultiplayerPeer.new()
	var error := candidate.create_client(address,port,3)
	if error!=OK: return error
	peer = candidate
	multiplayer.multiplayer_peer = peer
	identity = driver
	message = "Connecting…"
	handshake_until = Time.get_ticks_msec()+JOIN_TIMEOUT_MS
	changed.emit()
	return OK

func close(reason := "") -> void:
	_stop_discovery()
	if peer: peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer = null
	unregistered.clear()
	members.clear()
	entrants.clear()
	scores.clear()
	room = ""
	room_id = ""
	phase = LOBBY
	round_id = 0
	handshake_until = 0
	clock_sampled = false
	next_ping = 0
	loading_until = 0
	message = reason
	closed.emit(reason)

func _hello() -> void:
	identify.rpc_id(1,PROTOCOL,identity)

func _member(data: Dictionary, slot: int) -> Dictionary:
	var display := str(data.get("name","")).strip_edges().replace("\n"," ").left(24)
	if display.is_empty(): display = tr("Driver")
	var names := []
	for member in members.values():
		if member.slot!=slot: names.append(member.name)
	var base := display
	var suffix := slot+1
	while display in names:
		display = "%s · %d"%[base,suffix]
		suffix += 1
	return {"name":display,
		"car":clampi(int(data.get("car",0)),0,4),"paint":clampi(int(data.get("paint",0)),0,3),
		"rim":clampi(int(data.get("rim",0)),0,2),"tune":clampi(int(data.get("tune",0)),0,3),
		"slot":slot,"ready":slot==0}

@rpc("any_peer","reliable")
func identify(version: int, data: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting() or not unregistered.has(id): return
	for field in ["car","paint","rim","tune"]:
		if data.has(field) and not data[field] is int:
			rejected.rpc_id(id,"Incompatible game version")
			return
	if version!=PROTOCOL or members.size()>=CAPACITY:
		rejected.rpc_id(id,"Incompatible game version" if version!=PROTOCOL else "Room is full")
		return
	unregistered.erase(id)
	var slot := 0
	var used := members.values().map(func(m): return m.slot)
	while slot in used: slot+=1
	members[id] = _member(data,slot)
	if phase in [LOADING,DRIVING] and not racing:
		entrants[id] = false
	_publish()

@rpc("authority","reliable")
func rejected(reason: String) -> void:
	close(reason)

func _disconnected(id: int) -> void:
	if not hosting(): return
	unregistered.erase(id)
	if not members.erase(id): return
	entrants.erase(id)
	if not racing: scores.erase(id)
	elif scores.has(id) and scores[id].time<0: scores[id].dnf = true
	if phase==LOADING and racing and entrants.size()<2:
		back_to_room()
		return
	_publish()
	_try_start()
	check_complete()

func options(chase_mode: bool, count: int, sky: int) -> void:
	if not hosting() or phase!=LOBBY: return
	racing = chase_mode
	laps = clampi(count,1,3)
	weather = clampi(sky,0,2)
	for id in members: members[id].ready = id==1
	_publish()

func choose(driver: Dictionary) -> void:
	identity = driver
	if hosting(): _choose(1,driver)
	elif peer: choose_driver.rpc_id(1,driver)

@rpc("any_peer","reliable")
func choose_driver(driver: Dictionary) -> void:
	if hosting(): _choose(multiplayer.get_remote_sender_id(),driver)

func _choose(id: int, driver: Dictionary) -> void:
	if phase!=LOBBY or not members.has(id): return
	members[id] = _member(driver,members[id].slot)
	_publish()

@rpc("any_peer","reliable")
func ready_for_race(value: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting() or phase!=LOBBY or not members.has(id): return
	members[id].ready = value
	_publish()

func can_start() -> bool:
	return hosting() and phase==LOBBY and (not racing or
		(members.size()>=2 and members.values().all(func(m): return m.ready)))

func start_round() -> void:
	if not can_start(): return
	round_id += 1
	phase = LOADING
	entrants.clear()
	scores.clear()
	for id in members: entrants[id] = false
	loading_until = Time.get_ticks_msec()+180000
	_publish()

func loaded(epoch: int) -> void:
	if hosting(): _loaded(1,epoch)
	elif peer: course_loaded.rpc_id(1,epoch)

@rpc("any_peer","reliable")
func course_loaded(epoch: int) -> void:
	if hosting(): _loaded(multiplayer.get_remote_sender_id(),epoch)

func _loaded(id: int, epoch: int) -> void:
	if round_id!=epoch or phase not in [LOADING,DRIVING] or not entrants.has(id) or entrants[id]: return
	entrants[id] = true
	scores[id] = {"name":members[id].name,"slot":members[id].slot,"time":-1.0,"dnf":false}
	driver_loaded.emit(id)
	_publish()
	_try_start()

func _try_start() -> void:
	if phase==LOADING and not entrants.is_empty() and not entrants.values().has(false):
		phase = DRIVING
		_publish()

func check_complete() -> void:
	if hosting() and phase==DRIVING and racing and scores.values().all(func(row): return row.time>=0 or row.dnf):
		end_round()

func record_finish(id: int, seconds: float) -> void:
	if not hosting() or not scores.has(id) or scores[id].time>=0: return
	scores[id].time = seconds
	_publish()

func end_round() -> void:
	if not hosting() or phase!=DRIVING: return
	if not racing:
		back_to_room()
		return
	for row in scores.values():
		if row.time<0: row.dnf = true
	phase = RESULTS
	_publish()

func back_to_room() -> void:
	if not hosting(): return
	phase = LOBBY
	entrants.clear()
	scores.clear()
	for id in members: members[id].ready = id==1
	_publish()

func _publish() -> void:
	for id in members:
		if id!=1:
			room_state.rpc_id(id,room_id,room,members,entrants,phase,round_id,racing,laps,weather,scores)
	changed.emit()

@rpc("authority","reliable")
func room_state(key: String, title: String, roster: Dictionary, drivers: Dictionary, stage: int,
		epoch: int, chase_mode: bool, count: int, sky: int, times: Dictionary) -> void:
	var returning_to_lobby := stage==LOBBY and phase!=LOBBY
	room_id = key
	room = title
	members = roster
	entrants = drivers
	phase = stage
	round_id = epoch
	racing = chase_mode
	laps = count
	weather = sky
	scores = times
	handshake_until = 0
	message = ""
	# A last edit can reach the host just after the grid is locked. Use the
	# accepted setup on track and submit the saved preference for the next run.
	if returning_to_lobby and members.has(local_id()):
		var member: Dictionary = members[local_id()]
		for field in ["car","paint","rim","tune"]:
			if member[field]!=identity.get(field,0):
				choose_driver.rpc_id(1,identity)
				break
	changed.emit()

@rpc("any_peer","call_remote","unreliable_ordered",1)
func controls(epoch: int, sequence: int, samples: PackedVector4Array, digital_mask: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting() or epoch!=round_id or phase!=DRIVING or not entrants.get(id,false): return
	if samples.is_empty() or samples.size()>6 or sequence<samples.size(): return
	for sample in samples:
		if not sample.is_finite() or sample!=sample.clamp(Vector4(0,0,-1,0),Vector4.ONE): return
	controls_received.emit(id,sequence,samples,digital_mask)

@rpc("authority","call_remote","unreliable_ordered",2)
func snapshot(epoch: int, byte_count: int, payload: PackedByteArray) -> void:
	if epoch!=round_id or phase!=DRIVING or byte_count<=0 or byte_count>16384: return
	var packet = bytes_to_var(payload.decompress(byte_count,SNAPSHOT_CODEC))
	if packet is Array and packet.size()==2: world_received.emit(packet[0],packet[1])

# Measure the time origin on the other computer. Snapshots carry a host timestamp
# so the next green light does not wait an extra packet interval on a client.
@rpc("any_peer","unreliable")
func clock_ping(sent: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if hosting() and members.has(id): clock_pong.rpc_id(id,sent,Time.get_ticks_msec())

@rpc("authority","unreliable")
func clock_pong(sent: int, server_ms: int) -> void:
	var now := Time.get_ticks_msec()
	if now-sent>250 or now<sent: return
	var offset := server_ms-(now+sent)*0.5
	clock_offset_ms = lerpf(clock_offset_ms,offset,0.2) if clock_sampled else offset
	clock_sampled = true

func snapshot_age_ms(sent: int) -> float:
	if not clock_sampled: return 0.0
	return maxf(0.0,Time.get_ticks_msec()+clock_offset_ms-sent)

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	if handshake_until>0 and now>handshake_until:
		close("Connection timed out")
		return
	if hosting():
		for id in unregistered.keys():
			if now>unregistered[id]:
				unregistered.erase(id)
				peer.disconnect_peer(id)
		if phase==LOADING and now>loading_until:
			message = "Loading timed out. Start again."
			back_to_room()
	if peer and not hosting() and not members.is_empty() and now>=next_ping:
		next_ping = now+1000
		clock_ping.rpc_id(1,now)
	if not socket: return
	if browsing and now>=next_search:
		next_search = now+1000
		socket.set_dest_address("255.255.255.255",DISCOVERY_PORT)
		socket.put_packet(MAGIC.to_ascii_buffer())
		for key in listings.keys():
			if now-listings[key].seen>3500:
				listings.erase(key)
				listings_changed.emit()
	for i in mini(32,socket.get_available_packet_count()):
		var packet := socket.get_packet()
		if packet.size()>768: continue
		var address := socket.get_packet_ip()
		var port := socket.get_packet_port()
		if hosting() and packet.get_string_from_ascii()==MAGIC:
			socket.set_dest_address(address,port)
			socket.put_packet(JSON.stringify([MAGIC,PROTOCOL,room_id,room,members.size(),racing,phase,active_port]).to_utf8_buffer())
		elif browsing:
			var info = JSON.parse_string(packet.get_string_from_utf8())
			if not info is Array or info.size()!=8 or info[0]!=MAGIC: continue
			if not info[2] is String or not info[3] is String or not info[5] is bool: continue
			if not info[1] is float or not info[4] is float or not info[6] is float or not info[7] is float: continue
			if info[7]<1 or info[7]>65535: continue
			var key := str(info[2])
			var listing := {"title":str(info[3]).left(40),"address":address,"port":int(info[7]),"count":int(info[4]),
				"race":bool(info[5]),"phase":int(info[6]),"version":int(info[1]),"seen":now}
			if not listings.has(key) and listings.size()>=64: continue
			var old: Dictionary = listings.get(key,{})
			old.seen = now
			listings[key] = listing
			if old!=listing: listings_changed.emit()
