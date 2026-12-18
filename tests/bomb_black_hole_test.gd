extends SceneTree
## Headless tests for the bomb's Path of the Black Hole (issue #145).
## Run: godot --headless --path . --script tests/bomb_black_hole_test.gd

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
	_test_no_pull_without_path()
	await physics_frame
	_test_pull_then_blast()
	await physics_frame
	_test_pull_radius()
	await physics_frame
	_test_pull_respects_ground()
	await physics_frame
	_test_pull_time()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/bomb.tres")


func _path() -> UpgradePath:
	return _def().upgrade_paths[0]


func _entry(entry_name: String) -> WeaponUpgrade:
	for u in _path().pool:
		if u.display_name == entry_name:
			return u
	return null


func _bomb(w: Weapon) -> BombBehavior:
	return w.behavior as BombBehavior


## An open pocket (rows 4-11, columns -12..12).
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


## An enemy at `at` whose target is a drill straight above it, so it never walks sideways.
func _lone_enemy(t: Terrain, at: Vector2) -> Enemy:
	return _enemy(t, _drill(t, Vector2(at.x, ROW_Y - 100.0)), at)


func _clear() -> void:
	for n in root.get_children():
		if n is Enemy or n is Bomb or n is Drill or n is Terrain:
			n.free()


## A bomb at the middle of the pocket built from the weapon's current tuning.
func _drop(t: Terrain, w: Weapon, at := Vector2(0, ROW_Y)) -> Bomb:
	var b := Bomb.new()
	b.setup(t, at, _bomb(w))
	root.add_child(b)
	b.set_physics_process(false)
	return b


func _step(b: Bomb, seconds: float, enemies: Array) -> void:
	var steps := int(round(seconds * 60.0))
	for i in steps:
		b._physics_process(1.0 / 60.0)
		for e: Enemy in enemies:
			if is_instance_valid(e):
				e._apply_knockback(1.0 / 60.0) # only the push/pull movement; no chasing, so nothing else moves it


func _black_hole(upgrades: Array = []) -> Weapon:
	var w := Weapon.create(_def())
	w.apply(_path())
	for u in upgrades:
		w.apply(u)
	return w


func _test_paths() -> void:
	check("bomb has one path, the Black Hole", _def().upgrade_paths.size() == 1 and _path().display_name == "Path of the Black Hole")
	check("pool: explosion radius, pull time, pull radius", _path().pool.size() == 3)
	check("caps: radius 5, pull time 3, pull radius 4", _entry("Bigger Singularity").max_stacks == 5 \
		and _entry("Longer Pull").max_stacks == 3 and _entry("Wider Gravity").max_stacks == 4)


func _test_entering_and_pool() -> void:
	var plain := _bomb(Weapon.create(_def()))
	check("the base bomb doesn't pull", is_equal_approx(plain.pull_seconds, 0.0))
	var w := _black_hole()
	check("entering: pulls for 0.25 s over the explosion radius", is_equal_approx(_bomb(w).pull_seconds, 0.25) \
		and is_equal_approx(_bomb(w).pull_radius_scale, 1.0) and is_equal_approx(_bomb(w).radius_px, 56.0))
	for i in 5:
		w.apply(_entry("Bigger Singularity"))
	check("explosion radius +10% each (5x = +50%)", is_equal_approx(_bomb(w).radius_px, 56.0 * 1.5))
	check("a 6th Bigger Singularity is refused", not w.apply(_entry("Bigger Singularity")))
	for i in 3:
		w.apply(_entry("Longer Pull"))
	check("pull time +0.25 s each (3x = 1.0 s)", is_equal_approx(_bomb(w).pull_seconds, 1.0))
	for i in 4:
		w.apply(_entry("Wider Gravity"))
	check("pull radius +10% each (4x = 1.4 of the explosion radius)", is_equal_approx(_bomb(w).pull_radius_scale, 1.4))
	check("a 5th Wider Gravity is refused", not w.apply(_entry("Wider Gravity")))


