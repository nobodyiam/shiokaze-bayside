extends SceneTree
## Use --language en_US or zh_TW. A graphical run also exercises the native window.
var failed := false
var game
var prefix := "user://display-test-%d"%OS.get_process_id()

func _initialize() -> void: call_deferred("_test")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ",message)
	else:
		push_error(message)
		failed = true

func open_game() -> void:
	game = preload("res://game.tscn").instantiate()
	game.profiles.path = prefix+".save"
	game.profiles.legacy_path = prefix+".legacy"
	game.display_settings_path = prefix+".cfg"
	root.add_child(game)
	game.set_physics_process(false)

func press_f11() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F11
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	var release := InputEventKey.new()
	release.keycode = KEY_F11
	Input.parse_input_event(release)
	Input.flush_buffered_events()

func wait_for_window(full: bool) -> void:
	var deadline := Time.get_ticks_msec()+5000
	while game._is_fullscreen()!=full and Time.get_ticks_msec()<deadline:
		await process_frame
	# macOS changes the logical mode before finishing the native animation.
	await create_timer(0.7).timeout

func _test() -> void:
	var chinese := TranslationServer.get_locale().get_slice("_",0)=="zh"
	open_game()
	await process_frame
	check(root.title==("潮风湾岸" if chinese else "Shiokaze Bayside"),"window title follows the system language")
	check(game.time_button.text.contains("黄昏" if chinese else "Dusk") and game.buttons[0].text.contains("恶魔 Z" if chinese else "Devil Z"),
		"garage options and vehicle names use the selected language")
	check(game.profile_button.text.contains("车手 1" if chinese else "Driver 1"),"the generated driver name is localized")
	check(game.quit_button.text==("退出游戏" if chinese else "Quit Game") and game.quit_button.is_visible_in_tree()
		and game.quit_button.get_global_rect().end.y<=root.get_visible_rect().end.y,
		"the localized quit button fits inside the garage window")
	var play := game.harbor_button.find_valid_focus_neighbor(SIDE_BOTTOM) as Button
	check(play!=null and play.find_valid_focus_neighbor(SIDE_BOTTOM)==game.quit_button and game.harbor_button.has_focus(),
		"the D-pad can reach Quit below the play options while Chase keeps initial focus")
	game.profiles.name_account("晴天",false)
	game._open_accounts()
	check(game.garage_panel.entries.get_item_text(1).contains("晴天") and game.garage_panel.heading.text==("本机车手账号" if chinese else "Local Drivers"),
		"profile controls are localized and a chosen driver name survives verbatim")
	game.garage_panel.close()
	var native_window := DisplayServer.get_name()!="headless"
	var original_size := root.size
	if native_window:
		game.fullscreen_button.pressed.emit()
		await wait_for_window(true)
		check(game._is_fullscreen() and game.fullscreen_button.text.contains("退出全屏" if chinese else "Exit Full Screen"),
			"the garage button enters fullscreen and offers to return to a window")
		game.free()
		root.mode = Window.MODE_WINDOWED
		await create_timer(0.8).timeout
		open_game()
		await wait_for_window(true)
		check(game._is_fullscreen(),"a new game window restores the saved fullscreen preference")
	game.primed_port_modes[Vector3i(game.picked,1,0)] = true
	game._start_harbor()
	game._run_step(1.0/60,0.5,0.0,0.0)
	check(not game.quit_button.is_visible_in_tree(),"the quit button stays in the garage")
	check(game.dash.text.contains("港区大桥" if chinese else "Harbor Bridge") and game.standings.visible and game.standings.place==5
		and game.standings.gap_caption==("距上一名" if chinese else "Gap ahead"),
		"the chase HUD translates the route and race position")
	check(game.music_label.text.contains("切歌" if chinese else "Next"),"radio controls follow the system language")
	if native_window:
		press_f11()
		await wait_for_window(false)
		check(not game._is_fullscreen() and game.driving and root.size==original_size,"F11 returns to the original window size during the race")
		var settings := ConfigFile.new()
		check(settings.load(game.display_settings_path)==OK and settings.get_value("display","fullscreen",true)==false,"returning to windowed mode is saved")
	game.free()
	for suffix in [".save",".cfg"]:
		if FileAccess.file_exists(prefix+suffix):
			DirAccess.remove_absolute(prefix+suffix)
	quit(int(failed))
