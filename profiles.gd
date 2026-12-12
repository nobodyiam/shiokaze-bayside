extends RefCounted

const SAVE_PATH := "user://drivers-v3.save"
const PREVIOUS_PATH := "user://drivers-v2.save"
const LEGACY_PATH := "user://family-v1.save"
const PAINT := ["Stock", "Bay Teal", "Coral Red", "Midnight Purple"]
const RIMS := ["Stock", "Silver", "Bronze"]
const Car = preload("res://car.gd")
const TUNES := ["Balanced", "Power", "Handling", "Top Speed"]
const DEFAULT_SETUP := {"paint": 0, "rim": 0, "tune": 0}
enum Weather { DUSK, NIGHT, SUNNY }
const WEATHER_NAMES := ["Dusk","Moonlight","Sunny"]
const LEGACY_DEFAULT_NAME := "车手 1"
const NAME_LIMIT := 16

var path := SAVE_PATH
var legacy_path := LEGACY_PATH
var accounts: Array = []
var driver := 0
var saved_ok := true

func _init() -> void:
	accounts.append(_account(LEGACY_DEFAULT_NAME,true))

func _account(display_name: String, default_name := false) -> Dictionary:
	return {"name":display_name, "default_name":default_name, "car":0, "garage":{}, "records":{}, "medal":false,
		"ghosts":true, "steering_assist":true, "laps":2, "level":0, "port_weather":Weather.DUSK}

func current() -> Dictionary:
	return accounts[driver]

func driver_name(owner: int) -> String:
	var account: Dictionary = accounts[owner]
	return tr("Driver 1") if account.default_name else str(account.name)

func read_save() -> void:
	var importing := not FileAccess.file_exists(path)
	var source := path
	if importing:
		var previous := PREVIOUS_PATH if path==SAVE_PATH else path+".v2"
		source = previous if FileAccess.file_exists(previous) else legacy_path
	if not FileAccess.file_exists(source):
		return
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null:
		return
	var data = file.get_var()
	if not data is Dictionary:
		return
	if importing and data.get("version") == 1:
		if _import_v1(data):
			save()
		return
	if data.get("version") not in [2,3] or not data.get("accounts") is Array or data.accounts.is_empty():
		return
	for entry in data.accounts:
		if not entry is Dictionary or not entry.get("name") is String or not entry.get("garage") is Dictionary or not entry.get("records") is Dictionary:
			return
		entry.default_name = bool(entry.get("default_name",entry.name==LEGACY_DEFAULT_NAME))
		entry.car = clampi(int(entry.get("car",0)),0,Car.GARAGE.size()-1)
		entry.medal = bool(entry.get("medal",false))
		if data.version==2:
			var targets: Dictionary = entry.get("targets",{})
			# Keep solo mode if both of the old course choices were off.
			entry.ghosts = targets.get("free",{}).get("owner",0)!=-1 or targets.get("duel",{}).get("owner",0)!=-1
			entry.erase("targets")
		entry.ghosts = bool(entry.get("ghosts",true))
		entry.steering_assist = bool(entry.get("steering_assist",true))
		entry.erase("rival")
		entry.laps = clampi(int(entry.get("laps",2)),1,3)
		entry.level = clampi(int(entry.get("level",0)),0,2)
		var legacy_weather := Weather.NIGHT if entry.get("port_night",false) else Weather.DUSK
		entry.port_weather = clampi(int(entry.get("port_weather",legacy_weather)),Weather.DUSK,Weather.SUNNY)
		entry.erase("port_night")
	accounts = data.accounts
	driver = clampi(int(data.get("driver",0)),0,accounts.size()-1)
	if importing:
		save()

func _import_v1(data: Dictionary) -> bool:
	for key in ["garages","records","cars"]:
		if not data.get(key) is Array or data[key].size() != 2:
			return false
	var imported := []
	var medals = data.get("medals",[])
	for i in 2:
		if not data.garages[i] is Dictionary or not data.records[i] is Dictionary:
			return false
		var entry := _account(["孩子","爸爸"][i])
		entry.car = clampi(int(data.cars[i]),0,2)
		entry.garage = data.garages[i]
		entry.records = data.records[i]
		entry.medal = medals is Array and medals.size() == 2 and bool(medals[i])
		entry.ghosts = bool(data.get("ghosts",true))
		imported.append(entry)
	accounts = imported
	driver = clampi(int(data.get("driver",0)),0,1)
	return true

