extends SceneTree
## Headless tests for the bomb secondary (issue #56).
## Run: godot --headless --path . --script tests/bomb_test.gd

var _failed := false
var _gems := 0
var _items := 0


class FakeEnemy:
	extends Node2D
	var box := Rect2()
	var taken := 0.0

	func rect() -> Rect2:
		return box

	func take_damage(amount: float) -> void:
		taken += amount


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_def()
	_test_drop_and_fuse()
	_test_dirt()
	_test_enemies_and_player()
	_test_gems_and_items_not_collected()
	_test_barrier()
	await _test_cleanup()
	quit(1 if _failed else 0)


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
	return d


## A bomb in the tree at `at`, strong enough to break any dirt tile.
func _bomb(t: Terrain, at: Vector2, radius := 56.0) -> Bomb:
	var tuning := BombBehavior.new()
	tuning.radius_px = radius
	tuning.dirt_damage = 1.0e6
	var b := Bomb.new()
	b.setup(t, at, tuning)
	root.add_child(b)
	return b


func _bombs() -> Array[Node]:
	return root.get_children().filter(func(n: Node) -> bool: return n is Bomb)


func _test_def() -> void:
	var d: WeaponDef = load("res://data/weapons/bomb.tres")
	check("bomb loads and is a secondary", d != null and d.slot == WeaponDef.SLOT_SECONDARY)
	check("bomb uses a cooldown and a bomb behavior", d.limiter is CooldownLimiter and d.behavior is BombBehavior)
	check("bomb does not scale with the drill", not d.scales_with_drill_stats)
	var ids := WeaponCatalog.all().map(func(w: WeaponDef) -> String: return w.id())
	check("catalog contains bomb", ids.has("bomb"))


func _test_drop_and_fuse() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 208))
	var w := Weapon.create(load("res://data/weapons/bomb.tres"))
	var before := _bombs().size()
	w.update(d, 0.016, true, Vector2.RIGHT)
	var dropped := _bombs()
	check("firing drops one bomb", dropped.size() == before + 1)
	var bomb: Bomb = dropped[-1]
	check("bomb lands at the drill", bomb.position == d.position)
	check("bomb does not explode on drop", not bomb.exploded and t.is_dirt(Vector2i(1, 6)))
	w.update(d, 0.016, true, Vector2.RIGHT)
	check("cooldown stops a second bomb right away", _bombs().size() == before + 1)
	bomb._physics_process(1.0)
	check("bomb waits out its fuse", not bomb.exploded)
	bomb._physics_process(0.6)
	check("bomb explodes when the fuse runs out", bomb.exploded)
	bomb.queue_free()
	d.queue_free()


func _test_dirt() -> void:
	var t := _terrain()
	var b := _bomb(t, Vector2(16, 208))
	b.explode()
	check("blast clears dirt under the bomb", not t.is_dirt(Vector2i(0, 6)))
	check("blast clears dirt in the radius", not t.is_dirt(Vector2i(1, 6)) and not t.is_dirt(Vector2i(1, 7)) and not t.is_dirt(Vector2i(0, 5)))
	check("dirt outside the radius is untouched", t.is_dirt(Vector2i(2, 6)) and t.is_dirt(Vector2i(0, 8)) and t.is_dirt(Vector2i(2, 8)))
	var weak := _terrain()
	var tuning := BombBehavior.new()
	tuning.dirt_damage = 1.0
	var soft := Bomb.new()
	soft.setup(weak, Vector2(16, 208), tuning)
	root.add_child(soft)
	soft.explode()
	check("dirt damage is the bomb's own fixed value", weak.is_dirt(Vector2i(1, 6)))
	b.queue_free()
	soft.queue_free()


func _test_enemies_and_player() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 208))
	var hp_before := d.hp
	var inside := FakeEnemy.new()
	inside.box = Rect2(Vector2(50, 200), Vector2(16, 16))
	var outside := FakeEnemy.new()
	outside.box = Rect2(Vector2(200, 200), Vector2(16, 16))
	for e in [inside, outside]:
		e.add_to_group("enemies")
		root.add_child(e)
	var b := _bomb(t, d.position)
	b.explode()
	check("blast damages an enemy in the radius", is_equal_approx(inside.taken, BombBehavior.new().enemy_damage))
	check("blast ignores an enemy outside the radius", outside.taken == 0.0)
	check("blast never hurts the player", d.hp == hp_before)
	b.explode()
	check("a bomb only explodes once", is_equal_approx(inside.taken, BombBehavior.new().enemy_damage))
	for n in [inside, outside, b, d]:
		n.queue_free()


func _test_gems_and_items_not_collected() -> void:
	var t := _terrain()
	t.gem_chance = 1.0
	t.gem_defs = [GemDef.new()] as Array[GemDef]
	t.gem_broken.connect(func(_def: GemDef, _at: Vector2) -> void: _gems += 1)
	_bomb(t, Vector2(16, 208)).explode()
	var cell := Vector2i(1, 6)
	check("blast breaks the dirt over a gem", not t.is_dirt(cell) and t.gem_exposed(cell))
	_bomb(t, Vector2(16, 208)).explode()
	check("blast never damages or collects an exposed gem", _gems == 0 and is_equal_approx(t.gem_fraction(cell), 1.0))

	var t2 := _terrain()
	t2.upgrade_chance = 1.0
	t2.upgrade_defs = [UpgradeItemDef.new()] as Array[UpgradeItemDef]
	t2.upgrade_collected.connect(func(_def: UpgradeItemDef) -> void: _items += 1)
	_bomb(t2, Vector2(16, 208)).explode()
	check("blast leaves dirt holding an upgrade item alone", t2.is_dirt(Vector2i(1, 6)) and _items == 0)


func _test_barrier() -> void:
	var t := _terrain()
	for y in range(30, 39): # open air above the barrier; row 39 is dirt above it, rows 41+ below it
		for x in range(-3, 4):
			t.damage(Vector2i(x, y), 1.0e9)
	check("control: dirt above and below the barrier exists", t.is_dirt(Vector2i(0, 39)) and t.is_dirt(Vector2i(0, 41)))
	var wall_hp := t.barrier_fraction(1)
	_bomb(t, Vector2(16, 1240), 100.0).explode()
	check("blast clears dirt on its side of the barrier", not t.is_dirt(Vector2i(0, 39)))
	check("barrier is still alive after the blast", t.barrier_alive(1))
	check("barrier health is unchanged", is_equal_approx(t.barrier_fraction(1), wall_hp))
	check("dirt past an unbroken barrier is untouched", t.is_dirt(Vector2i(0, 41)))


func _test_cleanup() -> void:
	var t := _terrain()
	var b := _bomb(t, Vector2(16, 208))
	b.explode()
	for i in 30:
		await physics_frame
	check("bomb is removed after its blast", not is_instance_valid(b))