func _test_no_pull_without_path() -> void:
	var t := _terrain()
	var e := _lone_enemy(t, Vector2(40, ROW_Y))
	var b := _drop(t, Weapon.create(_def()))
	_step(b, 1.6, [e])
	check("the base bomb explodes the moment its fuse ends", b.exploded)
	check("and doesn't pull enemies in", e.position.x >= 40.0 - 0.01)
	_clear()


func _test_pull_then_blast() -> void:
	var t := _terrain()
	var e := _lone_enemy(t, Vector2(44, ROW_Y))
	var b := _drop(t, _black_hole())
	_step(b, 1.45, [e])
	check("control: before the fuse ends nothing is pulled", is_equal_approx(e.position.x, 44.0))
	_step(b, 0.1, [e])
	check("when the fuse ends the bomb starts pulling instead of exploding", not b.exploded and e.position.x < 44.0)
	check("pulled enemies aren't hurt yet", is_equal_approx(e.hp, e.def.max_hp))
	var pulled_x := e.position.x
	_step(b, 0.25, [e])
	check("enemies keep sliding toward the center", e.position.x < pulled_x)
	check("the bomb explodes once the pull time is up", b.exploded)
	check("and the blast hurts the pulled enemy", e.hp < e.def.max_hp)
	check("the pull never carries an enemy past the center", e.position.x > -20.0)
	_clear()


func _test_pull_radius() -> void:
	var t := _terrain()
	var outside := _lone_enemy(t, Vector2(75, ROW_Y)) # past the 56 px explosion radius
	var b := _drop(t, _black_hole())
	_step(b, 1.8, [outside])
	check("an enemy outside the pull radius isn't pulled", is_equal_approx(outside.position.x, 75.0) and is_equal_approx(outside.hp, outside.def.max_hp))
	_clear()
	t = _terrain()
	var caught := _lone_enemy(t, Vector2(75, ROW_Y))
	var w := _black_hole([_entry("Wider Gravity"), _entry("Wider Gravity"), _entry("Wider Gravity"), _entry("Wider Gravity")])
	b = _drop(t, w)
	_step(b, 1.8, [caught])
	check("Wider Gravity pulls enemies from past the explosion radius", caught.position.x < 75.0)
	check("pulled in range, it takes the blast", caught.hp < caught.def.max_hp)
	_clear()


func _test_pull_respects_ground() -> void:
	var t := _terrain()
	var d := _drill(t, Vector2(40, ROW_Y)) # the player stands where the enemy is being pulled
	var e := _enemy(t, d, Vector2(76, ROW_Y))
	var w := _black_hole([_entry("Wider Gravity")])
	var b := _drop(t, w, Vector2(0, ROW_Y))
	_step(b, 1.8, [e])
	check("an enemy is never pulled through the drill", not e.rect().intersects(d.rect()))
	_clear()


func _test_pull_time() -> void:
	var t := _terrain()
	var e := _lone_enemy(t, Vector2(44, ROW_Y))
	var b := _drop(t, _black_hole([_entry("Longer Pull"), _entry("Longer Pull")]))
	_step(b, 1.5 + 0.7, [e])
	check("with Longer Pull (0.75 s) it is still pulling after 0.7 s", not b.exploded)
	_step(b, 0.1, [e])
	check("and it explodes after 0.75 s", b.exploded)
	_clear()


func _test_no_leaks() -> void:
	var w := _black_hole([_entry("Bigger Singularity"), _entry("Longer Pull"), _entry("Wider Gravity")])
	var base := _def().behavior as BombBehavior
	check("bomb.tres is untouched", is_equal_approx(base.pull_seconds, 0.0) and is_equal_approx(base.pull_radius_scale, 1.0) \
		and is_equal_approx(base.radius_px, 56.0))
	check("the equipped copy kept its upgrades", w != null and _bomb(w).radius_px > 56.0)
