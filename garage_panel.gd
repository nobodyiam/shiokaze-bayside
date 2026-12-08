extends ColorRect

signal dismissed

const Profiles = preload("res://profiles.gd")
var profiles: Profiles
var pending_delete := -1
var heading := Label.new()
var caption := Label.new()
var entries := ItemList.new()
var name_entry := LineEdit.new()
var feedback := Label.new()
var name_box := VBoxContainer.new()
var account_actions := HBoxContainer.new()
var confirmation := HBoxContainer.new()
var remove := Button.new()
var cancel := Button.new()
var confirm := Button.new()
var action := Button.new()
var create := Button.new()
var rename := Button.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.014,0.028,0.055,0.83)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.custom_minimum_size.x = 568
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("#102133")
	skin.border_color = Color("#406574")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(12)
	skin.content_margin_left = 24
	skin.content_margin_right = 24
	skin.content_margin_top = 18
	skin.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel",skin)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	stack.add_theme_constant_override("separation",9)
	var header := HBoxContainer.new()
	stack.add_child(header)
	header.add_child(heading)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size",27)
	var back := Button.new()
	header.add_child(back)
	back.text = tr("Back to Garage")
	back.pressed.connect(close)
	stack.add_child(caption)
	caption.modulate = Color("#bdd8df")
	stack.add_child(entries)
	entries.custom_minimum_size = Vector2(520,156)
	entries.allow_reselect = true
	entries.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	entries.add_theme_constant_override("v_separation",7)
	entries.item_activated.connect(func(_index): _activate())
	stack.add_child(account_actions)
	account_actions.add_child(action)
	action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_actions.add_child(remove)
	remove.text = tr("Delete Selected Profile…")
	remove.pressed.connect(_ask_delete)
	stack.add_child(confirmation)
	confirmation.add_child(cancel)
	confirmation.add_child(confirm)
	for b in [cancel,confirm]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.text = tr("Cancel")
	cancel.pressed.connect(_cancel_delete)
	confirm.text = tr("Confirm Deletion")
	confirm.pressed.connect(_confirm_delete)
	action.custom_minimum_size.y = 36
	action.pressed.connect(_activate)
	stack.add_child(name_box)
	name_box.add_child(name_entry)
	name_entry.placeholder_text = tr("Enter a new driver name")
	name_entry.max_length = Profiles.NAME_LIMIT
	name_entry.text_submitted.connect(func(_text): _name(false))
	var edit_buttons := HBoxContainer.new()
	name_box.add_child(edit_buttons)
	for b in [create,rename]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit_buttons.add_child(b)
	create.text = tr("Create and Sign In")
	create.pressed.connect(_name.bind(false))
	rename.text = tr("Rename Current Driver")
	rename.pressed.connect(_name.bind(true))
	stack.add_child(feedback)
	feedback.modulate = Color("#ffcc92")
	feedback.hide()
	hide()

func show_accounts() -> void:
	pending_delete = -1
	confirmation.hide()
	account_actions.show()
	entries.show()
	name_box.show()
	feedback.hide()
	show()
	entries.grab_focus()
	heading.text = tr("Local Drivers")
	caption.text = tr("Current driver · %s") % profiles.driver_name(profiles.driver)
	entries.clear()
	for owner in profiles.accounts.size():
		var label := profiles.driver_name(owner)
		if owner == profiles.driver:
			label = tr("%s    · Current") % label
		entries.add_item(label)
	entries.select(profiles.driver)
	entries.ensure_current_is_visible()
	name_entry.clear()
	action.text = tr("Sign In as Selected Driver")

func _activate() -> void:
	var selected := entries.get_selected_items()
	if selected.is_empty():
		return
	if profiles.login(selected[0]):
		close()
	else:
		_error(tr("Could not save the profile. Please try again."))

func _ask_delete() -> void:
	var selected := entries.get_selected_items()
	if selected.is_empty():
		return
	pending_delete = selected[0]
	heading.text = tr("Delete Driver Profile")
	caption.text = tr("Delete “%s” and their garage, unlocks and records?") % profiles.driver_name(pending_delete)
	if profiles.accounts.size()==1:
		caption.text += "\n" + tr("A new driver profile will be created.")
	entries.hide()
	account_actions.hide()
	name_box.hide()
	feedback.hide()
	confirmation.show()
	cancel.grab_focus()

func _cancel_delete() -> void:
	var previous := pending_delete
	show_accounts()
	entries.select(previous)
	entries.ensure_current_is_visible()

func _confirm_delete() -> void:
	if profiles.delete_account(pending_delete):
		show_accounts()
	else:
		_error(tr("Could not delete the profile. Please try again."))

func _name(is_rename: bool) -> void:
	var message := profiles.name_account(name_entry.text,is_rename)
	if message.is_empty():
		close()
	else:
		_error(message)
		name_entry.grab_focus()

func _error(message: String) -> void:
	feedback.text = message
	feedback.show()

func close() -> void:
	hide()
	dismissed.emit()

func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventJoypadButton or not event.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var sides := {JOY_BUTTON_DPAD_UP:SIDE_TOP, JOY_BUTTON_DPAD_DOWN:SIDE_BOTTOM,
		JOY_BUTTON_DPAD_LEFT:SIDE_LEFT, JOY_BUTTON_DPAD_RIGHT:SIDE_RIGHT}
	if focus != null and event.button_index in sides:
		var side: int = sides[event.button_index]
		var next_row := -1
		if focus == entries and side in [SIDE_TOP,SIDE_BOTTOM]:
			var selected := entries.get_selected_items()
			if not selected.is_empty():
				next_row = selected[0] + (1 if side==SIDE_BOTTOM else -1)
		if next_row >= 0 and next_row < entries.item_count:
			entries.select(next_row)
			entries.ensure_current_is_visible()
		else:
			var next := focus.find_valid_focus_neighbor(side)
			if next != null:
				next.grab_focus()
		get_viewport().set_input_as_handled()
		return
	match event.button_index:
		JOY_BUTTON_B:
			_back()
		JOY_BUTTON_A:
			if focus is Button:
				focus.pressed.emit()
			elif focus == entries:
				_activate()
			else:
				return
		_:
			return
	get_viewport().set_input_as_handled()


func _back() -> void:
	if pending_delete>=0:
		_cancel_delete()
	else:
		close()
