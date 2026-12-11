extends SceneTree
## Headless tests for the flamethrower's upgrade paths, Dragon and Volcano (issue #112).
## Run: godot --headless --path . --script tests/flamethrower_paths_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")

var _failed := false


class FakeEnemy:
	extends Node2D
	var box := Rect2()
	var taken := 0.0
	var burn_dps := 0.0
	var burn_time := 0.0

	func rect() -> Rect2:
		return box

	func take_damage(amount: float) -> void:
		taken += amount

	func apply_burn(dps: float, seconds: float) -> void:
		burn_dps = dps
		burn_time = seconds


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_paths_exist()
	_test_dragon()
	_test_ignite()
	_test_enemy_burn()
	_test_volcano()
	_test_volcano_straight_down_barrier()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/flamethrower.tres")


func _path(path_name: String) -> UpgradePath:
	for p in _def().upgrade_paths:
		if p.display_name == path_name:
			return p
	return null


func _pool_entry(path: UpgradePath, entry_name: String) -> WeaponUpgrade:
	for u in path.pool:
		if u.display_name == entry_name:
			return u
	return null


func _flame(w: Weapon) -> FlamethrowerBehavior:
	return w.behavior as FlamethrowerBehavior


func _terrain() -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
	t.upgrade_chance = 0.0
	root.add_child(t)
	return t


func _drill(t: Terrain, pos: Vector2) -> Drill:
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	d.terrain = t
	d.position = pos
	root.add_child(d)
	d.set_physics_process(false)
	return d


func _test_paths_exist() -> void:
	var paths := _def().upgrade_paths
	check("flamethrower has two paths", paths.size() == 2)
	check("they are Dragon and Volcano", _path("Path of the Dragon") != null and _path("Path of the Volcano") != null)
	var offer := Weapon.create(_def()).next_offer(RandomNumberGenerator.new(), 1)
	check("first offer is the choice between them", offer.size() == 2)
	check("Dragon pool: range, damage, ignite", _path("Path of the Dragon").pool.size() == 3)
	check("Volcano pool: wider cone", _path("Path of the Volcano").pool.size() == 1)
	var caps_ok := true
	for p in paths:
		for u in p.pool:
			if u.display_name != "Ignite":
				caps_ok = caps_ok and u.max_stacks == 3
	check("stackable upgrades cap at 3", caps_ok and _pool_entry(_path("Path of the Dragon"), "Ignite").max_stacks == 1)


func _test_dragon() -> void:
	var w := Weapon.create(_def())
	var dragon := _path("Path of the Dragon")
	w.apply(dragon)
	check("Dragon entering: +5% enemy damage", is_equal_approx(_flame(w).enemy_damage_per_second, 30.0 * 1.05))
	check("Dragon does not burn dirt", not _flame(w).burns_dirt)
	var range_up := _pool_entry(dragon, "Longer Flame")
	var hotter := _pool_entry(dragon, "Hotter Flame")
	for i in 3:
		w.apply(range_up)
		w.apply(hotter)
	check("range stacks to +30%, cone angle unchanged", is_equal_approx(_flame(w).range_px, 96.0 * 1.3) \
		and is_equal_approx(_flame(w).cone_half_angle_degrees, 25.0))
	check("damage stacks add to the entering bonus (+20%)", is_equal_approx(_flame(w).enemy_damage_per_second, 30.0 * 1.2))
	check("a 4th stack is refused", not w.apply(range_up) and not w.apply(hotter))


func _test_ignite() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 208))
	var enemy := FakeEnemy.new()
	enemy.box = Rect2(Vector2(60, 200), Vector2(16, 16))
	enemy.add_to_group("enemies")
	root.add_child(enemy)
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Dragon"))
	w.update(d, 0.1, true, Vector2.RIGHT)
	check("no burn before Ignite", enemy.burn_time == 0.0)
	w.apply(_pool_entry(_path("Path of the Dragon"), "Ignite"))
	check("Ignite turns burning on", _flame(w).ignites)
	w.update(d, 0.1, true, Vector2.RIGHT)
	check("the flame sets enemies it touches on fire", enemy.burn_dps > 0.0 and enemy.burn_time > 0.0)
	enemy.free()
	d.free()
	t.free()


