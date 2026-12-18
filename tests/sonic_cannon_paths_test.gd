extends SceneTree
## Headless tests for the sonic cannon's Path of the Discordant (issue #149).
## Run: godot --headless --path . --script tests/sonic_cannon_paths_test.gd

var _failed := false


class FakeEnemy:
	extends Node2D
	var box := Rect2()
	var taken := 0.0
	var impulse := Vector2.ZERO
	var slow_factor := 1.0
	var slow_seconds := 0.0

	func rect() -> Rect2:
		return box

	func take_damage(amount: float) -> void:
		taken += amount

	func knock_back(push: Vector2) -> void:
		impulse += push

	func apply_slow(factor: float, seconds: float) -> void:
		slow_factor = factor
		slow_seconds = seconds


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_path_exists()
	_test_entering()
	_test_pool()
	_test_pulse_limiter_unchanged()
	_test_aura_fire()
	_test_aura_meter()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/sonic_cannon.tres")


func _path() -> UpgradePath:
	return _def().upgrade_paths[0]


func _entry(entry_name: String) -> WeaponUpgrade:
	for u in _path().pool:
		if u.display_name == entry_name:
			return u
	return null


func _sonic(w: Weapon) -> SonicCannonBehavior:
	return w.behavior as SonicCannonBehavior


func _lim(w: Weapon) -> PulseAuraLimiter:
	return w.limiter as PulseAuraLimiter


func _drill(pos: Vector2) -> Drill:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
	root.add_child(t)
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
		if n is FakeEnemy or n is SonicPulse or n is Drill or n is Terrain:
			n.free()


func _test_path_exists() -> void:
	check("sonic cannon has one path, the Discordant", _def().upgrade_paths.size() == 1 \
		and _path().display_name == "Path of the Discordant")
	check("pool: radius, damage, slow", _path().pool.size() == 3)
	check("caps: radius 3, damage 5, slow once", _entry("Wider Field").max_stacks == 3 \
		and _entry("Louder Field").max_stacks == 5 and _entry("Droning Slow").max_stacks == 1)


func _test_entering() -> void:
	var w := Weapon.create(_def())
	check("base cannon is a knockback pulse with no field", not _sonic(w).aura and not _lim(w).aura)
	w.apply(_path())
	check("entering turns the field on, in the behavior and the limiter", _sonic(w).aura and _lim(w).aura)
	check("entering shrinks the radius by 40%", is_equal_approx(_sonic(w).radius_px, 80.0 * 0.6))


func _test_pool() -> void:
	var w := Weapon.create(_def())
	w.apply(_path())
	for i in 3:
		w.apply(_entry("Wider Field"))
	check("radius stacks +5% of base each (3x)", is_equal_approx(_sonic(w).radius_px, 80.0 * 0.75))
	check("a 4th Wider Field is refused", not w.apply(_entry("Wider Field")))
	for i in 5:
		w.apply(_entry("Louder Field"))
	check("damage stacks +10% each (5x = +50%)", is_equal_approx(_sonic(w).aura_damage_per_second, 15.0))
	check("no slow until taken", is_equal_approx(_sonic(w).aura_slow, 0.0))
	w.apply(_entry("Droning Slow"))
	check("Droning Slow slows enemies by 25%", is_equal_approx(_sonic(w).aura_slow, 0.25))


func _test_pulse_limiter_unchanged() -> void:
	var l := PulseAuraLimiter.new()
	check("pulse mode fires once, then cools down", l.update(0.0, true) and not l.update(1.0, true))
	check("pulse mode fires again after the interval", l.update(2.5, true))
	var plain := Weapon.create(_def())
	var d := _drill(Vector2(0, 100))
	var e := _fake(Vector2(40, 100))
	plain.update(d, 0.016, true, Vector2.RIGHT)
	check("the base pulse still knocks back and deals no damage", e.impulse.x > 0.0 and e.taken == 0.0)
	_clear()


func _test_aura_fire() -> void:
	var d := _drill(Vector2(0, 100))
	var near := _fake(Vector2(30, 100))
	var far := _fake(Vector2(200, 100))
	var w := Weapon.create(_def())
	w.apply(_path())
	w.update(d, 0.5, true, Vector2.RIGHT)
	check("field damages an enemy inside it (10/s)", is_equal_approx(near.taken, 5.0))
	check("field never knocks back", near.impulse == Vector2.ZERO)
	check("an enemy outside the field is untouched", far.taken == 0.0)
	check("no slow before Droning Slow", is_equal_approx(near.slow_factor, 1.0))
	w.apply(_entry("Droning Slow"))
	w.update(d, 0.1, true, Vector2.RIGHT)
	check("with Droning Slow, enemies inside are slowed to 75% speed", is_equal_approx(near.slow_factor, 0.75) and near.slow_seconds > 0.0)
	check("the field spawns ring visuals", get_nodes_in_group("enemies").size() == 2 and _count(SonicPulse) >= 1)
	_clear()


func _count(type: Variant) -> int:
	var n := 0
	for c in root.get_children():
		if is_instance_of(c, type):
			n += 1
	return n


func _test_aura_meter() -> void:
	var d := _drill(Vector2(0, 100))
	var w := Weapon.create(_def())
	w.apply(_path())
	check("field meter starts full", is_equal_approx(w.limiter.fraction(), 1.0))
	var fired := 0
	for i in 40:
		if w.update(d, 0.1, true, Vector2.RIGHT):
			fired += 1
	check("holding fire drains the meter and runs it dry", fired > 0 and fired < 40 and w.limiter.fraction() < 0.5)
	for i in 50:
		w.update(d, 0.1, false, Vector2.RIGHT)
	check("releasing recharges it", w.limiter.fraction() > 0.9)
	_clear()


func _test_no_leaks() -> void:
	var w := Weapon.create(_def())
	w.apply(_path())
	w.apply(_entry("Droning Slow"))
	var base := _def().behavior as SonicCannonBehavior
	check("sonic_cannon.tres is untouched", not base.aura and is_equal_approx(base.radius_px, 80.0) \
		and is_equal_approx(base.aura_slow, 0.0) and not (_def().limiter as PulseAuraLimiter).aura)
