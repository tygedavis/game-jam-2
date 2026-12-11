extends SceneTree
## Headless tests for the turret secondary (issue #111).
## Run: godot --headless --path . --script tests/turret_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const ROW_Y := 8 * 32 + 16

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_def()
	_test_deploy()
	await _test_targets_nearest_and_distracts()
	_test_lifetime_and_damage()
	await _test_expiry_returns_enemies()
	_test_barrier_untouched()
	quit(1 if _failed else 0)


## An open underground pocket: rows 4-11, columns -12..12.
func _terrain() -> Terrain:
	var t := Terrain.new()
	t.profile = load("res://data/terrain_profile.tres")
	t.gem_chance = 0.0
	t.upgrade_chance = 0.0
	root.add_child(t)
	t.carve(Rect2i(-12, 4, 25, 8))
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


func _enemy(t: Terrain, d: Drill, at: Vector2) -> Enemy:
	var e: Enemy = ENEMY_SCENE.instantiate()
	e.setup(load("res://data/enemies/burrower.tres"), t, d)
	e.position = at
	root.add_child(e)
	return e


func _turret(t: Terrain, at: Vector2, lifetime := 10.0) -> Turret:
	var tuning := TurretBehavior.new()
	tuning.lifetime = lifetime
	var gun: WeaponDef = load("res://data/weapons/basic_gun.tres")
	var turret := Turret.new()
	turret.setup(t, at, tuning, 600.0, gun.damage, 0.4)
	root.add_child(turret)
	return turret


func _clear() -> void:
	for n in root.get_children():
		if n is Enemy or n is Turret or n is Projectile or n is Drill or n is Terrain:
			n.free()


func _test_def() -> void:
	var d: WeaponDef = load("res://data/weapons/turret.tres")
	check("turret loads and is a secondary", d != null and d.slot == WeaponDef.SLOT_SECONDARY)
	check("turret uses a cooldown and its behavior", d.limiter is CooldownLimiter and d.behavior is TurretBehavior)
	check("cooldown is longer than the turret's lifetime", (d.limiter as CooldownLimiter).interval > (d.behavior as TurretBehavior).lifetime)
	var ids := WeaponCatalog.all().map(func(w: WeaponDef) -> String: return w.id())
	check("catalog contains turret", ids.has("turret"))


func _test_deploy() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(0, ROW_Y))
	d.facing = Vector2i.RIGHT
	d.attack_damage = 99.0 # a buffed drill: the turret must still use the starting gun's stats
	var w := Weapon.create(load("res://data/weapons/turret.tres"))
	w.update(d, 0.016, true, Vector2.RIGHT)
	var turrets := get_nodes_in_group("turrets")
	check("firing deploys one turret", turrets.size() == 1)
	var turret: Turret = turrets[0]
	check("turret lands behind the drill", turret.position.x < d.position.x and is_equal_approx(turret.position.y, d.position.y))
	var gun: WeaponDef = load("res://data/weapons/basic_gun.tres")
	check("turret uses the starting gun's base damage", is_equal_approx(turret.shot_damage, gun.damage))
	check("turret uses the starting gun's speed and interval", is_equal_approx(turret.shot_speed, (gun.behavior as ProjectileBehavior).speed) \
		and is_equal_approx(turret.shot_interval, (gun.limiter as CooldownLimiter).interval))
	w.update(d, 0.016, true, Vector2.RIGHT)
	check("cooldown stops a second turret", get_nodes_in_group("turrets").size() == 1)
	_clear()


func _test_targets_nearest_and_distracts() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(-350, ROW_Y))
	var turret := _turret(t, Vector2(0, ROW_Y))
	var near := _enemy(t, d, Vector2(100, ROW_Y))
	var far := _enemy(t, d, Vector2(200, ROW_Y))
	near.set_physics_process(false)
	far.set_physics_process(false)
	check("turret picks the nearest enemy", turret.nearest_enemy() == near)
	var hp_before := near.hp
	for i in 20:
		await physics_frame
	check("turret's shot damages the nearest enemy", near.hp < hp_before and is_equal_approx(far.hp, far.def.max_hp))
	check("a hit enemy chases the turret", near.chase_target() == turret)
	check("an enemy the turret did not hit still chases the drill", far.chase_target() == d)
	_clear()


func _test_lifetime_and_damage() -> void:
	var t := _terrain()
	var turret := _turret(t, Vector2(0, ROW_Y), 10.0)
	turret._physics_process(1.0)
	check("lifetime ticks down", is_equal_approx(turret.time_left, 9.0))
	turret.take_damage(10.0)
	check("damage shortens the remaining time", is_equal_approx(turret.time_left, 8.0))
	turret.take_damage(10.0)
	check("hits right after another don't count (hit cooldown)", is_equal_approx(turret.time_left, 8.0))
	turret._physics_process(Turret.HIT_COOLDOWN)
	turret.take_damage(100.0)
	check("enough damage expires the turret", turret.is_expired())
	_clear()


func _test_expiry_returns_enemies() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(-350, ROW_Y))
	var turret := _turret(t, Vector2(0, ROW_Y), 0.5)
	var e := _enemy(t, d, Vector2(100, ROW_Y))
	e.set_physics_process(false)
	e.distract(turret)
	check("a distracted enemy heads for the turret", e.chase_target() == turret)
	var start_x := e.position.x
	e._physics_process(0.1)
	check("it moves toward the turret, away from the drill's side", e.position.x < start_x)
	e.position = Vector2(18, ROW_Y) # pressed against the turret
	var hp_before := d.hp
	var left_before := turret.time_left
	e._physics_process(0.016)
	check("touching the turret damages the turret, not the drill", turret.time_left < left_before - 0.016 and d.hp == hp_before)
	for i in 40:
		await physics_frame
	check("the turret is gone after its lifetime", not is_instance_valid(turret))
	check("enemies go back to chasing the drill", e.chase_target() == d)
	_clear()


func _test_barrier_untouched() -> void:
	check("a turret shot stops at a barrier without damaging it", _shot_at_barrier(true) == 0.0)
	check("control: a drill shot does damage the barrier", _shot_at_barrier(false) > 0.0)


## Fires one shot straight down at the first barrier through open air; returns the barrier
## health it took (as a fraction).
func _shot_at_barrier(from_turret: bool) -> float:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
	t.upgrade_chance = 0.0
	root.add_child(t)
	for y in range(30, 40):
		t.damage(Vector2i(0, y), 1.0e9)
	var wall := t.barrier_fraction(1)
	var shot := Projectile.new()
	shot.setup(t, Vector2(16, 1000), Vector2.DOWN, 600.0, 10.0)
	var shooter := Node2D.new()
	root.add_child(shooter)
	if from_turret:
		shot.shooter = shooter
	root.add_child(shot)
	for i in 120:
		shot._physics_process(1.0 / 60.0)
		if shot.is_queued_for_deletion():
			break
	var taken := wall - t.barrier_fraction(1)
	shooter.free()
	_clear()
	return taken
