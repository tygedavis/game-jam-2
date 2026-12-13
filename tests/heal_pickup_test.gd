extends SceneTree
## Headless tests for healing pickups: generation (between chests and gems in frequency), exposing
## and taking one, the drill's heal cap, and picking one up in a real run.
## Run: godot --headless --path . --script tests/heal_pickup_test.gd

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_generation()
	_test_frequency_between_chests_and_gems()
	_test_exposing_and_taking()
	_test_drill_heal()
	await _test_in_a_run()
	quit(1 if _failed else 0)


func _terrain(seed_value: int, chance := 0.01) -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
	t.chest_chance = 0.0
	t.heal_chance = chance
	root.add_child(t)
	t._seed = seed_value
	return t


func _heals(t: Terrain) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-2, 120):
		for x in range(-60, 60):
			if t.heal_at(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func _test_generation() -> void:
	var a := _terrain(1234)
	var b := _terrain(1234)
	var c := _terrain(999)
	var found := _heals(a)
	check("healing pickups are generated", not found.is_empty())
	check("same run seed, same pickups", found == _heals(b))
	check("another seed places them differently", found != _heals(c))
	check("never in the sky", found.all(func(cell: Vector2i) -> bool: return cell.y >= 0))
	check("heal_chance 0 means no pickups", _heals(_terrain(1234, 0.0)).is_empty())
	var crowded := _terrain(1234, 1.0)
	crowded.gem_chance = 0.05
	crowded.gem_defs = [GemDef.new()] as Array[GemDef]
	crowded.chest_chance = 0.05
	var overlap := false
	for cell in _heals(crowded):
		overlap = overlap or crowded.gem_at(cell) != null or crowded.chest_at(cell)
	check("never in a tile with a gem or a chest", not overlap)
	check("a full heal_chance still fills the other tiles", _heals(crowded).size() > 10000)
	for t in [a, b, c, crowded]:
		t.free()


## The scene's real numbers: more common than chests, rarer than gems.
func _test_frequency_between_chests_and_gems() -> void:
	var t := Terrain.new()
	check("heal_chance is between chest_chance and gem_chance",
		t.chest_chance < t.heal_chance and t.heal_chance < t.gem_chance)
	t.free()


func _test_exposing_and_taking() -> void:
	var t := _terrain(77, 1.0)
	var cell := Vector2i(2, 6)
	check("a buried pickup is not exposed", t.heal_at(cell) and not t.heal_exposed(cell))
	var box := Rect2(Vector2(cell) * Terrain.TILE + Vector2(4, 4), Vector2(24, 24))
	check("a buried pickup can't be touched", t.heal_touching(box) == null)
	t.damage(cell, 1.0e9)
	check("digging its dirt exposes it", t.heal_exposed(cell))
	check("an exposed pickup doesn't block the drill", not t.is_blocked(cell))
	check("touching an exposed pickup finds it", t.heal_touching(box) == cell)
	t.take_heal(cell)
	check("a taken pickup can't be taken again", not t.heal_exposed(cell) and t.heal_touching(box) == null)
	t.free()


func _test_drill_heal() -> void:
	var d := Drill.new()
	d.max_hp = 100.0
	d.hp = 50.0
	check("heal restores HP", is_equal_approx(d.heal(25.0), 25.0) and is_equal_approx(d.hp, 75.0))
	check("heal never goes over max HP", is_equal_approx(d.heal(40.0), 25.0) and is_equal_approx(d.hp, 100.0))
	d.hp = 0.0
	check("a dead drill isn't healed", d.heal(25.0) == 0.0 and d.hp == 0.0)
	d.free()


func _test_in_a_run() -> void:
	paused = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var t: Terrain = main.terrain
	check("run: healing pickups spawn with nothing bought at the shop", t.heal_chance > 0.0)
	t.gem_chance = 0.0
	t.chest_chance = 0.0
	t.heal_chance = 1.0 # every tile holds a healing pickup
	t.carve(Rect2i(0, 5, 1, 3))
	var cell := Vector2i(0, 6)
	main.drill.set_physics_process(false)
	main.drill.hp = main.drill.max_hp
	main.drill.position = (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
	await process_frame
	check("run: at full HP the pickup is left for later", t.heal_exposed(cell))
	main.drill.hp = 40.0
	await process_frame
	check("run: touching a dug-out pickup heals by heal_amount", is_equal_approx(main.drill.hp, 40.0 + main.heal_amount))
	check("run: the pickup is used up", not t.heal_exposed(cell))
	var hp_after: float = main.drill.hp
	await process_frame
	check("run: the same pickup doesn't heal twice", is_equal_approx(main.drill.hp, hp_after))
	main.free()
