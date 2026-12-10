extends SceneTree
## Headless tests for the chain lightning secondary (issue #57).
## Run: godot --headless --path . --script tests/chain_lightning_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")

var _failed := false


class FakeEnemy:
	extends Node2D
	var box := Rect2()
	var taken := 0.0
	var slowed := 0.0
	var slow_time := 0.0
	var dying := false

	func rect() -> Rect2:
		return box

	func take_damage(amount: float) -> void:
		taken += amount

	func apply_slow(factor: float, seconds: float) -> void:
		slowed = factor
		slow_time = seconds

	func is_dying() -> bool:
		return dying


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_def()
	_test_first_target()
	_test_chain()
	_test_fire_damage_slow_and_walls()
	_test_nothing_hit()
	await _test_enemy_slow()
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
	d.set_physics_process(false)
	return d


## A 16 px fake enemy centred at `center`, in the "enemies" group.
func _enemy(center: Vector2) -> FakeEnemy:
	var e := FakeEnemy.new()
	e.box = Rect2(center - Vector2(8, 8), Vector2(16, 16))
	e.add_to_group("enemies")
	root.add_child(e)
	return e


func _clear() -> void:
	for n in get_nodes_in_group("enemies"):
		n.free()
	for n in root.get_children():
		if n is LightningBolt or n is Drill or n is Terrain:
			n.free()


func _test_def() -> void:
	var d: WeaponDef = load("res://data/weapons/chain_lightning.tres")
	check("chain lightning loads and is a secondary", d != null and d.slot == WeaponDef.SLOT_SECONDARY)
	check("chain lightning uses a cooldown and its behavior", d.limiter is CooldownLimiter and d.behavior is ChainLightningBehavior)
	var ids := WeaponCatalog.all().map(func(w: WeaponDef) -> String: return w.id())
	check("catalog contains chain_lightning", ids.has("chain_lightning"))
	var b := d.behavior as ChainLightningBehavior
	check("chain range is short (about 20 px)", b.chain_range_px > 0.0 and b.chain_range_px <= 32.0)
	check("slow is half speed", is_equal_approx(b.slow_factor, 0.5))


func _test_first_target() -> void:
	var b := ChainLightningBehavior.new()
	b.max_chains = 0
	var near := _enemy(Vector2(60, 0))
	var far := _enemy(Vector2(120, 0))
	var off_line := _enemy(Vector2(40, 60))
	var behind := _enemy(Vector2(-60, 0))
	var hits := b.targets(Vector2.ZERO, Vector2.RIGHT, get_nodes_in_group("enemies"))
	check("bolt hits the nearest enemy on its path first", hits.size() == 1 and hits[0] == near)
	check("bolt ignores enemies off its line and behind the drill", not hits.has(off_line) and not hits.has(behind))
	near.dying = true
	hits = b.targets(Vector2.ZERO, Vector2.RIGHT, get_nodes_in_group("enemies"))
	check("bolt skips a dying enemy", hits.size() == 1 and hits[0] == far)
	var out_of_range := b.targets(Vector2.ZERO, Vector2.LEFT * 1.0, [_enemy(Vector2(-400, 0))])
	check("bolt does not reach past its range", out_of_range.is_empty())
	_clear()


func _test_chain() -> void:
	var b := ChainLightningBehavior.new()
	b.chain_range_px = 20.0
	b.max_chains = 3
	# 16 px boxes: a 30 px centre spacing leaves a 14 px gap (in chain range), 50 px leaves 34 px (out).
	var a := _enemy(Vector2(60, 0))
	var c := _enemy(Vector2(60, 30))
	var e := _enemy(Vector2(60, 60))
	var far := _enemy(Vector2(60, 110))
	var hits := b.targets(Vector2.ZERO, Vector2.RIGHT, get_nodes_in_group("enemies"))
	check("chains in order to enemies within range", hits == [a, c, e])
	check("does not chain past the chain range", not hits.has(far))
	var unique := {}
	for h in hits:
		unique[h] = true
	check("no enemy is hit twice in one chain", unique.size() == hits.size())
	# Two neighbours in range: only the closest is picked, then the chain continues from there.
	var side := _enemy(Vector2(78, 0)) # 2 px gap from a, closer than c
	hits = b.targets(Vector2.ZERO, Vector2.RIGHT, get_nodes_in_group("enemies"))
	check("chains to one target at a time, the closest first", hits.size() >= 2 and hits[1] == side)
	b.max_chains = 1
	hits = b.targets(Vector2.ZERO, Vector2.RIGHT, get_nodes_in_group("enemies"))
	check("max_chains caps the jumps", hits.size() == 2)
	_clear()


