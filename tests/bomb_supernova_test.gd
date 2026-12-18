extends SceneTree
## Headless tests for the bomb's Path of the Supernova (issue #144).
## Run: godot --headless --path . --script tests/bomb_supernova_test.gd

var _failed := false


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
	_test_paths()
	_test_entering_and_pool()
	_test_switching_between_paths()
	_test_cross_shape()
	_test_cross_reach()
	_test_arm_width()
	_test_enemies()
	_test_end_blasts()
	_test_barrier()
	_test_no_leaks()
	quit(1 if _failed else 0)


func _def() -> WeaponDef:
	return load("res://data/weapons/bomb.tres")


func _path(path_name: String) -> UpgradePath:
	for p in _def().upgrade_paths:
		if p.display_name == path_name:
			return p
	return null


func _entry(entry_name: String) -> WeaponUpgrade:
	for u in _path("Path of the Supernova").pool:
		if u.display_name == entry_name:
			return u
	return null


func _bomb(w: Weapon) -> BombBehavior:
	return w.behavior as BombBehavior


func _supernova(upgrades: Array = []) -> Weapon:
	var w := Weapon.create(_def())
	w.apply(_path("Path of the Supernova"))
	for u in upgrades:
		w.apply(u)
	return w


func _terrain() -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
	root.add_child(t)
	return t


## Drops and explodes the weapon's bomb at the center of tile (5, 6), strong enough to break any dirt.
func _blast(t: Terrain, w: Weapon) -> Bomb:
	_bomb(w).dirt_damage = 1.0e6
	var b := Bomb.new()
	b.setup(t, Vector2(5 * 32 + 16, 6 * 32 + 16), _bomb(w))
	root.add_child(b)
	b.explode()
	return b


func _fake(box: Rect2) -> FakeEnemy:
	var e := FakeEnemy.new()
	e.box = box
	e.add_to_group("enemies")
	root.add_child(e)
	return e


func _clear() -> void:
	for n in root.get_children():
		if n is FakeEnemy or n is Bomb or n is Terrain:
			n.free()


func _test_paths() -> void:
	check("bomb has Supernova and Black Hole", _def().upgrade_paths.size() == 2 and _path("Path of the Supernova") != null \
		and _path("Path of the Black Hole") != null)
	check("Supernova pool: length, width, end blasts", _path("Path of the Supernova").pool.size() == 3)
	check("caps: length 5, width 5, end blasts once", _entry("Longer Arms").max_stacks == 5 \
		and _entry("Thicker Arms").max_stacks == 5 and _entry("Star Burst").max_stacks == 1)
	check("first offer is the choice between the two paths", Weapon.create(_def()).next_offer(RandomNumberGenerator.new(), 1).size() == 2)


func _test_entering_and_pool() -> void:
	check("the base bomb is a circle", not _bomb(Weapon.create(_def())).cross)
	var w := _supernova()
	check("entering makes the blast a cross", _bomb(w).cross and not _bomb(w).end_blasts)
	check("the circle radius is untouched (it still sets the Black Hole's pull)", is_equal_approx(_bomb(w).radius_px, 56.0))
	for i in 5:
		w.apply(_entry("Longer Arms"))
		w.apply(_entry("Thicker Arms"))
	check("arm length +10% each (5x = +50%)", is_equal_approx(_bomb(w).arm_length_px, 96.0 * 1.5))
	check("arm width +5% each (5x = +25%)", is_equal_approx(_bomb(w).arm_width_px, 24.0 * 1.25))
	check("a 6th of either is refused", not w.apply(_entry("Longer Arms")) and not w.apply(_entry("Thicker Arms")))
	w.apply(_entry("Star Burst"))
	check("Star Burst turns end blasts on", _bomb(w).end_blasts)


func _test_switching_between_paths() -> void:
	var w := _supernova([_entry("Longer Arms"), _entry("Star Burst")])
	w.apply(_path("Path of the Black Hole"))
	check("switching to Black Hole drops the cross and its upgrades", not _bomb(w).cross and not _bomb(w).end_blasts \
		and is_equal_approx(_bomb(w).arm_length_px, 96.0) and is_equal_approx(_bomb(w).pull_seconds, 0.25))
	w.apply(_path("Path of the Supernova"))
	check("switching back starts Supernova over at level 1", _bomb(w).cross and not _bomb(w).end_blasts \
		and is_equal_approx(_bomb(w).pull_seconds, 0.0))


func _test_cross_shape() -> void:
	var circle_t := _terrain()
	_blast(circle_t, Weapon.create(_def()))
	check("control: the circle clears the diagonal tile", not circle_t.is_dirt(Vector2i(6, 7)))
	_clear()
	var t := _terrain()
	_blast(t, _supernova())
	check("the cross clears the tile under the bomb", not t.is_dirt(Vector2i(5, 6)))
	check("it clears along the row", not t.is_dirt(Vector2i(4, 6)) and not t.is_dirt(Vector2i(6, 6)))
	check("and up and down the column", not t.is_dirt(Vector2i(5, 5)) and not t.is_dirt(Vector2i(5, 7)))
	check("but leaves the diagonal tiles alone", t.is_dirt(Vector2i(6, 7)) and t.is_dirt(Vector2i(4, 5)) \
		and t.is_dirt(Vector2i(6, 5)) and t.is_dirt(Vector2i(4, 7)))
	_clear()


