extends SceneTree
## Headless tests for the secondary upgrade-path framework (issue #59).
## Run: godot --headless --path . --script tests/upgrade_paths_test.gd

const UpgradeFixtures := preload("res://tests/fixtures/upgrade_fixtures.gd")

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_path_choice_first()
	_test_entering_and_pool()
	_test_caps_and_maxed()
	_test_rejects()
	_test_switching_paths()
	_test_no_leaks()
	_test_limiter_changes_keep_state()
	_test_no_paths()
	_test_drill_replace_resets()
	quit(1 if _failed else 0)


func _behavior(w: Weapon) -> FlamethrowerBehavior:
	return w.behavior as FlamethrowerBehavior


func _test_path_choice_first() -> void:
	var def := UpgradeFixtures.def()
	var w := Weapon.create(def)
	var rng := RandomNumberGenerator.new()
	var offer := w.next_offer(rng, 1)
	check("first offer is the path choice (every path)", offer.size() == 2 and offer[0] == def.upgrade_paths[0] and offer[1] == def.upgrade_paths[1])
	check("no path chosen yet", w.path == null and not w.is_maxed())
	check("no pool upgrades before a path", w.available_upgrades().is_empty())
	check("weapon behavior is its own copy", w.behavior != def.behavior)


func _test_entering_and_pool() -> void:
	var def := UpgradeFixtures.def()
	var w := Weapon.create(def)
	check("choosing a path applies", w.apply(def.upgrade_paths[0]))
	check("entering upgrade applied", is_equal_approx(_behavior(w).enemy_damage_per_second, 42.0))
	check("entering upgrade is recorded", w.stacks_of(def.upgrade_paths[0].entering) == 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pool_a := def.upgrade_paths[0].pool
	var only_a := true
	for i in 20:
		for pick in w.next_offer(rng, 2):
			only_a = only_a and ((pick is WeaponUpgrade and pool_a.has(pick)) or pick == def.upgrade_paths[1])
	check("offers come only from the current path's pool, plus the other path", only_a)
	var two := w.next_offer(rng, 2)
	check("a multi-pick offer has different upgrades, then the switch", two.size() == 3 and two[0] != two[1] \
		and two[0] is WeaponUpgrade and two[2] == def.upgrade_paths[1])
	var r1 := RandomNumberGenerator.new()
	r1.seed = 42
	var r2 := RandomNumberGenerator.new()
	r2.seed = 42
	check("offers are deterministic for a seed", w.next_offer(r1, 1) == w.next_offer(r2, 1))
	var range_up: WeaponUpgrade = pool_a[0]
	w.apply(range_up)
	w.apply(range_up)
	check("percent stacks add up (2 x +10% range)", is_equal_approx(_behavior(w).range_px, 120.0))
	var burn: WeaponUpgrade = pool_a[1]
	check("dirt burning starts off", not _behavior(w).burns_dirt)
	w.apply(burn)
	check("a set upgrade turns a bool on", _behavior(w).burns_dirt)
	check("other values untouched", is_equal_approx(_behavior(w).enemy_damage_per_second, 42.0) and is_equal_approx(_behavior(w).range_px, 120.0))

	var b := Weapon.create(def)
	b.apply(def.upgrade_paths[1])
	check("an entering upgrade can change several values", _behavior(b).burns_dirt and is_equal_approx(_behavior(b).enemy_damage_per_second, 30.0))


func _test_caps_and_maxed() -> void:
	var def := UpgradeFixtures.def()
	var w := Weapon.create(def)
	w.apply(def.upgrade_paths[0])
	var range_up: WeaponUpgrade = def.upgrade_paths[0].pool[0]
	var burn: WeaponUpgrade = def.upgrade_paths[0].pool[1]
	for i in 3:
		check("stack %d of 3 applies" % (i + 1), w.apply(range_up))
	check("a capped upgrade is refused", not w.apply(range_up) and w.stacks_of(range_up) == 3)
	check("cap respected in the value (3 x +10%)", is_equal_approx(_behavior(w).range_px, 130.0))
	var rng := RandomNumberGenerator.new()
	var capped_offered := false
	for i in 20:
		capped_offered = capped_offered or w.next_offer(rng, 2).has(range_up)
	check("a capped upgrade is never offered", not capped_offered)
	w.apply(burn)
	check("a once-only upgrade can't be taken twice", not w.apply(burn))
	check("with the pool capped, only the switch is offered", not w.is_maxed() and w.next_offer(rng, 1) == [def.upgrade_paths[1]])
	var single := UpgradeFixtures.def()
	single.upgrade_paths = [single.upgrade_paths[0]] as Array[UpgradePath]
	var one := Weapon.create(single)
	one.apply(single.upgrade_paths[0])
	for i in 3:
		one.apply(single.upgrade_paths[0].pool[0])
	one.apply(single.upgrade_paths[0].pool[1])
	check("a one-path weapon is maxed once its pool is capped", one.is_maxed() and one.next_offer(rng, 1).is_empty())


func _test_rejects() -> void:
	var def := UpgradeFixtures.def()
	var w := Weapon.create(def)
	var range_up: WeaponUpgrade = def.upgrade_paths[0].pool[0]
	check("a pool upgrade before choosing a path is refused", not w.apply(range_up))
	w.apply(def.upgrade_paths[0])
	check("re-choosing the current path is refused", not w.apply(def.upgrade_paths[0]))
	check("the other path's upgrade is refused", not w.apply(def.upgrade_paths[1].pool[0]))
	check("a path from another weapon is refused", not Weapon.create(UpgradeFixtures.def()).apply(def.upgrade_paths[0]))


## Paths act like separate weapon types (Tyge, 2026-12-10): switching starts the new path at
## level 1 and drops the old path's upgrades; switching back starts over too.
func _test_switching_paths() -> void:
	var def := UpgradeFixtures.def()
	var a := def.upgrade_paths[0]
	var b := def.upgrade_paths[1]
	var w := Weapon.create(def)
	w.apply(a)
	for i in 3:
		w.apply(a.pool[0])
	check("control: path A at range +30%", is_equal_approx(_behavior(w).range_px, 130.0))
	check("an offer after choosing includes switching to the other path", w.next_offer(RandomNumberGenerator.new(), 1).has(b))
	check("switching paths applies", w.apply(b) and w.path == b)
	check("the new path starts at level 1 (only its entering upgrade)", w.taken.size() == 1 and w.taken[0] == b.entering)
	check("the old path's changes are undone", is_equal_approx(_behavior(w).range_px, 100.0))
	check("the new path's entering upgrade applies", _behavior(w).burns_dirt and is_equal_approx(_behavior(w).enemy_damage_per_second, 30.0))
	check("the old path's upgrades are no longer offered", not w.available_upgrades().has(a.pool[0]))
	w.apply(b.pool[0])
	check("switching back applies", w.apply(a))
	check("switching back starts over at level 1", w.stacks_of(a.pool[0]) == 0 and is_equal_approx(_behavior(w).range_px, 100.0) \
		and is_equal_approx(_behavior(w).enemy_damage_per_second, 42.0) and not _behavior(w).burns_dirt \
		and is_equal_approx(_behavior(w).cone_half_angle_degrees, 20.0))
	check("the old path's pool is fully available again", w.available_upgrades().size() == a.pool.size())


func _test_no_leaks() -> void:
	var def := UpgradeFixtures.def()
	var base := def.behavior as FlamethrowerBehavior
	var w := Weapon.create(def)
	w.apply(def.upgrade_paths[1])
	w.apply(def.upgrade_paths[1].pool[0])
	check("shared def behavior is untouched", not base.burns_dirt and is_equal_approx(base.enemy_damage_per_second, 40.0) \
		and is_equal_approx(base.cone_half_angle_degrees, 20.0))
	var next_run := Weapon.create(def)
	check("a new weapon (next run) starts with no upgrades", next_run.path == null and next_run.taken.is_empty() \
		and not _behavior(next_run).burns_dirt and is_equal_approx(_behavior(next_run).enemy_damage_per_second, 40.0))
	var real: WeaponDef = load("res://data/weapons/flamethrower.tres")
	var real_range := (real.behavior as FlamethrowerBehavior).range_px
	var rw := Weapon.create(real)
	(rw.behavior as FlamethrowerBehavior).range_px = 1.0
	check("changing a weapon's behavior never touches the .tres", is_equal_approx((real.behavior as FlamethrowerBehavior).range_px, real_range))


func _test_limiter_changes_keep_state() -> void:
	var def := UpgradeFixtures.def()
	var w := Weapon.create(def)
	var fuel := w.limiter as FuelLimiter
	fuel.update(1.0, true) # burn half the 2 s tank
	var before := fuel.fraction()
	w.apply(def.upgrade_paths[1])
	w.apply(def.upgrade_paths[1].pool[1])
	check("limiter upgrade raises capacity", is_equal_approx(fuel.capacity, 3.0) and is_equal_approx((def.limiter as FuelLimiter).capacity, 2.0))
	check("limiter keeps its fuel through an upgrade", fuel.fraction() < before and fuel.fraction() > 0.0)


func _test_no_paths() -> void:
	var pathless := (load("res://data/weapons/bomb.tres") as WeaponDef).duplicate() as WeaponDef
	pathless.upgrade_paths = [] as Array[UpgradePath] # whatever has paths today, this one has none
	var w := Weapon.create(pathless)
	check("a weapon without paths offers nothing", not w.has_upgrades() and w.next_offer(RandomNumberGenerator.new(), 1).is_empty())
	check("a weapon without paths counts as maxed", w.is_maxed())


func _test_drill_replace_resets() -> void:
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	root.add_child(d)
	d.set_physics_process(false)
	var def := UpgradeFixtures.def()
	d.equip(def)
	d.secondary.apply(def.upgrade_paths[0])
	check("drill keeps the run's path on its secondary", d.secondary.path == def.upgrade_paths[0])
	d.equip(load("res://data/weapons/bomb.tres"))
	d.equip(def)
	check("replacing the secondary resets its upgrades", d.secondary.path == null and d.secondary.taken.is_empty())
	d.free()
