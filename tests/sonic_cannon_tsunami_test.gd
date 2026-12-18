extends SceneTree
## Headless tests for the sonic cannon's Path of the Tsunami (issue #148).
## Run: godot --headless --path . --script tests/sonic_cannon_tsunami_test.gd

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
	_test_slam_into_dirt()
	_test_slam_hurts_dirt()
	_test_slam_other_stops()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/sonic_cannon.tres")


func _path(path_name: String) -> UpgradePath:
	for p in _def().upgrade_paths:
		if p.display_name == path_name:
			return p
	return null


func _entry(entry_name: String) -> WeaponUpgrade:
	for u in _path("Path of the Tsunami").pool:
		if u.display_name == entry_name:
			return u
	return null


func _sonic(w: Weapon) -> SonicCannonBehavior:
	return w.behavior as SonicCannonBehavior


## An open pocket (rows 4-11, columns -12..12) with solid dirt past column 12.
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
		if n is Enemy or n is SonicPulse or n is Drill or n is Terrain:
			n.free()


func _run_push(e: Enemy) -> void:
	for i in 60:
		e._physics_process(1.0 / 60.0)


## Fires the cannon with the given upgrades at an enemy 40 px right of the drill, next to the
## east wall, and lets the push play out.
func _slam_setup(upgrades: Array) -> Dictionary:
	var t := _terrain()
	var wall_x := 13 * 32.0 # first dirt column
	var d := _drill(t, Vector2(wall_x - 70.0, ROW_Y))
	var e := _enemy(t, d, Vector2(wall_x - 30.0, ROW_Y))
	var w := Weapon.create(_def())
	for u in upgrades:
		w.apply(u)
	w.update(d, 0.016, true, Vector2.RIGHT)
	return {"t": t, "d": d, "e": e, "w": w}


func _test_paths() -> void:
	check("sonic cannon now has two paths", _def().upgrade_paths.size() == 2 and _path("Path of the Tsunami") != null \
		and _path("Path of the Discordant") != null)
	check("Tsunami pool: radius, dirt damage, cooldown", _path("Path of the Tsunami").pool.size() == 3)
	check("caps: radius 5, dirt damage once, cooldown 3", _entry("Wider Wave").max_stacks == 5 \
		and _entry("Breaking Wave").max_stacks == 1 and _entry("Quick Charge").max_stacks == 3)
	var offer := Weapon.create(_def()).next_offer(RandomNumberGenerator.new(), 1)
	check("first offer is the choice between the two paths", offer.size() == 2)


func _test_entering_and_pool() -> void:
	var w := Weapon.create(_def())
	check("base cannon has no slam", is_equal_approx(_sonic(w).slam_damage, 0.0))
	w.apply(_path("Path of the Tsunami"))
	check("entering gives a slam and keeps knockback", _sonic(w).slam_damage > 0.0 and not _sonic(w).aura \
		and is_equal_approx(_sonic(w).radius_px, 80.0))
	check("no dirt damage until Breaking Wave", is_equal_approx(_sonic(w).slam_dirt_damage, 0.0))
	for i in 5:
		w.apply(_entry("Wider Wave"))
	check("radius +5% of base each (5x = +25%)", is_equal_approx(_sonic(w).radius_px, 80.0 * 1.25))
	check("a 6th Wider Wave is refused", not w.apply(_entry("Wider Wave")))
	for i in 3:
		w.apply(_entry("Quick Charge"))
	check("cooldown -5% of base each (3x = -15%)", is_equal_approx((w.limiter as PulseAuraLimiter).interval, 3.0 * 0.85))
	w.apply(_entry("Breaking Wave"))
	check("Breaking Wave makes the slam hurt dirt", _sonic(w).slam_dirt_damage > 0.0)


func _test_switching_between_paths() -> void:
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Tsunami"))
	w.apply(_entry("Wider Wave"))
	w.apply(_entry("Breaking Wave"))
	w.apply(_path("Path of the Discordant"))
	check("switching to Discordant drops the slam and the Tsunami radius", is_equal_approx(_sonic(w).slam_damage, 0.0) \
		and is_equal_approx(_sonic(w).slam_dirt_damage, 0.0) and _sonic(w).aura and is_equal_approx(_sonic(w).radius_px, 48.0))
	w.apply(_path("Path of the Tsunami"))
	check("switching back starts Tsunami over at level 1, field off", _sonic(w).slam_damage > 0.0 and not _sonic(w).aura \
		and not (w.limiter as PulseAuraLimiter).aura and is_equal_approx(_sonic(w).radius_px, 80.0) \
		and is_equal_approx(_sonic(w).slam_dirt_damage, 0.0))


func _test_slam_into_dirt() -> void:
	var s := _slam_setup([_path("Path of the Tsunami")])
	var e: Enemy = s["e"]
	var plain := _slam_setup([])
	var pe: Enemy = plain["e"]
	check("control: both enemies are pushed", e.is_knocked_back() and pe.is_knocked_back())
	_run_push(e)
	_run_push(pe)
	check("an enemy slammed into dirt takes damage", e.hp < e.def.max_hp)
	check("hit once for the slam's damage", is_equal_approx(e.hp, e.def.max_hp - _sonic(s["w"]).slam_damage))
	check("without Tsunami the same push does no damage", is_equal_approx(pe.hp, pe.def.max_hp))
	_clear()


func _test_slam_hurts_dirt() -> void:
	var cell := Vector2i(13, 8)
	var s := _slam_setup([_path("Path of the Tsunami")])
	var t: Terrain = s["t"]
	_run_push(s["e"])
	check("the slam leaves the dirt alone by default", is_equal_approx(t._hp_at(cell), t.max_hp(8)))
	_clear()
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Tsunami"))
	w.apply(_entry("Breaking Wave"))
	var s2 := _slam_setup([_path("Path of the Tsunami"), _entry("Breaking Wave")])
	var t2: Terrain = s2["t"]
	_run_push(s2["e"])
	check("with Breaking Wave the struck dirt takes damage", t2._hp_at(cell) < t2.max_hp(8))
	_clear()


func _test_slam_other_stops() -> void:
	# Pushed into the drill or another enemy is not a slam: only dirt counts.
	var t := _terrain()
	var d := _drill(t, Vector2(0, ROW_Y))
	var e := _enemy(t, d, Vector2(40, ROW_Y))
	var blocker := _enemy(t, d, Vector2(76, ROW_Y))
	e.arm_slam(8.0, 8.0)
	e.knock_back(Vector2(480, 0))
	_run_push(e)
	check("an enemy stopped by another enemy takes no slam damage", is_equal_approx(e.hp, e.def.max_hp))
	blocker.free()
	e.free()
	var e2 := _enemy(t, d, Vector2(-40, ROW_Y))
	e2.arm_slam(8.0, 8.0)
	e2.knock_back(Vector2(480, 0)) # pushed toward the drill
	_run_push(e2)
	check("an enemy stopped by the drill takes no slam damage", is_equal_approx(e2.hp, e2.def.max_hp))
	_clear()


func _test_no_leaks() -> void:
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Tsunami"))
	w.apply(_entry("Breaking Wave"))
	var base := _def().behavior as SonicCannonBehavior
	check("sonic_cannon.tres is untouched", is_equal_approx(base.slam_damage, 0.0) and is_equal_approx(base.slam_dirt_damage, 0.0))
