extends SceneTree
## Headless tests for the Esc pause menu on the surface hub (#129): Esc opens it with only Resume and
## Quit, Quit goes to the start menu, the shop keeps its own Esc, and music keeps playing.
## Run: godot --headless --path . --script tests/surface_pause_test.gd

var _failed := false
var _save: Node


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame
	_save = root.get_node("Save")
	_save.enter_sandbox()
	await test_esc_opens_and_closes()
	await test_shop_keeps_esc()
	await test_quit_to_title()
	_save.exit_sandbox()
	paused = false
	quit(1 if _failed else 0)


func _surface() -> Node:
	paused = false
	change_scene_to_file("res://scenes/surface.tscn")
	await process_frame
	await process_frame
	return current_scene


func _tap(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		root.push_input(e, true)
	await process_frame


func test_esc_opens_and_closes() -> void:
	var surface := await _surface()
	var menu: PauseMenu = surface._pause_menu
	_check("menu hidden on arrival", not menu.visible and not paused)
	await _tap(KEY_ESCAPE)
	_check("Esc opens the menu and pauses", menu.visible and paused)
	_check("Resume focused", root.gui_get_focus_owner() == menu._resume_button)
	var shown: Array = menu.find_children("*", "Button", true, false) \
			.filter(func(b: Button) -> bool: return b.is_visible_in_tree()) \
			.map(func(b: Button) -> Button: return b)
	_check("only Resume and Quit on the surface", shown == [menu._resume_button, menu._quit_button])
	_check("music keeps processing while paused", surface.get_node("AudioStreamPlayer").process_mode == Node.PROCESS_MODE_ALWAYS)
	await _tap(KEY_DOWN)
	_check("Down moves to Quit", root.gui_get_focus_owner() == menu._quit_button)
	await _tap(KEY_ESCAPE)
	_check("Esc again closes and unpauses", not menu.visible and not paused)
	await process_frame
	_check("closing Esc does not reopen the menu", not menu.visible)


func test_shop_keeps_esc() -> void:
	var surface := await _surface()
	surface._shop.open()
	await process_frame
	await _tap(KEY_ESCAPE)
	_check("shop: Esc closes the shop", not surface._shop.visible)
	_check("shop: pause menu stays closed", not surface._pause_menu.visible and not paused)


func test_quit_to_title() -> void:
	var surface := await _surface()
	var before: int = _save.money
	await _tap(KEY_ESCAPE)
	surface._pause_menu._quit_button.pressed.emit()
	await process_frame
	await process_frame
	_check("quit: start menu loaded", current_scene != null and current_scene.scene_file_path == "res://scenes/start_menu.tscn")
	_check("quit: tree unpaused", not paused)
	_check("quit: wallet unchanged", _save.money == before)