func save() -> bool:
	var temp := "%s.%d.tmp" % [path,OS.get_process_id()]
	saved_ok = false
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var({"version":3, "driver":driver, "accounts":accounts})
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		saved_ok = DirAccess.rename_absolute(temp,path) == OK
	return saved_ok

func login(owner: int) -> bool:
	if owner < 0 or owner >= accounts.size():
		return false
	var previous := driver
	driver = owner
	if save():
		return true
	driver = previous
	return false

func delete_account(owner: int) -> bool:
	if owner < 0 or owner >= accounts.size():
		return false
	var old_accounts := accounts.duplicate()
	var old_driver := driver
	accounts.remove_at(owner)
	if accounts.is_empty():
		accounts.append(_account(LEGACY_DEFAULT_NAME,true))
	if owner < driver:
		driver -= 1
	driver = mini(driver,accounts.size()-1)
	if save():
		return true
	accounts = old_accounts
	driver = old_driver
	return false

func name_account(raw: String, rename: bool) -> String:
	var display_name := raw.strip_edges()
	if display_name.is_empty() or display_name.length()>NAME_LIMIT:
		return tr("Enter a driver name between 1 and %d characters.") % NAME_LIMIT
	for i in display_name.length():
		if display_name.unicode_at(i)<32:
			return tr("Driver names cannot contain control characters.")
	for i in accounts.size():
		if (not rename or i!=driver) and (display_name.nocasecmp_to(accounts[i].name)==0 or display_name.nocasecmp_to(driver_name(i))==0):
			return tr("That name is taken. Select it from the list to sign in.")
	var previous_id := driver
	var previous_name: String = current().name
	var previous_default: bool = current().default_name
	if rename:
		current().name = display_name
		current().default_name = false
	else:
		accounts.append(_account(display_name))
		driver = accounts.size()-1
	if save():
		return ""
	if rename:
		current().name = previous_name
		current().default_name = previous_default
	else:
		accounts.pop_back()
		driver = previous_id
	return tr("Could not save. Check your disk and try again.")

func setup(car: int) -> Dictionary:
	var result := DEFAULT_SETUP.duplicate()
	var stored = current().garage.get(car,{})
	if stored is Dictionary:
		for key in result:
			result[key] = clampi(int(stored.get(key,0)),0,_choices(key)-1)
	return result

func _choices(key: String) -> int:
	if key == "tune":
		return TUNES.size()
	return PAINT.size() if key=="paint" and current().medal else RIMS.size()

func cycle(car: int, key: String) -> void:
	var values := setup(car)
	values[key] = (int(values[key])+1) % _choices(key)
	current().garage[car] = values
	save()

func record_key(course: String, car: int) -> String:
	return "%s/%d/%d" % [course, car, setup(car).tune]

func best(owner: int, key: String) -> Dictionary:
	if owner < 0 or owner >= accounts.size():
		return {}
	var record = accounts[owner].records.get(key,{})
	if record is Dictionary and record.get("trace") is PackedVector3Array and record.trace.size()>=2 and float(record.get("time",0))>0:
		return record
	return {}

func finish(key: String, seconds: float, trace: PackedVector3Array) -> bool:
	var previous := best(driver,key)
	if not previous.is_empty() and seconds >= previous.time:
		return false
	current().records[key] = {"time":seconds,"trace":trace}
	save()
	return true

# A ghost is the fastest recorded run on the same physical course, across accounts.
func opponent(course: String) -> Dictionary:
	if not current().ghosts:
		return {}
	var fastest := INF
	var target := {}
	for owner in accounts.size():
		for key in accounts[owner].records:
			var fields := str(key).split("/")
			if fields.size()!=3 or fields[0]!=course:
				continue
			if not fields[1].is_valid_int() or not fields[2].is_valid_int():
				continue
			if int(fields[1]) not in range(Car.GARAGE.size()) or int(fields[2]) not in range(TUNES.size()):
				continue
			var record := best(owner,key)
			if not record.is_empty() and record.time < fastest:
				fastest = record.time
				target = {"owner":owner,"key":key,"car":int(fields[1])}
	return target
