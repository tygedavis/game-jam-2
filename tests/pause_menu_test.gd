extends SceneTree
## Headless tests for the Esc pause menu on the real run scene (issue #100): Esc opens and closes
## it, focus and keyboard navigation, it never steals Esc from the return prompt, the dev panel or
## the results screen, music keeps playing, and Back to Surface and Quit (to the start menu, #129)
## save nothing. Driven by real key events.
## Run: godot --headless --path . --script tests/pause_menu_test.gd

var _failed := false
var _save: Node
var _dev: Node


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame
	_save = root.get_node("Save")
	_dev = root.get_node("DevMode")
	# Sandbox: nothing this test does can write the real save file.
	_save.enter_sandbox()
	await test_esc_opens_and_closes()
	await test_resume_button_and_focus()
	await test_esc_with_return_prompt_only_declines()
	await test_esc_with_dev_panel_only_closes_it()
	await test_no_pause_after_run_ended()
	await test_dev_panel_on_top_keeps_paused()
	await test_music_keeps_playing()
	await test_click_delay()
	await test_leave_saves_nothing("back", "res://scenes/surface.tscn")
	await test_leave_saves_nothing("quit", "res://scenes/start_menu.tscn")
	_save.exit_sandbox()
	paused = false
	quit(1 if _failed else 0)


func _key(code: Key, pressed := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	root.push_input(e, true)


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	await process_frame


func _run() -> Node:
	paused = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	return main


func _finish(main: Node) -> void:
	paused = false
	main.queue_free()
	await process_frame


func test_esc_opens_and_closes() -> void:
	var main := await _run()
	var menu: PauseMenu = main._pause_menu
	_check("menu hidden at run start", not menu.visible and not paused)
	await _tap(KEY_ESCAPE)
	_check("Esc opens the menu", menu.visible)
	_check("Esc pauses the game", paused)
	var drill_pos: Vector2 = main.drill.position
	var spawn_timer: float = main._spawn_timer
	for i in 5:
		await physics_frame
	_check("paused: spawn timer stops", is_equal_approx(main._spawn_timer, spawn_timer))
	_check("paused: drill does not move", main.drill.position == drill_pos)
	await _tap(KEY_ESCAPE)
	_check("Esc again closes the menu", not menu.visible)
	_check("Esc again unpauses", not paused)
	await process_frame
	_check("closing Esc does not reopen the menu", not menu.visible)
	await _finish(main)


func test_resume_button_and_focus() -> void:
	var main := await _run()
	var menu: PauseMenu = main._pause_menu
	await _tap(KEY_ESCAPE)
	_check("focus: Resume focused on open", root.gui_get_focus_owner() == menu._resume_button)
	await _tap(KEY_TAB)
	_check("focus: Tab moves to Back to Surface", root.gui_get_focus_owner() == menu._surface_button)
	await _tap(KEY_DOWN)
	_check("focus: Down moves to Quit", root.gui_get_focus_owner() == menu._quit_button)
	await _tap(KEY_UP)
	await _tap(KEY_UP)
	_check("focus: Up moves back to Resume", root.gui_get_focus_owner() == menu._resume_button)
	var resumed := [0]
	menu.resumed.connect(func() -> void: resumed[0] += 1)
	await _tap(KEY_ENTER)
	_check("Enter on Resume closes and unpauses", not menu.visible and not paused and resumed[0] == 1)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_SPACE)
	_check("Space on Resume closes and unpauses", not menu.visible and not paused)
	_check("menu has exactly three buttons (Resume, Back to Surface, Quit)", _buttons(menu).size() == 3)
	await _finish(main)


func test_esc_with_return_prompt_only_declines() -> void:
	var main := await _run()
	main._return_prompt.open()
	await process_frame
	await _tap(KEY_ESCAPE)
	_check("prompt: Esc declines the prompt", not main._return_prompt.visible)
	_check("prompt: pause menu stays closed", not main._pause_menu.visible)
	_check("prompt: game unpaused", not paused)
	await _finish(main)


func test_esc_with_dev_panel_only_closes_it() -> void:
	var main := await _run()
	var panel: Node = _dev.get_node("DevPanel")
	panel.set_open(true)
	await _tap(KEY_ESCAPE)
	_check("dev panel: Esc closes the panel", not panel.is_open())
	_check("dev panel: pause menu stays closed", not main._pause_menu.visible)
	_check("dev panel: game unpaused", not paused)
	await _finish(main)


