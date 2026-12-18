extends SceneTree
## Headless tests for the turret's Path of the Hydra (issue #151).
## Run: godot --headless --path . --script tests/turret_hydra_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const ROW_Y := 8 * 32 + 16

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_paths()
	_test_entering_and_pool()
	_test_switching_between_paths()
	_test_split()
	_test_no_split_without_hydra()
	_test_minis_do_not_split_again()
	_test_fire_rate()
	_test_rally()
	_test_explosion()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/turret.tres")


func _path(path_name: String) -> UpgradePath:
	for p in _def().upgrade_paths:
		if p.display_name == path_name:
			return p
	return null


func _entry(entry_name: String) -> WeaponUpgrade:
	for u in _path("Path of the Hydra").pool:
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


func _clear() -> void:
	for n in root.get_children():
		if n is Enemy or n is Turret or n is Projectile or n is Drill or n is Terrain or n is SonicPulse:
			n.free()


func _hydra(upgrades: Array = []) -> Weapon:
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Hydra"))
	for u in upgrades:
		w.apply(u)
	return w


## Deploys the weapon's turret and returns it.
func _deploy(t: Terrain, w: Weapon) -> Turret:
	var d := _drill(t, Vector2(0, ROW_Y))
	d.facing = Vector2i.RIGHT
	w.update(d, 0.016, true, Vector2.RIGHT)
	return get_nodes_in_group("turrets")[0]


func _minis() -> Array:
	return get_nodes_in_group("turrets").filter(func(n: Turret) -> bool: return n.is_mini and not n.is_queued_for_deletion())


func _expire(turret: Turret) -> void:
	turret.take_damage(10000.0)
	turret._physics_process(0.016)


func _test_paths() -> void:
	check("turret now has Tortoise and Hydra", _def().upgrade_paths.size() == 2 and _path("Path of the Hydra") != null)
	check("Hydra pool: fire rate, rally, explode", _path("Path of the Hydra").pool.size() == 3)
	check("caps: fire rate 5, rally once, explode once", _entry("Rapid Minis").max_stacks == 5 \
		and _entry("Rally").max_stacks == 1 and _entry("Parting Blast").max_stacks == 1)
	check("first offer is the choice between the two paths", Weapon.create(_def()).next_offer(RandomNumberGenerator.new(), 1).size() == 2)


func _test_entering_and_pool() -> void:
	var base := _tur(Weapon.create(_def()))
	check("base turret never splits", base.split_count == 0)
	var w := _hydra()
	check("entering: splits into 3 minis", _tur(w).split_count == 3)
	check("entering: duration untouched, cooldown +50% so minis finish first", is_equal_approx(_tur(w).lifetime, 10.0) \
		and is_equal_approx((w.limiter as CooldownLimiter).interval, 18.0))
	check("minis start with 50% of the turret's health", is_equal_approx(_tur(w).mini_health_fraction, 0.5))
	for i in 5:
		w.apply(_entry("Rapid Minis"))
	check("Rapid Minis +10% each (5x = +50%)", is_equal_approx(_tur(w).mini_fire_rate, 1.5))
	check("a 6th Rapid Minis is refused", not w.apply(_entry("Rapid Minis")))
	check("rally and blast are off until taken", not _tur(w).mini_rally and not _tur(w).mini_explodes)
	w.apply(_entry("Rally"))
	w.apply(_entry("Parting Blast"))
	check("Rally and Parting Blast turn on", _tur(w).mini_rally and _tur(w).mini_explodes)


func _test_switching_between_paths() -> void:
	var w := _hydra([_entry("Rally")])
	w.apply(_path("Path of the Tortoise"))
	check("switching to Tortoise drops splitting, rally and the longer cooldown", _tur(w).split_count == 0 and not _tur(w).mini_rally \
		and is_equal_approx((w.limiter as CooldownLimiter).interval, 12.0 * 1.5) and is_equal_approx(_tur(w).lifetime, 15.0))
	w.apply(_path("Path of the Hydra"))
	check("switching back starts Hydra over at level 1", _tur(w).split_count == 3 and not _tur(w).mini_rally \
		and is_equal_approx(_tur(w).lifetime, 10.0) and is_equal_approx((w.limiter as CooldownLimiter).interval, 18.0))