func _test_enemy_burn() -> void:
	var t := Terrain.new()
	t.profile = load("res://data/terrain_profile.tres")
	root.add_child(t)
	t.carve(Rect2i(-12, 4, 25, 8))
	var d := _drill(t, Vector2(-300, 8 * 32 + 16))
	var e: Enemy = ENEMY_SCENE.instantiate()
	e.setup(load("res://data/enemies/burrower.tres"), t, d)
	e.position = Vector2(100, 8 * 32 + 16)
	root.add_child(e)
	e.set_physics_process(false)
	e.apply_burn(4.0, 1.0)
	check("a burning enemy reports it", e.is_burning())
	var hp := e.hp
	e._physics_process(0.5)
	check("burn deals damage over time", is_equal_approx(e.hp, hp - 2.0))
	e.apply_burn(1.0, 0.2)
	check("a weaker, shorter burn doesn't weaken it", e.is_burning())
	e._physics_process(1.0)
	check("burn damage stops at its duration", is_equal_approx(e.hp, hp - 4.0) and not e.is_burning())
	e._physics_process(1.0)
	check("no more damage after the burn ends", is_equal_approx(e.hp, hp - 4.0))
	e.apply_burn(1000.0, 1.0)
	e._physics_process(0.1)
	check("a burn can kill", e.is_dying())
	e.free()
	d.free()
	t.free()


func _test_volcano() -> void:
	var w := Weapon.create(_def())
	var volcano := _path("Path of the Volcano")
	w.apply(volcano)
	check("Volcano entering: the flame burns dirt", _flame(w).burns_dirt)
	check("Volcano entering: enemy damage -25%", is_equal_approx(_flame(w).enemy_damage_per_second, 30.0 * 0.75))
	var cone := _pool_entry(volcano, "Wider Flame")
	for i in 3:
		w.apply(cone)
	check("cone widens 5% per stack (3 stacks)", is_equal_approx(_flame(w).cone_half_angle_degrees, 25.0 * 1.15))
	check("with Volcano's pool capped, only switching to Dragon is offered", not w.is_maxed() \
		and w.next_offer(RandomNumberGenerator.new(), 1) == [_path("Path of the Dragon")])
	w.apply(_path("Path of the Dragon"))
	check("switching to Dragon starts over: no dirt burning, Dragon's +5% only, base cone", not _flame(w).burns_dirt \
		and is_equal_approx(_flame(w).enemy_damage_per_second, 30.0 * 1.05) and is_equal_approx(_flame(w).cone_half_angle_degrees, 25.0))
	w.apply(volcano)
	check("switching back to Volcano starts it at level 1 again", w.stacks_of(cone) == 0 and is_equal_approx(_flame(w).cone_half_angle_degrees, 25.0) \
		and _flame(w).burns_dirt)

	var t := _terrain()
	var d := _drill(t, Vector2(16, 208))
	var plain := Weapon.create(_def())
	plain.update(d, 1.0, true, Vector2.RIGHT)
	check("base flame leaves dirt alone", is_equal_approx(t._hp_at(Vector2i(1, 6)), t.max_hp(6)))
	w.update(d, 1.0, true, Vector2.RIGHT)
	check("Volcano flame damages dirt", t._hp_at(Vector2i(1, 6)) < t.max_hp(6))
	d.free()
	t.free()


func _test_volcano_straight_down_barrier() -> void:
	var t := _terrain()
	for y in range(30, 40): # open air down to the barrier in column 0
		t.damage(Vector2i(0, y), 1.0e9)
	var d := _drill(t, Vector2(16, 1200)) # exactly over column 0's centre: a zero-width line down
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Volcano"))
	(w.behavior as FlamethrowerBehavior).range_px = 200.0
	(w.behavior as FlamethrowerBehavior).dirt_damage_per_second = 1.0e9
	check("control: dirt below the barrier exists", t.is_dirt(Vector2i(0, 41)))
	w.update(d, 1.0, true, Vector2.DOWN)
	check("a straight-down Volcano flame doesn't reach past the barrier", t.is_dirt(Vector2i(0, 41)) \
		and is_equal_approx(t._hp_at(Vector2i(0, 41)), t.max_hp(41)))
	d.free()
	t.free()


func _test_no_leaks() -> void:
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Volcano"))
	w.apply(_pool_entry(_path("Path of the Volcano"), "Wider Flame"))
	var base := _def().behavior as FlamethrowerBehavior
	check("flamethrower.tres is untouched", not base.burns_dirt and not base.ignites \
		and is_equal_approx(base.enemy_damage_per_second, 30.0) and is_equal_approx(base.cone_half_angle_degrees, 25.0))
	var next_run := Weapon.create(_def())
	check("next run's flamethrower starts plain", next_run.path == null and not _flame(next_run).burns_dirt)
