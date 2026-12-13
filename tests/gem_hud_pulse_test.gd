extends SceneTree
## Headless tests: the HUD gem counter shows the counts and pulses each time a gem is absorbed.
## Run: godot --headless --path . --script tests/gem_hud_pulse_test.gd

var _failed := false


func _init() -> void:
	await process_frame
	await test_counter_pulse()
	await test_main_pulses_on_absorb()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func test_counter_pulse() -> void:
	var counter := GemCounter.new()
	root.add_child(counter)
	counter.show_counts(3, 45)
	_check("counter shows count and value", counter.text == "Gems 3 (value 45)")
	_check("not pulsing before any gem", not counter.is_pulsing() and counter.scale == Vector2.ONE)
	counter.pulse()
	_check("pulse grows the counter", is_equal_approx(counter.scale.x, counter.pulse_scale))
	_check("pulse flashes the pulse colour", counter.modulate == counter.pulse_color)
	_check("pulsing after pulse()", counter.is_pulsing())
	await create_timer(counter.pulse_time * 0.5).timeout
	counter.pulse()
	_check("a new gem mid-pulse restarts it", is_equal_approx(counter.scale.x, counter.pulse_scale))
	await create_timer(counter.pulse_time + 0.15).timeout
	_check("pulse settles back to normal size", counter.scale.is_equal_approx(Vector2.ONE))
	_check("pulse fades back to normal colour", counter.modulate.is_equal_approx(Color.WHITE))
	_check("pulse has stopped", not counter.is_pulsing())
	counter.queue_free()


func test_main_pulses_on_absorb() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var hud: GemCounter = main._gem_hud
	var def: GemDef = main.terrain.gem_defs[0]
	main.terrain.gem_broken.emit(def, Vector2(64, 64))
	_check("breaking a gem does not pulse the counter", not hud.is_pulsing())
	for child in main.get_children():
		if child is GemShards:
			child.advance(child.total_time() + 0.01)
	_check("absorbing a gem pulses the counter", hud.is_pulsing())
	_check("counter shows the absorbed gem", hud.text.begins_with("Gems 1 "))
	main.queue_free()
	await process_frame