func _test_split() -> void:
	var t := _terrain()
	var turret := _deploy(t, _hydra())
	check("control: a plain deployment is one main turret", not turret.is_mini and get_nodes_in_group("turrets").size() == 1)
	_expire(turret)
	var minis := _minis()
	check("an expiring Hydra turret splits into 3 mini turrets", minis.size() == 3)
	check("the original is gone", turret.is_queued_for_deletion())
	check("minis are smaller", minis[0].half < Turret.HALF)
	check("each mini has 50% of the main turret's full health", is_equal_approx(minis[0].time_left, 5.0))
	check("minis keep the turret's gun stats", is_equal_approx(minis[0].shot_damage, turret.shot_damage) \
		and is_equal_approx(minis[0].shot_interval, turret.shot_interval))
	var spots := {}
	for m in minis:
		spots[m.position] = true
	check("minis spread out instead of stacking", spots.size() == 3)
	_clear()


func _test_no_split_without_hydra() -> void:
	var t := _terrain()
	var turret := _deploy(t, Weapon.create(_def()))
	_expire(turret)
	check("the base turret just disappears", _minis().is_empty())
	_clear()


func _test_minis_do_not_split_again() -> void:
	var t := _terrain()
	var turret := _deploy(t, _hydra())
	_expire(turret)
	for m in _minis():
		_expire(m)
	check("minis don't split further", _minis().is_empty())
	_clear()


func _test_fire_rate() -> void:
	var t := _terrain()
	var turret := _deploy(t, _hydra([_entry("Rapid Minis"), _entry("Rapid Minis")]))
	_expire(turret)
	var m: Turret = _minis()[0]
	check("Rapid Minis speeds the minis up, not the main turret", is_equal_approx(m.fire_rate, 1.2) and is_equal_approx(turret.fire_rate, 1.0))
	_clear()


func _test_rally() -> void:
	var t := _terrain()
	var turret := _deploy(t, _hydra())
	_expire(turret)
	var minis := _minis()
	_expire(minis[0])
	check("without Rally, a lost mini changes nothing", is_equal_approx(minis[1].fire_rate, 1.0))
	_clear()
	var t2 := _terrain()
	var main2 := _deploy(t2, _hydra([_entry("Rally")]))
	_expire(main2)
	var m2 := _minis()
	_expire(m2[0])
	check("with Rally, each survivor shoots 25% faster", is_equal_approx(m2[1].fire_rate, 1.25) and is_equal_approx(m2[2].fire_rate, 1.25))
	_expire(m2[1])
	check("the bonus compounds for each mini lost", is_equal_approx(m2[2].fire_rate, 1.25 * 1.25))
	_clear()


func _test_explosion() -> void:
	var t := _terrain()
	var turret := _deploy(t, _hydra([_entry("Parting Blast")]))
	_expire(turret)
	var m: Turret = _minis()[0]
	var near := _enemy(t, _drill(t, Vector2(-300, ROW_Y)), m.position + Vector2(20, 0))
	var far := _enemy(t, _drill(t, Vector2(-300, ROW_Y)), m.position + Vector2(200, 0))
	var near_hp := near.hp
	_expire(m)
	check("a destroyed mini explodes, hurting enemies close by", near.hp < near_hp)
	check("enemies far away are untouched", is_equal_approx(far.hp, far.def.max_hp))
	_clear()
	var t_no := _terrain()
	var plain := _deploy(t_no, _hydra())
	_expire(plain)
	var m2: Turret = _minis()[0]
	var e2 := _enemy(t_no, _drill(t_no, Vector2(-300, ROW_Y)), m2.position + Vector2(20, 0))
	_expire(m2)
	check("without Parting Blast there is no explosion", is_equal_approx(e2.hp, e2.def.max_hp))
	_clear()
	var t_main := _terrain()
	var main3 := _deploy(t_main, _hydra([_entry("Parting Blast")]))
	var e3 := _enemy(t_main, _drill(t_main, Vector2(-300, ROW_Y)), main3.position + Vector2(20, 0))
	_expire(main3)
	check("the main turret does not explode, only the minis", is_equal_approx(e3.hp, e3.def.max_hp))
	_clear()


func _test_no_leaks() -> void:
	var w := _hydra([_entry("Rally"), _entry("Parting Blast")])
	var base := _def().behavior as TurretBehavior
	check("turret.tres is untouched", base.split_count == 0 and not base.mini_rally and not base.mini_explodes \
		and is_equal_approx((_def().limiter as CooldownLimiter).interval, 12.0))
	check("the equipped copy kept its upgrades", w != null and _tur(w).mini_explodes)
