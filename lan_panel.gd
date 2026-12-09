extends ColorRect
const Session = preload("res://lan_session.gd")
const Profiles = preload("res://profiles.gd")
const Car = preload("res://car.gd")
var game
var session: Session
var content := VBoxContainer.new()
var room_list := VBoxContainer.new()
var address := LineEdit.new()
var title_edit := LineEdit.new()
var note := Label.new()
var car_choices := GridContainer.new()
var model_button: Button
var setup_buttons := {}
var menu_button: Button
var first_action: Button
var chosen := 0
var showing_rooms := false

func setup(owner_game, room: Session, entry: Button) -> void:
	game = owner_game
	session = room
	menu_button = entry
	color = Color(0.018,0.041,0.061,0.93)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#132934")
	style.set_corner_radius_all(12)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: style.set_content_margin(side,18)
	panel.add_theme_stylebox_override("panel",style)
	panel.add_child(content)
	content.custom_minimum_size.x = 450
	content.add_theme_constant_override("separation",7)
	title_edit.max_length = 40
	address.placeholder_text = "192.168.1.10"
	address.max_length = 60
	address.text_submitted.connect(func(_value): _direct())
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate = Color("#ffd199")
	car_choices.columns = 2
	model_button = _button(car_choices,"",_change_car)
	for key in ["paint","rim","tune"]:
		setup_buttons[key] = _button(car_choices,"",_change_setup.bind(key))
	session.listings_changed.connect(_list)
	hide()

func open() -> void:
	chosen = game.profiles.current().car
	title_edit.text = tr("%s’s room")%game.profiles.driver_name(game.profiles.driver)
	address.text = ""
	session.message = ""
	session.browse()
	refresh()

func _identity() -> Dictionary:
	var data: Dictionary = game.profiles.setup(chosen).duplicate()
	data.name = game.profiles.driver_name(game.profiles.driver)
	data.car = chosen
	return data

func _button(box: Container, caption: String, action: Callable) -> Button:
	var b: Button = game._garage_button(box,action)
	b.text = caption
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func _label(words: String, size := 17) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size",size)
	content.add_child(label)
	return label

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	content.add_child(row)
	return row

func refresh() -> void:
	show()
	game.menu.hide()
	showing_rooms = session.peer==null
	var car_focus := get_viewport().gui_get_focus_owner()
	if not car_focus or not car_choices.is_ancestor_of(car_focus): car_focus = null
	for kept in [title_edit,address,room_list,note,car_choices]:
		if kept.get_parent(): kept.get_parent().remove_child(kept)
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	note.text = tr(session.message) if not session.message.is_empty() else ""
	if showing_rooms:
		_label(tr("Local Network"),30)
		var hosting := _row()
		hosting.add_child(title_edit)
		title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		first_action = _button(hosting,tr("Create room"),_host)
		_label(tr("Join a nearby room"))
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 96
		content.add_child(scroll)
		scroll.add_child(room_list)
		room_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list()
		_label(tr("Room missing? Enter the host’s LAN IP below."),15)
		var direct := _row()
		direct.add_child(address)
		address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(direct,tr("Join by LAN IP"),_direct)
		content.add_child(note)
		_button(content,tr("Back to garage"),back)
	elif session.members.is_empty():
		_label(tr("Connecting…"),26)
		_button(content,tr("Cancel"),back)
	else:
		_room()
	var focus := first_action if showing_rooms else content.find_next_valid_focus()
	if car_focus and car_choices.is_inside_tree(): focus = car_focus
	if focus: focus.grab_focus()

func _host() -> void:
	var title := title_edit.text.strip_edges()
	if title.is_empty(): title = tr("%s’s room")%game.profiles.driver_name(game.profiles.driver)
	session.laps = game.profiles.current().laps
	session.weather = game.profiles.current().port_weather
	session.racing = false
	if session.host(title,_identity())!=OK:
		session.browse()
		note.text = tr("Game port is in use")

func _list() -> void:
	if not showing_rooms or not visible: return
	for child in room_list.get_children():
		room_list.remove_child(child)
		child.queue_free()
	if session.listings.is_empty():
		var label := Label.new()
		label.text = tr("Looking for rooms on this network…")
		room_list.add_child(label)
	for listing in session.listings.values():
		var mode := tr("Harbor Chase") if listing.race else tr("Free Drive")
		var state := tr("In room") if listing.phase==Session.LOBBY else tr("In session")
		_button(room_list,"%s   ·   %s   ·   %d/4   ·   %s"%[listing.title,mode,listing.count,state],
			_join.bind(listing.address,listing.port))

func _direct() -> void:
	var host := address.text.strip_edges()
	if not host.is_valid_ip_address():
		note.text = tr("Enter the host’s LAN IP address")
		return
	_join(host,Session.GAME_PORT)

func _join(host: String, port: int) -> void:
	if session.join(host,_identity(),port)!=OK:
		session.browse()
		note.text = tr("Could not connect to room")

