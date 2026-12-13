extends SceneTree
## Headless tests: the drill digs one tile at a time, whatever its alignment with the grid (#19).
## Run: godot --headless --path . --script tests/drill_dig_one_tile_test.gd

var _failed := false


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame
	test_straddling_digs_one_tile()
	test_centred_digs_one_tile()
	test_sideways_straddling_digs_one_tile()
	test_straddling_still_advances()
	test_open_edge_digs_nothing()
	test_run_spawn_faces_one_tile()
	quit(1 if _failed else 0)


## Dirt everywhere except an open pocket (columns 0..3, rows 0..1) the drill starts in.
func _terrain() -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	root.add_child(t)
	t.carve(Rect2i(0, 0, 4, 2))
	return t


func _drill(t: Terrain, pos: Vector2, facing: Vector2i) -> Drill:
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	d.terrain = t
	d.position = pos
	d.facing = facing
	root.add_child(d)
	return d


func _damaged(t: Terrain, cells: Array) -> Array:
	var hit := []
	for c in cells:
		if t._hp_at(c) < t.max_hp(c.y):
			hit.append(c)
	return hit


func _free(nodes: Array) -> void:
	for n in nodes:
		n.queue_free()


## Resting on row 2, x 24..48: the bottom edge straddles tiles (0, 2) and (1, 2).
func test_straddling_digs_one_tile() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(36, 52), Vector2i.DOWN)
	d._dig(0.01)
	var hit := _damaged(t, [Vector2i(0, 2), Vector2i(1, 2)])
	_check("straddling down: exactly one tile dug", hit.size() == 1)
	_check("straddling down: it is the tile under the edge centre", hit == [Vector2i(1, 2)])
	_free([d, t])


## x 36..60: the bottom edge sits on tile (1, 2) only.
func test_centred_digs_one_tile() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(48, 52), Vector2i.DOWN)
	d._dig(0.01)
	_check("centred down: exactly one tile dug",
		_damaged(t, [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]) == [Vector2i(1, 2)])
	_free([d, t])


## Against the right wall (column 4), y 24..48: the edge straddles rows 0 and 1.
func test_sideways_straddling_digs_one_tile() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(116, 36), Vector2i.RIGHT)
	d._dig(0.01)
	_check("straddling right: exactly one tile dug",
		_damaged(t, [Vector2i(4, 0), Vector2i(4, 1)]) == [Vector2i(4, 1)])
	_free([d, t])


## After the centre tile breaks, the drill moves on to the other tile it overlaps, so it can still
## dig its way down instead of getting stuck on a tile it isn't digging.
func test_straddling_still_advances() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(36, 52), Vector2i.DOWN)
	var start_y := d.position.y
	var only_one_at_a_time := true
	for i in 600:
		d._dig(0.05)
		var partly := 0
		for c in [Vector2i(0, 2), Vector2i(1, 2)]:
			var hp: float = t._hp_at(c)
			if hp > 0.0 and hp < t.max_hp(c.y):
				partly += 1
		if partly > 1:
			only_one_at_a_time = false
		d._move_axis(Vector2(0, 2))
		if d.position.y >= start_y + Terrain.TILE:
			break
	_check("straddling down: never works on two tiles at once", only_one_at_a_time)
	_check("straddling down: digs through and moves down a full tile", d.position.y >= start_y + Terrain.TILE)
	_free([d, t])


## Nothing blocking on the leading edge: nothing is dug.
func test_open_edge_digs_nothing() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(32, 32), Vector2i.LEFT)
	_check("open edge: no dig target", d.dig_target(Rect2(16, 20, 4, 24)) == null)
	_free([d, t])


## The run starts with the drill centred on a tile column, so digging down from spawn works on one
## tile and goes straight in without moving sideways first.
func test_run_spawn_faces_one_tile() -> void:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	root.add_child(t)
	var spawn: Vector2 = load("res://scripts/main.gd").SPAWN
	var d := _drill(t, spawn, Vector2i.DOWN)
	var bottom := Rect2(d.rect().position.x, d.rect().end.y, d.rect().size.x, d.dig_contact)
	var first := t.world_to_cell(bottom.position)
	var last := t.world_to_cell(bottom.end - Vector2(0.01, 0.01))
	_check("spawn: the drill's nose faces exactly one tile", first.x == last.x)
	var start_y := d.position.y
	for i in 600:
		d._dig(0.05)
		d._move_axis(Vector2(0, 2))
		if d.position.y >= start_y + Terrain.TILE:
			break
	_check("spawn: digs straight down without moving sideways", d.position.y >= start_y + Terrain.TILE)
	_free([d, t])