func test_no_pause_after_run_ended() -> void:
	var main := await _run()
	main._gem_value = 0
	main._on_player_died()
	await process_frame
	await _tap(KEY_ESCAPE)
	_check("results: pause menu does not open", not main._pause_menu.visible)
	_check("results: results screen still showing", main._results.visible)
	paused = false # as if the results screen were still up but the tree ran
	await _tap(KEY_ESCAPE)
	_check("ended run: Esc never opens the menu", not main._pause_menu.visible)
	await _finish(main)


func test_dev_panel_on_top_keeps_paused() -> void:
	var main := await _run()
	var panel: Node = _dev.get_node("DevPanel")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_QUOTELEFT)
	_check("stack: dev panel opens over the menu", panel.is_open() and main._pause_menu.visible)
	await _tap(KEY_QUOTELEFT)
	_check("stack: closing the panel with backtick leaves the game paused", paused and main._pause_menu.visible)
	await _tap(KEY_QUOTELEFT)
	await _tap(KEY_ESCAPE)
	_check("stack: Esc closes only the panel", not panel.is_open() and main._pause_menu.visible and paused)
	await _tap(KEY_ESCAPE)
	_check("stack: next Esc closes the menu and unpauses", not main._pause_menu.visible and not paused)
	await _finish(main)


func test_music_keeps_playing() -> void:
	var main := await _run()
	var music: AudioStreamPlayer2D = main.get_node("Undergroundmusic")
	_check("music: keeps processing while the tree is paused", music.process_mode == Node.PROCESS_MODE_ALWAYS)
	# Headless clears audio streams (HeadlessAudio), so give it a silent one to watch.
	var gen := AudioStreamGenerator.new()
	music.stream = gen
	music.play()
	await process_frame
	var playback := music.get_stream_playback()
	await _tap(KEY_ESCAPE)
	for i in 3:
		await process_frame
	_check("music: playing is not stopped by the pause", music.playing and not music.stream_paused)
	await _tap(KEY_ESCAPE)
	for i in 3:
		await process_frame
	_check("music: not restarted on resume (same playback)", music.playing and music.get_stream_playback() == playback)
	music.stop()
	music.stream = null
	await _finish(main)


func test_click_delay() -> void:
	var main := await _run()
	var menu: PauseMenu = main._pause_menu
	await _tap(KEY_ESCAPE)
	await process_frame
	_click(menu._quit_button, true)
	await process_frame
	_click(menu._quit_button, false)
	await process_frame
	_check("clicks right after opening are ignored", menu.visible and not main._ended)
	await create_timer(PauseMenu.MOUSE_DELAY_MSEC / 1000.0 + 0.1, true, false, true).timeout
	_click(menu._resume_button, true)
	await process_frame
	_click(menu._resume_button, false)
	await process_frame
	_check("a click after the delay presses Resume", not menu.visible and not paused)
	await _finish(main)


## Back to Surface ("back") and Quit ("quit") both abandon the run with nothing saved; they differ
## only in where they go.
func test_leave_saves_nothing(which: String, scene: String) -> void:
	var main := await _run()
	var before: int = _save.money
	var gem: GemDef = GemDef.new()
	gem.display_name = "Test gem"
	gem.value = 50
	main._on_gem_collected(gem)
	main._on_gem_collected(gem)
	_check(which + ": gems collected this run", main._gem_value == 100)
	await _tap(KEY_ESCAPE)
	var button: Button = main._pause_menu._surface_button if which == "back" else main._pause_menu._quit_button
	button.pressed.emit()
	_check(which + ": wallet unchanged (bank never called)", _save.money == before)
	_check(which + ": results screen never shown", not main._results.visible)
	_check(which + ": tree unpaused", not paused)
	await process_frame
	await process_frame
	_check(which + ": loads " + scene, current_scene != null and current_scene.scene_file_path == scene)
	var layers := current_scene.find_children("*", "CanvasLayer", true, false)
	_check(which + ": no pause menu after leaving", layers.all(func(n: Node) -> bool: return not (n is PauseMenu)))
	await _tap(KEY_ESCAPE)
	_check(which + ": Esc does not pause after leaving", not paused)
	_check(which + ": wallet still unchanged after the scene change", _save.money == before)
	if is_instance_valid(main):
		main.queue_free()
	await process_frame


func _buttons(menu: Node) -> Array[Node]:
	return menu.find_children("*", "Button", true, false)


## A left mouse press or release at the centre of `button`, delivered like a real click.
func _click(button: Control, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = button.get_global_rect().get_center()
	ev.global_position = ev.position
	root.push_input(ev, true)
