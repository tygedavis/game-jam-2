extends SceneTree
## Headless tests: a broken gem's shards burst out of its tile, circle the drill, spiral into it,
## and the gem counts only once they are absorbed.
## Run: godot --headless --path . --script tests/gem_shards_test.gd

var _failed := false


func _init() -> void:
	await process_frame
	test_burst_then_orbit()
	test_orbit_follows_target()
	test_no_shards_finishes_at_once()
	test_terrain_emits_gem_broken()
	await test_main_spawns_shards_per_gem()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func _def(count := 3) -> GemDef:
	var def := GemDef.new()
	for i in count:
		def.shards.append(PlaceholderTexture2D.new())
	return def


func _spawn(def: GemDef, at: Vector2, follow: Node2D) -> GemShards:
	var shards := GemShards.new()
	root.add_child(shards)
	shards.setup(def, at, follow)
	return shards


func test_burst_then_orbit() -> void:
	var drill := Node2D.new()
	root.add_child(drill)
	drill.global_position = Vector2(200, 100)
	var gem_at := Vector2(16, 16)
	var shards := _spawn(_def(), gem_at, drill)
	var hits := [0]
	shards.absorbed.connect(func(_d: GemDef) -> void: hits[0] += 1)
	_check("3 shards start at the gem", shards.shard_position(0).is_equal_approx(gem_at))
	shards.advance(shards.burst_time)
	var spread := true
	for i in 3:
		spread = spread and is_equal_approx(shards.shard_position(i).distance_to(gem_at), shards.burst_distance)
	_check("after the burst, shards are burst_distance from the gem", spread)
	shards.advance(shards.settle_time + 0.05)
	var circling := true
	for i in 3:
		circling = circling and is_equal_approx(shards.shard_position(i).distance_to(drill.global_position), shards.orbit_radius)
	_check("after settling, shards circle the drill at orbit_radius", circling)
	_check("not absorbed mid-orbit", hits[0] == 0 and not shards.is_queued_for_deletion())
	shards.advance(shards.orbit_time - shards.settle_time - 0.05 + shards.absorb_time * 0.5)
	var inside := true
	for i in 3:
		inside = inside and shards.shard_position(i).distance_to(drill.global_position) < shards.orbit_radius - 1.0
	_check("spiralling in: shards are inside the circle", inside)
	_check("not absorbed while spiralling", hits[0] == 0)
	shards.advance(shards.absorb_time * 0.5 - 0.001)
	_check("shards reach the drill", shards.shard_position(0).distance_to(drill.global_position) < 0.5)
	shards.advance(0.01)
	_check("absorbed once after burst + orbit + absorb", hits[0] == 1)
	_check("frees itself when absorbed", shards.is_queued_for_deletion())
	shards.advance(1.0)
	_check("absorbed does not fire twice", hits[0] == 1)
	drill.free()


func test_orbit_follows_target() -> void:
	var drill := Node2D.new()
	root.add_child(drill)
	var shards := _spawn(_def(), Vector2.ZERO, drill)
	shards.advance(shards.burst_time + shards.settle_time + 0.1)
	drill.global_position = Vector2(500, -300)
	shards.advance(0.01)
	_check("shards follow the drill as it moves",
		is_equal_approx(shards.shard_position(0).distance_to(drill.global_position), shards.orbit_radius))
	shards.free()
	drill.free()


func test_no_shards_finishes_at_once() -> void:
	var shards := _spawn(_def(0), Vector2.ZERO, null)
	var hits := [0]
	shards.absorbed.connect(func(_d: GemDef) -> void: hits[0] += 1)
	shards.advance(0.0)
	_check("a gem without shard art is absorbed straight away", hits[0] == 1)


func test_terrain_emits_gem_broken() -> void:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	var def := GemDef.new()
	def.durability = 5.0
	t.gem_defs = [def]
	t.gem_chance = 1.0
	var got := []
	t.gem_broken.connect(func(d: GemDef, at: Vector2) -> void: got.append([d, at]))
	var cell := Vector2i(2, 3)
	t.damage(cell, 1.0e9, true) # dirt
	t.damage(cell, 1.0, true) # gem, not broken yet
	_check("no gem_broken before the gem breaks", got.is_empty())
	t.damage(cell, 10.0, true)
	_check("gem_broken fires once with the def", got.size() == 1 and got[0][0] == def)
	_check("gem_broken is at the tile centre", got.size() == 1 and got[0][1] == Vector2(2.5, 3.5) * Terrain.TILE)
	t.free()


func _shard_effects(main: Node) -> Array[GemShards]:
	var found: Array[GemShards] = []
	for child in main.get_children():
		if child is GemShards and not child.is_queued_for_deletion():
			found.append(child)
	return found


func test_main_spawns_shards_per_gem() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var def: GemDef = main.terrain.gem_defs[0]
	def.value = 7
	var value_before: int = main._gem_value
	main.terrain.gem_broken.emit(def, Vector2(64, 64))
	main.terrain.gem_broken.emit(def, Vector2(96, 64))
	var effects := _shard_effects(main)
	_check("main spawns a shard effect for each broken gem", effects.size() == 2)
	_check("a broken gem is not counted yet", main._gems.is_empty() and main._gem_value == value_before)
	for e in effects:
		e.advance(e.total_time() + 0.01)
	_check("two overlapping gems each count once when absorbed", main._gems.get(def.display_name, 0) == 2)
	_check("absorbed gems add their value", main._gem_value == value_before + 14)
	main.terrain.gem_broken.emit(def, Vector2(64, 64))
	main._ended = true # the run ends while this gem's shards are still circling
	for e in _shard_effects(main):
		e.advance(e.total_time() + 0.01)
	_check("a gem still absorbing when the run ends does not count", main._gems.get(def.display_name, 0) == 2)
	main.queue_free()
	await process_frame