func _test_cross_reach() -> void:
	var circle_t := _terrain()
	_blast(circle_t, Weapon.create(_def()))
	check("control: the circle doesn't reach three tiles out", circle_t.is_dirt(Vector2i(8, 6)) and circle_t.is_dirt(Vector2i(5, 9)))
	_clear()
	var t := _terrain()
	_blast(t, _supernova())
	check("the cross reaches three tiles along every arm", not t.is_dirt(Vector2i(8, 6)) and not t.is_dirt(Vector2i(2, 6)) \
		and not t.is_dirt(Vector2i(5, 9)) and not t.is_dirt(Vector2i(5, 3)))
	check("and stops there", t.is_dirt(Vector2i(9, 6)) and t.is_dirt(Vector2i(1, 6)) and t.is_dirt(Vector2i(5, 10)) and t.is_dirt(Vector2i(5, 2)))
	_clear()
	var w := _supernova([_entry("Longer Arms"), _entry("Longer Arms"), _entry("Longer Arms"), _entry("Longer Arms"), _entry("Longer Arms")])
	var t2 := _terrain()
	_blast(t2, w)
	check("Longer Arms reaches a tile further (144 px)", not t2.is_dirt(Vector2i(9, 6)) and not t2.is_dirt(Vector2i(5, 10)))
	_clear()


func _test_arm_width() -> void:
	var t := _terrain()
	_blast(t, _supernova())
	var thin_hits := 0
	for y in range(3, 10):
		if not t.is_dirt(Vector2i(6, y)):
			thin_hits += 1
	check("control: the thin horizontal arm clears one row", t.is_dirt(Vector2i(6, 5)) and t.is_dirt(Vector2i(6, 7)))
	_clear()
	var w := _supernova()
	_bomb(w).arm_width_px = 80.0 # wide enough to clear three rows
	var t2 := _terrain()
	_blast(t2, w)
	check("a wider arm clears neighboring rows", not t2.is_dirt(Vector2i(6, 5)) and not t2.is_dirt(Vector2i(6, 7)) and thin_hits > 0)
	_clear()


func _test_enemies() -> void:
	var t := _terrain()
	var on_arm := _fake(Rect2(Vector2(5 * 32 + 16 + 70, 6 * 32 + 8), Vector2(16, 16)))
	var on_diagonal := _fake(Rect2(Vector2(5 * 32 + 16 + 40, 6 * 32 + 16 + 40), Vector2(16, 16)))
	var past_end := _fake(Rect2(Vector2(5 * 32 + 16 + 130, 6 * 32 + 8), Vector2(16, 16)))
	_blast(t, _supernova())
	var dmg := BombBehavior.new().enemy_damage
	check("an enemy on an arm takes the blast's damage", is_equal_approx(on_arm.taken, dmg))
	check("an enemy between the arms is spared", on_diagonal.taken == 0.0)
	check("an enemy past the arm's end is spared", past_end.taken == 0.0)
	_clear()
	var t2 := _terrain()
	var center := _fake(Rect2(Vector2(5 * 32 + 8, 6 * 32 + 8), Vector2(16, 16)))
	_blast(t2, _supernova())
	check("an enemy where the arms cross is hit once, not twice", is_equal_approx(center.taken, dmg))
	_clear()


func _test_end_blasts() -> void:
	var plain := _terrain()
	_blast(plain, _supernova())
	check("control: no end blasts, the tile beside an arm's end is untouched", plain.is_dirt(Vector2i(8, 7)) and plain.is_dirt(Vector2i(8, 5)))
	_clear()
	var t := _terrain()
	var near_end := _fake(Rect2(Vector2(5 * 32 + 16 + 96 - 8, 6 * 32 + 16 + 14), Vector2(16, 16)))
	var mid_arm_side := _fake(Rect2(Vector2(5 * 32 + 16 + 40, 6 * 32 + 16 + 14), Vector2(16, 16)))
	_blast(t, _supernova([_entry("Star Burst")]))
	check("a Star Burst clears dirt beside each arm's end", not t.is_dirt(Vector2i(8, 7)) and not t.is_dirt(Vector2i(8, 5)) \
		and not t.is_dirt(Vector2i(2, 7)) and not t.is_dirt(Vector2i(5, 9)) and not t.is_dirt(Vector2i(5, 3)))
	check("it stays small: tiles two out are untouched", t.is_dirt(Vector2i(10, 6)) and t.is_dirt(Vector2i(8, 8)) and t.is_dirt(Vector2i(10, 7)))
	check("an enemy next to an arm's end takes the burst's damage", near_end.taken > 0.0)
	check("one beside the middle of an arm does not", mid_arm_side.taken == 0.0)
	_clear()


func _test_barrier() -> void:
	var t := _terrain()
	for y in range(30, 39):
		for x in range(-3, 4):
			t.damage(Vector2i(x, y), 1.0e9)
	var wall_hp := t.barrier_fraction(1)
	var w := _supernova([_entry("Longer Arms"), _entry("Longer Arms"), _entry("Longer Arms"), _entry("Longer Arms"), _entry("Longer Arms")])
	_bomb(w).arm_length_px = 300.0
	_bomb(w).dirt_damage = 1.0e6
	var b := Bomb.new()
	b.setup(t, Vector2(16, 1240), _bomb(w))
	root.add_child(b)
	b.explode()
	check("the cross clears dirt on its own side of the barrier", not t.is_dirt(Vector2i(0, 39)))
	check("the barrier is unharmed and shields what is below it", t.barrier_alive(1) and is_equal_approx(t.barrier_fraction(1), wall_hp) \
		and t.is_dirt(Vector2i(0, 41)))
	_clear()


func _test_no_leaks() -> void:
	var w := _supernova([_entry("Longer Arms"), _entry("Star Burst")])
	var base := _def().behavior as BombBehavior
	check("bomb.tres is untouched", not base.cross and not base.end_blasts and is_equal_approx(base.arm_length_px, 96.0) \
		and is_equal_approx(base.arm_width_px, 24.0))
	check("the equipped copy kept its upgrades", w != null and _bomb(w).end_blasts)
