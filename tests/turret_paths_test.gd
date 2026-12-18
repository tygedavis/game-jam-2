extends SceneTree
## Headless tests for the turret's Path of the Tortoise (issue #150).
## Run: godot --headless --path . --script tests/turret_paths_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const ROW_Y := 8 * 32 + 16

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_paths_exist()
	_test_tortoise_stats()
	_test_cooldown_scales()
	_test_deployed_turret()
	_test_pierce()
	_test_reentering_refused()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/turret.tres")


func _path(path_name: String) -> UpgradePath:
	for p in _def().upgrade_paths:
		if p.display_name == path_name:
			return p
	return null


func _entry(path: UpgradePath, entry_name: String) -> WeaponUpgrade:
	for u in path.pool:
		if u.display_name == entry_name:
			return u
	return null


func _tur(w: Weapon) -> TurretBehavior:
	return w.behavior as TurretBehavior


func _terrain() -> Terrain:
	var t := Terrain.new()
	t.profile = load("res://data/terrain_profile.tres")
	t.gem_chance = 0.0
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
	e.set_physics_process(false)
	return e


func _test_paths_exist() -> void:
	check("turret has a Tortoise path", _path("Path of the Tortoise") != null)
	var tortoise := _path("Path of the Tortoise")
	check("Tortoise pool: damage, piercing, durability", tortoise.pool.size() == 3)
	check("stack caps: damage 5, pierce once, durability 5", _entry(tortoise, "Heavier Rounds").max_stacks == 5 \
		and _entry(tortoise, "Piercing Rounds").max_stacks == 1 and _entry(tortoise, "Thicker Armor").max_stacks == 5)
	var offer := Weapon.create(_def()).next_offer(RandomNumberGenerator.new(), 1)
	check("first turret upgrade offer lists the path", offer.has(tortoise))


func _test_tortoise_stats() -> void:
	var w := Weapon.create(_def())
	var tortoise := _path("Path of the Tortoise")
	w.apply(tortoise)
	check("entering: +50% turret duration", is_equal_approx(_tur(w).lifetime, 15.0))
	for i in 5:
		w.apply(_entry(tortoise, "Heavier Rounds"))
	check("damage stacks +10% each (+50%)", is_equal_approx(_tur(w).damage_multiplier, 1.5))
	check("a 6th damage stack is refused", not w.apply(_entry(tortoise, "Heavier Rounds")))
	for i in 5:
		w.apply(_entry(tortoise, "Thicker Armor"))
	check("duration stacks add to the entering bonus (+100%)", is_equal_approx(_tur(w).lifetime, 20.0))
	check("piercing is off until taken", _tur(w).pierce_count == 0)
	w.apply(_entry(tortoise, "Piercing Rounds"))
	check("Piercing Rounds lets shots pass through two enemies", _tur(w).pierce_count == 2)
	check("a second Piercing Rounds is refused", not w.apply(_entry(tortoise, "Piercing Rounds")))


func _test_cooldown_scales() -> void:
	var w := Weapon.create(_def())
	var tortoise := _path("Path of the Tortoise")
	w.apply(tortoise)
	for i in 5:
		w.apply(_entry(tortoise, "Thicker Armor"))
	var cooldown := (w.limiter as CooldownLimiter).interval
	check("cooldown grows with duration, so only one turret stands at a time", cooldown > _tur(w).lifetime \
		and is_equal_approx(cooldown / _tur(w).lifetime, 12.0 / 10.0))


func _test_deployed_turret() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(0, ROW_Y))
	d.facing = Vector2i.RIGHT
	var w := Weapon.create(_def())
	var tortoise := _path("Path of the Tortoise")
	w.apply(tortoise)
	for i in 2:
		w.apply(_entry(tortoise, "Heavier Rounds"))
	w.apply(_entry(tortoise, "Piercing Rounds"))
	w.update(d, 0.016, true, Vector2.RIGHT)
	var turret: Turret = get_nodes_in_group("turrets")[0]
	var gun: WeaponDef = load("res://data/weapons/basic_gun.tres")
	check("deployed turret has the longer life", is_equal_approx(turret.time_left, 15.0))
	check("deployed turret hits harder (+20%)", is_equal_approx(turret.shot_damage, gun.damage * 1.2))
	check("deployed turret's shots pierce", turret.shot_pierce == 2)
	turret.free()
	d.free()
	t.free()


func _test_pierce() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(-350, ROW_Y))
	var shooter := Node2D.new()
	root.add_child(shooter)
	var enemies: Array[Enemy] = []
	for i in 4:
		enemies.append(_enemy(t, d, Vector2(100 + i * 40, ROW_Y)))
	var shot := Projectile.new()
	shot.setup(t, Vector2(0, ROW_Y), Vector2.RIGHT, 600.0, 5.0)
	shot.shooter = shooter
	shot.pierce = 2
	root.add_child(shot)
	for i in 120:
		if is_instance_valid(shot) and not shot.is_queued_for_deletion():
			shot._physics_process(1.0 / 60.0)
	var hurt := enemies.map(func(e: Enemy) -> bool: return e.hp < e.def.max_hp)
	check("a pierce-2 shot hurts the first three enemies", hurt[0] and hurt[1] and hurt[2])
	check("and is spent on the third, sparing the fourth", not hurt[3])
	check("each is hurt once, not once per frame", is_equal_approx(enemies[0].hp, enemies[0].def.max_hp - 5.0))
	check("every enemy it hit now chases the shooter", enemies[0].chase_target() == shooter \
		and enemies[1].chase_target() == shooter and enemies[2].chase_target() == shooter)
	check("the fourth still chases the drill", enemies[3].chase_target() == d)
	var plain := Projectile.new()
	plain.setup(t, Vector2(0, ROW_Y), Vector2.RIGHT, 600.0, 5.0)
	check("a normal shot doesn't pierce", plain.pierce == 0)
	plain.free()
	for e in enemies:
		e.free()
	shot.free()
	shooter.free()
	d.free()
	t.free()


func _test_reentering_refused() -> void:
	var w := Weapon.create(_def())
	var tortoise := _path("Path of the Tortoise")
	w.apply(tortoise)
	w.apply(_entry(tortoise, "Piercing Rounds"))
	check("re-picking the current path is refused and changes nothing", not w.apply(tortoise) and _tur(w).pierce_count == 2)
	check("the only other path to switch to is the Hydra", w.other_paths().size() == 1 and w.other_paths()[0].display_name == "Path of the Hydra")
	check("the offer lists pool picks and the switch", not w.next_offer(RandomNumberGenerator.new(), 3).is_empty())


func _test_no_leaks() -> void:
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Tortoise"))
	w.apply(_entry(_path("Path of the Tortoise"), "Piercing Rounds"))
	var base := _def().behavior as TurretBehavior
	check("turret.tres is untouched", is_equal_approx(base.lifetime, 10.0) and base.pierce_count == 0 \
		and is_equal_approx(base.damage_multiplier, 1.0) and is_equal_approx((_def().limiter as CooldownLimiter).interval, 12.0))
