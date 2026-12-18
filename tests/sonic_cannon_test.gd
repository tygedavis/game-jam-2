extends SceneTree
## Headless tests for the sonic cannon secondary (issue #110).
## Run: godot --headless --path . --script tests/sonic_cannon_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")

var _failed := false


class FakeEnemy:
	extends Node2D
	var box := Rect2()
	var taken := 0.0
	var impulse := Vector2.ZERO

	func rect() -> Rect2:
		return box

	func take_damage(amount: float) -> void:
		taken += amount

	func knock_back(push: Vector2) -> void:
		impulse += push


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_def()
	_test_pulse()
	_test_world_untouched()
	_test_real_knockback()
	quit(1 if _failed else 0)


func _terrain(profile: TerrainProfile = TerrainProfile.new()) -> Terrain:
	var t := Terrain.new()
	t.profile = profile
	t.gem_chance = 0.0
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


func _fake(center: Vector2) -> FakeEnemy:
	var e := FakeEnemy.new()
	e.box = Rect2(center - Vector2(8, 8), Vector2(16, 16))
	e.add_to_group("enemies")
	root.add_child(e)
	return e


func _clear() -> void:
	for n in root.get_children():
		if n is FakeEnemy or n is Enemy or n is SonicPulse or n is Drill or n is Terrain:
			n.free()


func _test_def() -> void:
	var d: WeaponDef = load("res://data/weapons/sonic_cannon.tres")
	check("sonic cannon loads and is a secondary", d != null and d.slot == WeaponDef.SLOT_SECONDARY)
	check("sonic cannon starts as a cooldown pulse with its behavior", \
		d.limiter is PulseAuraLimiter and not (d.limiter as PulseAuraLimiter).aura and d.behavior is SonicCannonBehavior)
	var ids := WeaponCatalog.all().map(func(w: WeaponDef) -> String: return w.id())
	check("catalog contains sonic_cannon", ids.has("sonic_cannon"))


func _test_pulse() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(16, 208))
	var right := _fake(d.position + Vector2(50, 0))
	var up_left := _fake(d.position + Vector2(-30, -30))
	var outside := _fake(d.position + Vector2(200, 0))
	var w := Weapon.create(load("res://data/weapons/sonic_cannon.tres"))
	w.update(d, 0.016, true, Vector2.DOWN)
	check("enemy inside the radius is pushed directly away", right.impulse.normalized().is_equal_approx(Vector2.RIGHT))
	check("push direction follows each enemy's side", up_left.impulse.normalized().is_equal_approx(Vector2(-1, -1).normalized()))
	check("push ignores the aim", right.impulse.x > 0.0)
	check("enemy outside the radius is untouched", outside.impulse == Vector2.ZERO)
	check("no damage is dealt", right.taken == 0.0 and up_left.taken == 0.0)
	check("firing shows a pulse", root.get_children().any(func(n: Node) -> bool: return n is SonicPulse))
	var before := right.impulse
	w.update(d, 0.016, true, Vector2.DOWN)
	check("cooldown stops a second pulse right away", right.impulse == before)
	_clear()


func _test_world_untouched() -> void:
	var t := _terrain()
	t.gem_chance = 1.0
	t.gem_defs = [GemDef.new()] as Array[GemDef]
	var d := _drill(t, Vector2(16, 1240))
	var wall := t.barrier_fraction(1)
	var cells := [Vector2i(1, 38), Vector2i(0, 37), Vector2i(-1, 38)]
	var dirt_before := cells.map(func(c: Vector2i) -> float: return t._hp_at(c))
	Weapon.create(load("res://data/weapons/sonic_cannon.tres")).update(d, 0.016, true, Vector2.DOWN)
	check("dirt and gems are untouched", cells.map(func(c: Vector2i) -> float: return t._hp_at(c)) == dirt_before)
	check("barrier is untouched", is_equal_approx(t.barrier_fraction(1), wall))
	_clear()


func _test_real_knockback() -> void:
	var t := _terrain(load("res://data/terrain_profile.tres"))
	t.carve(Rect2i(-12, 4, 25, 8)) # open pocket: rows 4-11, columns -12..12
	var row_y := 8 * 32 + 16
	var d := _drill(t, Vector2(-100, row_y))
	var e: Enemy = ENEMY_SCENE.instantiate()
	e.setup(load("res://data/enemies/burrower.tres"), t, d)
	e.position = Vector2(-40, row_y)
	root.add_child(e)
	e.set_physics_process(false)
	var sonic := SonicCannonBehavior.new()
	sonic.fire(d, null, Vector2.RIGHT, 0.016)
	check("a real enemy in range gets knocked back", e.is_knocked_back())
	var start_x := e.position.x
	for i in 10:
		e._physics_process(1.0 / 60.0)
	check("the enemy slides away from the drill", e.position.x > start_x + 10.0)
	for i in 120:
		e._physics_process(1.0 / 60.0)
	check("the knockback dies away", not e.is_knocked_back())
	_clear()

	# Against dirt: the pocket's right wall is column 13 (x 416). A push into it must not dig it.
	t = _terrain(load("res://data/terrain_profile.tres"))
	t.carve(Rect2i(-12, 4, 25, 8))
	d = _drill(t, Vector2(330, row_y))
	e = ENEMY_SCENE.instantiate()
	e.setup(load("res://data/enemies/burrower.tres"), t, d)
	e.position = Vector2(390, row_y)
	root.add_child(e)
	e.set_physics_process(false)
	var wall_cell := Vector2i(13, 8)
	check("control: the pocket wall is dirt", t.is_dirt(wall_cell))
	sonic.fire(d, null, Vector2.RIGHT, 0.016)
	for i in 60:
		e._physics_process(1.0 / 60.0)
	check("a pushed enemy stops at dirt", e.rect().end.x <= 13 * 32 + 0.01)
	check("a pushed enemy does not dig", t.is_dirt(wall_cell) and is_equal_approx(t._hp_at(wall_cell), t.max_hp(wall_cell.y)))
	_clear()