func _test_fire_damage_slow_and_walls() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 208)) # underground: solid dirt all around
	var target := _enemy(Vector2(16 + 96, 208))
	var w := Weapon.create(load("res://data/weapons/chain_lightning.tres"))
	var tuning := w.def.behavior as ChainLightningBehavior
	var dirt_before := t.is_dirt(Vector2i(2, 6))
	w.update(d, 0.016, true, Vector2.RIGHT)
	check("bolt passes through dirt and hits the enemy", is_equal_approx(target.taken, tuning.enemy_damage))
	check("hit enemy is slowed to half speed", is_equal_approx(target.slowed, 0.5) and target.slow_time > 0.0)
	check("bolt does not touch dirt", t.is_dirt(Vector2i(2, 6)) == dirt_before and dirt_before)
	check("firing draws a bolt", root.get_children().any(func(n: Node) -> bool: return n is LightningBolt))
	w.update(d, 0.016, true, Vector2.RIGHT)
	check("cooldown stops a second bolt right away", is_equal_approx(target.taken, tuning.enemy_damage))
	_clear()

	# Through an unbroken barrier: the barrier between layers 0 and 1 sits at y ~ 1280.
	t = _terrain()
	d = _drill(t, Vector2(16, 1240))
	var below := _enemy(Vector2(16, 1240 + 120))
	var wall_hp := t.barrier_fraction(1)
	Weapon.create(load("res://data/weapons/chain_lightning.tres")).update(d, 0.016, true, Vector2.DOWN)
	check("bolt passes through an unbroken barrier", below.taken > 0.0)
	check("bolt does not damage the barrier", is_equal_approx(t.barrier_fraction(1), wall_hp))
	_clear()


func _test_nothing_hit() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 208))
	var aside := _enemy(Vector2(16, 208 + 100))
	Weapon.create(load("res://data/weapons/chain_lightning.tres")).update(d, 0.016, true, Vector2.RIGHT)
	check("a miss does nothing to enemies", aside.taken == 0.0 and aside.slowed == 0.0)
	_clear()


func _test_enemy_slow() -> void:
	var t := Terrain.new()
	t.profile = load("res://data/terrain_profile.tres")
	root.add_child(t)
	t.carve(Rect2i(-12, 4, 25, 8))
	var d := _drill(t, Vector2(-300, 8 * 32 + 16))
	var e: Enemy = ENEMY_SCENE.instantiate()
	e.setup(load("res://data/enemies/burrower.tres"), t, d)
	e.position = Vector2(100, 8 * 32 + 16)
	root.add_child(e)
	check("an enemy starts at full speed", is_equal_approx(e.speed_multiplier(), 1.0))
	e.apply_slow(0.5, 1.0)
	check("apply_slow sets the multiplier", is_equal_approx(e.speed_multiplier(), 0.5))
	e.apply_slow(0.8, 0.2)
	check("a weaker slow does not override a stronger one", is_equal_approx(e.speed_multiplier(), 0.5))
	var start_x := e.position.x
	e._physics_process(0.1)
	var slowed_step := start_x - e.position.x
	check("a slowed enemy moves at half speed", is_equal_approx(slowed_step, e.def.speed * 0.5 * 0.1))
	e._physics_process(1.0) # runs the slow out
	start_x = e.position.x
	e._physics_process(0.1)
	check("the slow wears off", is_equal_approx(start_x - e.position.x, e.def.speed * 0.1))
	e.free()
	d.free()
	t.free()