func _room() -> void:
	_label(session.room,27)
	var host := session.hosting()
	if host:
		var addresses := PackedStringArray()
		var other_addresses := PackedStringArray()
		for ip in IP.get_local_addresses():
			if not "." in ip or ":" in ip or ip.begins_with("127.") or ip.begins_with("169.254."): continue
			var private_ip: bool = ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") and int(ip.get_slice(".",1)) in range(16,32))
			if private_ip: addresses.append(ip)
			else: other_addresses.append(ip)
		if addresses.is_empty(): addresses = other_addresses
		var host_ip := _label(tr("Host LAN IP · %s")%", ".join(addresses),15)
		if not other_addresses.is_empty() and other_addresses!=addresses:
			host_ip.mouse_filter = Control.MOUSE_FILTER_PASS
			host_ip.tooltip_text = tr("Other local addresses · %s") % ", ".join(other_addresses)
	var settings := _row()
	var mode := tr("Harbor Chase") if session.racing else tr("Free Drive")
	var edit := host and session.phase==Session.LOBBY
	_button(settings,mode,func(): session.options(not session.racing,session.laps,session.weather)).disabled = not edit
	if session.racing:
		_button(settings,tr("Laps · %d  ›")%session.laps,func(): session.options(true,session.laps%3+1,session.weather)).disabled = not edit
	_button(settings,tr(Profiles.WEATHER_NAMES[session.weather]),func(): session.options(session.racing,session.laps,(session.weather+1)%3)).disabled = not edit
	for id in session.members:
		var m: Dictionary = session.members[id]
		var status := tr("Host") if id==1 else (tr("Ready") if m.ready else "")
		var line := _label("%s    %s · %s    %s"%[m.name,tr(Car.GARAGE[m.car].name),tr(Profiles.PAINT[m.paint]),status])
		line.modulate = Session.COLORS[m.slot]
	if session.phase==Session.LOBBY:
		content.add_child(car_choices)
		_show_setup()
		if host:
			var start := _button(content,tr("Start"),session.start_round)
			start.disabled = not session.can_start()
			if start.disabled: note.text = tr("Chase needs two drivers and everyone ready")
		elif session.racing:
			var ready: bool = session.members[session.local_id()].ready
			_button(content,tr("Not ready") if ready else tr("Ready up"),func(): session.ready_for_race.rpc_id(1,not ready))
	elif session.phase==Session.RESULTS:
		_label(tr("Race results"),23)
		for line in game.lan_results(): _label(line)
		if host: _button(content,tr("Return to room"),session.back_to_room)
	elif game.lan_drive.on_course and not game.lan_drive.local_driver:
		_label(tr("Joining the drive…"))
	elif game.lan_drive.on_course and session.phase==Session.DRIVING:
		_button(content,tr("Continue driving"),_resume)
		if host: _button(content,tr("End this run"),session.end_round)
	elif session.phase==Session.LOADING:
		_label(tr("Waiting for all drivers to load…"))
		if host: _button(content,tr("Return to room"),session.back_to_room)
	else: _label(tr("Race in progress · waiting for next round"))
	content.add_child(note)
	_button(content,tr("Close room") if host else tr("Leave room"),_leave)

func _show_setup() -> void:
	model_button.text = tr("Change car · %s") % tr(Car.GARAGE[chosen].name)
	game._label_setup_buttons(setup_buttons,game.profiles.setup(chosen))

func _change_car() -> void:
	chosen = (chosen+1)%Car.GARAGE.size()
	_show_setup()
	session.choose(_identity())

func _change_setup(key: String) -> void:
	game.profiles.cycle(chosen,key)
	_show_setup()
	session.choose(_identity())

func _leave() -> void:
	session.close("Room closed" if session.hosting() else "Left room")

func _resume() -> void:
	game.lan_menu_open = false
	hide()

func navigate(event: InputEvent) -> void:
	if not event is InputEventJoypadButton or not event.pressed: return
	var focus := get_viewport().gui_get_focus_owner()
	if not focus: return
	var sides := {JOY_BUTTON_DPAD_UP:SIDE_TOP,JOY_BUTTON_DPAD_DOWN:SIDE_BOTTOM,
		JOY_BUTTON_DPAD_LEFT:SIDE_LEFT,JOY_BUTTON_DPAD_RIGHT:SIDE_RIGHT}
	if event.button_index in sides:
		var next := focus.find_valid_focus_neighbor(sides[event.button_index])
		if next: next.grab_focus()
	elif event.button_index==JOY_BUTTON_A and focus is Button and not focus.disabled:
		focus.pressed.emit()
	else: return
	get_viewport().set_input_as_handled()

func back() -> void:
	if session.peer:
		if game.lan_drive.on_course and session.phase==Session.DRIVING: _resume()
		else: _leave()
	else:
		session._stop_discovery()
		hide()
		game._select(game.profiles.current().car)
		menu_button.grab_focus()

func _exit_tree() -> void:
	for kept in [title_edit,address,room_list,note,car_choices]:
		if not kept.get_parent(): kept.free()
