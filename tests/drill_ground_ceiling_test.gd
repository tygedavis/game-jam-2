extends SceneTree
## Headless tests: the drill can't rise above the ground line into the sky ("flying") or glide along it.
## Run: godot --headless --path . --script tests/drill_ground_ceiling_test.gd

var _failed := false


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame
	test_cannot_fly_from_spawn()
	test_cannot_drive_along_surface()
	test_drives_sideways_underground()
	test_climbs_out_of_hole_to_ground_line()
	test_noclip_cannot_fly()
	await test_up_at_spawn_does_not_flip()
	await test_up_underground_still_faces_up()
	await test_sideways_at_spawn_does_not_flip()
	quit(1 if _failed else 0)


## Plain dirt everywhere, with an open shaft (column 0, rows 0..3) for climbing out.
func _terrain() -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	root.add_child(t)
	for y in range(0, 4):
		t.damage(Vector2i(0, y), 1.0e9)
	return t


func _drill(t: Terrain, pos: Vector2) -> Drill:
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	d.terrain = t
	d.position = pos
	root.add_child(d)
	return d


func _free(nodes: Array) -> void:
	for n in nodes:
		n.queue_free()


func test_cannot_fly_from_spawn() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, -12))
	for i in 20:
		d._move_axis(Vector2(0, -5))
	_check("spawn: moving up stays on the ground line", is_equal_approx(d.position.y, d.surface_y()))
	_check("spawn: drill bottom rests on the ground", is_equal_approx(d.rect().end.y, Drill.GROUND_Y))
	_free([d, t])


func test_cannot_drive_along_surface() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(200, -12))
	d._move_axis(Vector2(40, 0))
	_check("surface: can't drive sideways along the ground line", is_equal_approx(d.position.x, 200.0))
	d._move_axis(Vector2(-40, 0))
	_check("surface: can't drive the other way either", is_equal_approx(d.position.x, 200.0))
	_free([d, t])


## Below the ground line the drill moves sideways as usual (here along a dug tunnel in row 2).
func test_drives_sideways_underground() -> void:
	var t := _terrain()
	for x in range(0, 4):
		t.damage(Vector2i(x, 2), 1.0e9)
	var d := _drill(t, Vector2(16, 80))
	d._move_axis(Vector2(40, 0))
	_check("underground: drives sideways along a tunnel", is_equal_approx(d.position.x, 56.0))
	_free([d, t])


func test_climbs_out_of_hole_to_ground_line() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 100))
	for i in 40:
		d._move_axis(Vector2(0, -5))
	_check("hole: climbs all the way up to the ground line", is_equal_approx(d.position.y, d.surface_y()))
	_check("hole: reaches row -1 so the return prompt can open", t.world_to_cell(d.position).y == -1)
	_free([d, t])


func test_noclip_cannot_fly() -> void:
	var dev := root.get_node("DevMode")
	var t := _terrain()
	var d := _drill(t, Vector2(16, -12))
	dev.set_flag(&"noclip", true)
	d._move_axis(Vector2(0, -50))
	d._move_axis(Vector2(50, 0))
	dev.set_flag(&"noclip", false)
	_check("noclip: still capped at the ground line", is_equal_approx(d.position.y, d.surface_y()))
	_check("noclip: still can't drive along the ground line", is_equal_approx(d.position.x, 16.0))
	_free([d, t])


## Holds the up action for a few physics frames.
func _hold_up() -> void:
	Input.action_press("ui_up")
	for i in 3:
		await physics_frame
	Input.action_release("ui_up")


func test_up_at_spawn_does_not_flip() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, -12))
	await _hold_up()
	_check("spawn: pressing up keeps the drill facing down", d.facing == Vector2i.DOWN)
	_free([d, t])


func test_sideways_at_spawn_does_not_flip() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, -12))
	Input.action_press("ui_right")
	for i in 3:
		await physics_frame
	Input.action_release("ui_right")
	_check("spawn: pressing right keeps the drill facing down", d.facing == Vector2i.DOWN)
	_check("spawn: pressing right doesn't move the drill", is_equal_approx(d.position.x, 16.0))
	_free([d, t])


func test_up_underground_still_faces_up() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 100))
	await _hold_up()
	_check("underground: pressing up turns the drill to face up", d.facing == Vector2i.UP)
	_free([d, t])
