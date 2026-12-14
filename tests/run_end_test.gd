extends SceneTree
## Headless tests on the real run scene: both run endings bank the right amount, a run ends once,
## the return prompt only opens after the drill has gone underground and come back up, and shooting
## as it opens does not dismiss it. The prompt and results screen are driven with real key events
## pushed through the viewport (#43), so a wrong key or an unconsumed event fails here.
## Run: godot --headless --path . --script tests/run_end_test.gd

const SAVE_PATH := "user://save.json"

var _failed := false
var _save: Node
var _saved_text := ""
var _had_file := false


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame
	_save = root.get_node("Save")
	_had_file = FileAccess.file_exists(SAVE_PATH)
	if _had_file:
		_saved_text = FileAccess.get_file_as_string(SAVE_PATH)
	await test_death_banks_75_percent()
	await test_death_with_nothing_earned()
	await test_death_with_tiny_haul_keeps_everything()
	await test_voluntary_return_banks_everything()
	await test_run_ends_once()
	await test_prompt_not_open_at_run_start()
	await test_prompt_opens_after_returning_from_depth()
	await test_results_ignores_an_immediate_key_press()
	await test_space_on_prompt_confirms_and_banks_everything()
	await test_double_tap_space_does_not_skip_results()
	await test_shooting_while_surfacing_keeps_prompt_open()
	_restore_save()
	quit(1 if _failed else 0)


func _restore_save() -> void:
	if _had_file:
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		f.store_string(_saved_text)
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## A fresh run scene with a known wallet; the caller frees it with _finish.
func _run() -> Node:
	_save.money = 1000
	get_root().get_tree().paused = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	return main


func _finish(main: Node) -> void:
	paused = false
	main.queue_free()
	await process_frame


func test_death_banks_75_percent() -> void:
	var main := await _run()
	main._gem_value = 400
	main._on_player_died()
	_check("death: wallet rises by 300 of 400 earned", _save.money == 1300)
	_check("death: results screen visible", main._results.visible)
	_check("death: shows Lost line", main._results._label.text.contains("Lost: 100"))
	await _finish(main)


func test_death_with_nothing_earned() -> void:
	var main := await _run()
	main._gem_value = 0
	main._on_player_died()
	_check("death with 0 earned: wallet unchanged", _save.money == 1000)
	await _finish(main)


func test_death_with_tiny_haul_keeps_everything() -> void:
	var main := await _run()
	main._gem_value = 3
	main._on_player_died()
	_check("death with 3 earned: loss rounds to 0, wallet rises by 3", _save.money == 1003)
	await _finish(main)


func test_voluntary_return_banks_everything() -> void:
	var main := await _run()
	main._gem_value = 400
	main._on_return_confirmed()
	_check("voluntary return: wallet rises by 400", _save.money == 1400)
	_check("voluntary return: titled BACK ON THE SURFACE", main._results._label.text.contains("BACK ON THE SURFACE"))
	_check("voluntary return: no Lost line", not main._results._label.text.contains("Lost"))
	await _finish(main)


func test_run_ends_once() -> void:
	var main := await _run()
	main._gem_value = 400
	main._on_player_died()
	main._on_return_confirmed()
	main._on_player_died()
	_check("run ends once: only the first ending banks (300)", _save.money == 1300)
	await _finish(main)


func test_prompt_not_open_at_run_start() -> void:
	var main := await _run()
	for i in 5:
		await physics_frame
	_check("prompt is not visible at run start", not main._return_prompt.visible)
	await _finish(main)


func test_prompt_opens_after_returning_from_depth() -> void:
	var main := await _run()
	var start: Vector2 = main.drill.position
	main.drill.position = Vector2(start.x, 200.0) # underground, row 6
	await process_frame
	main.drill.position = start
	await process_frame
	_check("prompt opens after going underground and coming back", main._return_prompt.visible)
	_check("prompt pauses the game", paused)
	await _tap(KEY_ESCAPE)
	_check("Esc declines the prompt", not main._return_prompt.visible)
	_check("declining unpauses the game", not paused)
	_check("declining does not end the run", not main._ended and not main._results.visible)
	await process_frame
	_check("declined prompt does not reopen above ground", not main._return_prompt.visible)
	main.drill.position = Vector2(start.x, 200.0)
	await process_frame
	main.drill.position = start
	await process_frame
	_check("prompt reopens after another trip underground", main._return_prompt.visible)
	await _finish(main)


## Opens the prompt through Main the way play does: underground, then back above the ground line.
func _surface(main: Node) -> void:
	var start: Vector2 = main.drill.position
	main.drill.position = Vector2(start.x, 200.0)
	await process_frame
	main.drill.position = start
	await process_frame


