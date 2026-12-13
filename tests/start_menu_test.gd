extends SceneTree
## Headless tests for the start menu (issue #129): it is the main scene, focus and keyboard
## navigation, Continue keeps the save, New Game asks before erasing one, Fullscreen toggles, and
## the buttons load the surface hub. Runs in the Save sandbox, so the real save file is never touched.
## Run: godot --headless --path . --script tests/start_menu_test.gd

const START := "res://scenes/start_menu.tscn"
const SURFACE := "res://scenes/surface.tscn"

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
	_check("start menu is the main scene", ProjectSettings.get_setting("application/run/main_scene") == START)
	await test_fresh_save()
	await test_continue_keeps_save()
	await test_new_game_confirm()
	await test_fullscreen_and_buttons()
	_save.exit_sandbox()
	quit(1 if _failed else 0)


func _set_save(money: int, unlocked: Array) -> void:
	_save.money = money
	_save.unlocked = unlocked


func _open() -> Node:
	change_scene_to_file(START)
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


func _on_surface() -> bool:
	await process_frame
	await process_frame
	return current_scene != null and current_scene.scene_file_path == SURFACE


func test_fresh_save() -> void:
	_set_save(0, [])
	var menu: Node = await _open()
	_check("fresh: Continue hidden", not menu._continue_button.visible)
	_check("fresh: New Game focused", root.gui_get_focus_owner() == menu._new_game_button)
	await _tap(KEY_ENTER)
	_check("fresh: New Game skips the confirm and loads the surface", await _on_surface())


func test_continue_keeps_save() -> void:
	_set_save(500, ["weapon/x"])
	var menu: Node = await _open()
	_check("save: Continue shown and focused", menu._continue_button.visible and root.gui_get_focus_owner() == menu._continue_button)
	await _tap(KEY_DOWN)
	_check("save: Down moves to New Game", root.gui_get_focus_owner() == menu._new_game_button)
	await _tap(KEY_UP)
	await _tap(KEY_SPACE)
	_check("save: Continue loads the surface", await _on_surface())
	_check("save: Continue keeps money and unlocks", _save.money == 500 and _save.unlocked == ["weapon/x"])


func test_new_game_confirm() -> void:
	_set_save(500, ["weapon/x"])
	var menu: Node = await _open()
	menu._new_game_button.grab_focus()
	await _tap(KEY_ENTER)
	_check("new game: asks first", menu._confirm.visible and not menu._main.visible)
	_check("new game: Cancel focused", root.gui_get_focus_owner() == menu._confirm_no)
	await _tap(KEY_ESCAPE)
	_check("new game: Esc cancels back to the menu", not menu._confirm.visible and menu._main.visible)
	_check("new game: focus back on New Game", root.gui_get_focus_owner() == menu._new_game_button)
	_check("new game: cancel keeps the save", _save.money == 500)
	await _tap(KEY_ENTER)
	menu._confirm_no.pressed.emit()
	_check("new game: Cancel button cancels too", menu._main.visible and _save.money == 500)
	await _tap(KEY_ENTER)
	menu._confirm_yes.pressed.emit()
	_check("new game: confirm erases the save", _save.money == 0 and _save.unlocked.is_empty())
	_check("new game: confirm loads the surface", await _on_surface())


func test_fullscreen_and_buttons() -> void:
	_set_save(10, [])
	var menu: Node = await _open()
	var names: Array = menu.find_children("*", "BaseButton", true, false) \
			.filter(func(b: BaseButton) -> bool: return b.is_visible_in_tree()) \
			.map(func(b: BaseButton) -> String: return b.text)
	_check("buttons: Continue, New Game, Fullscreen, Quit", names == ["Continue", "New Game", "Fullscreen", "Quit"])
	var start: bool = menu._fullscreen_button.button_pressed
	menu._fullscreen_button.button_pressed = not start
	_check("fullscreen: toggling flips the button", menu._fullscreen_button.button_pressed != start)
	menu._fullscreen_button.button_pressed = start
	_check("fullscreen: toggling back restores it", menu._fullscreen_button.button_pressed == start)
	_check("quit: Quit is wired", menu._quit_button.pressed.get_connections().size() == 1)
	menu.queue_free()
	await process_frame
