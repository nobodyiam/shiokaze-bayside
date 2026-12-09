extends SceneTree
const DT := 1.0/60
const ProfileStore = preload("res://profiles.gd")
var game
var failed := false
var test_path := "user://accounts-test-%d.save" % OS.get_process_id()
var legacy := test_path + ".old"
var trace := PackedVector3Array([Vector3(0,24,0),Vector3(30,2284,3.5)])

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true
	else:
		print("PASS: ",message)

func load_game() -> void:
	game = load("res://game.tscn").instantiate()
	game.profiles.path = test_path
	game.profiles.legacy_path = legacy
	root.add_child(game)
	game.set_physics_process(false)

func enter_name(value: String, rename := false) -> void:
	game.profile_button.pressed.emit()
	game.garage_panel.name_entry.text = value
	if rename:
		game.garage_panel.rename.pressed.emit()
	else:
		game.garage_panel.create.pressed.emit()

func _run() -> void:
	var old := FileAccess.open(legacy,FileAccess.WRITE)
	old.store_var({"version":1, "driver":1, "ghosts":false, "cars":[2,1],
		"medals":[false,true], "garages":[{}, {1:{"paint":3,"rim":1,"tune":1}}],
		"records":[{"free/2/0":{"time":34.0,"trace":PackedVector3Array([Vector3(0,24,0),Vector3(34,2284,0)])}}, {"free/1/1":{"time":30.0,"trace":trace},"duel/0/0":{"time":67.0,"trace":trace},"free/0/0":{"time":33.0,"trace":trace}}]})
	old.close()
	var original := FileAccess.get_sha256(legacy)
	load_game()
	await process_frame
	var store: ProfileStore = game.profiles
	check(store.accounts.size()==2 and store.driver==1 and game.picked==1 and store.setup(1).paint==3 and store.current().medal,"0.6 active account, car, garage and unlock imported")
	check(store.opponent("free").is_empty() and store.best(1,"free/1/1").trace==trace and FileAccess.get_sha256(legacy)==original,"legacy records and off preference retained, old save untouched")
	# The two new solo runs belong to the port. The old free-road
	# records above remain readable without being projected onto this layout.
	store.accounts[0].records["harbor_solo/2/0"] = store.best(0,"free/2/0").duplicate()
	store.accounts[1].records["harbor_solo/1/1"] = store.best(1,"free/1/1").duplicate()
	enter_name("  Jason  ",true)
	check(store.current().name=="Jason" and store.driver==1,"rename migrated driver without changing identity")
	enter_name("Ethan")
	check(store.driver==2 and store.current().name=="Ethan" and not store.current().medal,"create and log in a third independent driver")
	enter_name(" jAsOn ")
	check(game.garage_panel.visible and game.garage_panel.feedback.visible and store.accounts.size()==3,"duplicate name is rejected case-insensitively")
	game.garage_panel.name_entry.text = "   "
	game.garage_panel.create.pressed.emit()
	check(game.garage_panel.visible and store.driver==2,"empty name leaves account unchanged")
	game.garage_panel.name_entry.grab_focus()
	var letter := InputEventKey.new()
	letter.keycode = KEY_F
	letter.physical_keycode = KEY_F
	letter.unicode = 102
	letter.pressed = true
	Input.parse_input_event(letter)
	Input.flush_buffered_events()
	check(not game.driving and game.garage_panel.visible,"typing F in the name field never launches a race")
	game.garage_panel.name_entry.text = "阿岚"
	game.garage_panel.create.pressed.emit()
	check(store.driver==3 and store.current().name=="阿岚","additional Unicode driver is supported")
	game.profile_button.pressed.emit()
	game.garage_panel.entries.select(2)
	game.garage_panel.action.pressed.emit()
	game._select(2)
	game._change_setup("tune")
	game._change_setup("tune")
	game.time_button.pressed.emit()
	game.time_button.pressed.emit()
	game._start()
	check(game.driving and not game.chase and game.picked==2 and game.ghost_owner==1 and game.replay.ghost_index==1,"Ethan's handling R32 races Jason's power Blackbird")
	game._run_step(DT,1,0,0)
	check(game.replay.opponent==trace and "Jason" in game.race_info.text and game.replay.nameplate.text==tr("Ghost · %s")%"Jason" and game.replay.nameplate.get_parent()==game.replay.ghost,"selected driver's recorded trace and name reach the race")
	game._back_to_garage()
	game._start_harbor()
	check(game.ghost_owner==-1 and store.best(1,"duel/0/0").time==67.0,"retired course records survive without racing a ghost on a different road")
	game._back_to_garage()
	game.queue_free()
	await process_frame
	load_game()
	await process_frame
	check(game.profiles.current().name=="Ethan" and game.picked==2 and game.profiles.setup(2).tune==2
		and game.profiles.current().port_weather==ProfileStore.Weather.SUNNY,"active account, setup and sunny weather survive relaunch")
	game._start()
	check(game.ghost_owner==1 and game.replay.ghost_index==1,"saved opponent survives relaunch")
	game._back_to_garage()
	game.ghost_button.pressed.emit()
	check(not game.driving and not game.garage_panel.visible and not game.profiles.current().ghosts,"one press disables ghosts in the garage")
	game._start()
	check(game.ghost_owner==-1 and not game.replay.visible,"off suppresses the ghost even with a matching record")
	game._back_to_garage()
	game.ghost_button.pressed.emit()
	var panel = game.garage_panel
	game.profile_button.pressed.emit()
	panel.entries.select(1)
	panel.remove.pressed.emit()
	check(panel.confirmation.visible and "Jason" in panel.caption.text,"delete asks about the selected driver")
	panel.cancel.pressed.emit()
	check(game.profiles.accounts.size()==4 and panel.entries.get_selected_items()==PackedInt32Array([1]),"cancel keeps the account and its position")
	panel.remove.pressed.emit()
	panel.confirm.pressed.emit()
	check(game.profiles.current().name=="Ethan" and game.profiles.accounts.size()==3,"deleting an earlier account preserves the logged-in driver")
	panel.close()
	game._start()
	check(game.ghost_owner==0 and game.replay.ghost_index==2 and game.replay.opponent[-1].x==34 and game.replay.nameplate.text==tr("Ghost · %s")%"孩子","deletion promotes the next fastest valid ghost")
	game._back_to_garage()
	game.queue_free()
	await process_frame
	load_game()
	await process_frame
	check(game.profiles.accounts.size()==3 and game.profiles.current().name=="Ethan","deletion persists across restart")
	game.profile_button.pressed.emit()
	panel = game.garage_panel
	while game.profiles.accounts.size()>1:
		panel.entries.select(game.profiles.driver)
		panel.remove.pressed.emit()
		panel.confirm.pressed.emit()
	var last: String = game.profiles.current().name
	panel.remove.pressed.emit()
	panel.confirm.pressed.emit()
	check(game.profiles.current().name!=last and game.profiles.accounts.size()==1 and game.profiles.current().records.is_empty(),"deleting last driver leaves an empty playable garage")
	panel.close()
	game._start_harbor()
	check(game.driving and game.ghost_owner==-1,"blank replacement driver can play immediately")
	game.queue_free()
	await process_frame
	for path in [test_path,legacy]:
		DirAccess.remove_absolute(path)
	verify_v2_upgrade()
	quit(1 if failed else 0)