## Issue #52: the prompt's buttons sit where the player aims, so clicking to shoot while flying up
## out of a tunnel pressed "Keep digging" the instant the prompt opened, leaving the player on the
## surface with no prompt. Clicks right after it opens must be ignored; later ones still work.
func test_shooting_while_surfacing_keeps_prompt_open() -> void:
	var main := await _run()
	var prompt: ReturnPrompt = main._return_prompt
	var stay: Button = prompt._return_button.get_parent().get_child(2)
	main.terrain.carve(Rect2i(0, 0, 1, 4)) # a shaft straight up to the ground line
	main.drill.position = Vector2(Terrain.TILE * 0.5, 100.0) # row 3, inside the shaft
	main.drill.facing = Vector2i.UP
	Input.action_press("ui_up")
	var opened_at := -1
	var frame := 0
	# Keep clicking (press, then release a few frames later) on "Keep digging" the whole way up,
	# then for 300 ms after the prompt opens: well inside the delay.
	while frame < 300 and (opened_at < 0 or Time.get_ticks_msec() - opened_at < 300):
		if frame % 4 == 0:
			_click(stay, true)
		elif frame % 4 == 2:
			_click(stay, false)
		await physics_frame
		frame += 1
		if opened_at < 0 and prompt.visible:
			opened_at = Time.get_ticks_msec()
	Input.action_release("ui_up")
	_check("shooting: prompt opened on reaching the surface", opened_at >= 0)
	_check("shooting: clicks right after opening don't dismiss the prompt", prompt.visible)
	_check("shooting: game stays paused on the prompt", paused)
	_check("shooting: run has not ended", not main._ended)
	await create_timer(ReturnPrompt.MOUSE_DELAY_MSEC / 1000.0 + 0.1, true, false, true).timeout
	_click(stay, true)
	await process_frame
	_click(stay, false)
	await process_frame
	_check("shooting: a click after the delay still presses Keep digging", not prompt.visible and not paused)
	await _finish(main)


## A left mouse press or release at the centre of `button`, delivered like a real click.
func _click(button: Control, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = button.get_global_rect().get_center()
	ev.global_position = ev.position
	root.push_input(ev, true)


## A quick double-tap of Space (confirm the prompt, then continue) must not skip the summary.
func test_results_ignores_an_immediate_key_press() -> void:
	var results := ResultsScreen.new()
	root.add_child(results)
	await process_frame
	var fired := [0]
	results.retry.connect(func() -> void: fired[0] += 1)
	results.show_results("summary")
	await _tap(KEY_SPACE)
	_check("results ignores Space right after opening", fired[0] == 0)
	_check("results stays open after the ignored Space", results.visible)
	await create_timer(ResultsScreen.KEY_DELAY_MSEC / 1000.0 + 0.1, true, false, true).timeout
	await _tap(KEY_SPACE)
	_check("results accepts Space after the short delay", fired[0] == 1)
	paused = false
	results.queue_free()
	await process_frame


func test_space_on_prompt_confirms_and_banks_everything() -> void:
	var main := await _run()
	main._gem_value = 400
	await _surface(main)
	_check("space: prompt open before the key press", main._return_prompt.visible)
	await _tap(KEY_SPACE)
	_check("space: prompt closes", not main._return_prompt.visible)
	_check("space: run ends", main._ended)
	_check("space: wallet rises by the full 400", _save.money == 1400)
	_check("space: results screen visible", main._results.visible)
	_check("space: no Lost line", not main._results._label.text.contains("Lost"))
	await _finish(main)


## The same double-tap through Main: the Space that confirms the prompt is consumed there, the next
## one inside 300 ms is ignored by the results screen, and one after the delay continues.
func test_double_tap_space_does_not_skip_results() -> void:
	var main := await _run()
	main._results.retry.disconnect(main._on_retry) # continuing would change scene under the test
	var fired := [0]
	main._results.retry.connect(func() -> void: fired[0] += 1)
	await _surface(main)
	await _tap(KEY_SPACE)
	_check("double tap: first Space opens results without continuing", main._results.visible and fired[0] == 0)
	await _tap(KEY_SPACE)
	_check("double tap: second Space inside 300 ms is ignored", main._results.visible and fired[0] == 0)
	await create_timer(ResultsScreen.KEY_DELAY_MSEC / 1000.0 + 0.1, true, false, true).timeout
	await _tap(KEY_SPACE)
	_check("double tap: a later Space continues", fired[0] == 1)
	await _finish(main)


## A key press and release delivered through the viewport like real input.
func _tap(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		root.push_input(ev, true)
	await process_frame