func verify_v2_upgrade() -> void:
	var store := ProfileStore.new()
	store.path = test_path
	store.legacy_path = legacy
	var old := FileAccess.open(test_path+".v2",FileAccess.WRITE)
	old.store_var({"version":2,"driver":0,"accounts":[{"name":"Jason","car":2,"garage":{},
		"medal":true,"port_night":true,"rival":3,"records":{"harbor/2/0":{"time":65.0,"trace":trace},"free/1/1":{"time":30.0,"trace":trace}},
		"targets":{"free":{"owner":0,"key":"free/1/1"}}}]})
	old.close()
	store.read_save()
	check(store.current().name=="Jason" and store.current().car==2 and store.current().medal and store.opponent("free").owner==0,"0.7 profiles and records upgrade to the automatic ghost")
	check(store.current().port_weather==ProfileStore.Weather.NIGHT,"an existing moonlit preset survives migration")
	check(not store.current().has("rival") and store.current().laps==2 and store.best(0,"harbor/2/0").time==65.0
		and store.opponent("harbor_2lap").is_empty(),"old sprint records survive separately from two-lap chase ghosts")
	var original := FileAccess.get_sha256(test_path+".v2")
	store.path = "user://missing-delete-test-%d/save" % OS.get_process_id()
	check(not store.delete_account(0) and store.current().name=="Jason","failed save rolls back account deletion")
	store.path = test_path
	check(store.delete_account(0),"delete migrated account")
	store.read_save()
	check(store.current().records.is_empty() and FileAccess.get_sha256(test_path+".v2")==original,"deleted account stays deleted on relaunch with old save present")
	for path in [test_path,test_path+".v2"]:
		DirAccess.remove_absolute(path)
