extends SceneTree
## Headless tests for #32: designer-editable numbers set to 0 (or negative, or an empty array slot)
## must not divide by zero, give inf/NaN, or crash.
## Run: godot --headless --path . --script tests/zero_values_test.gd

var _failed := false


func _init() -> void:
	test_zero_layer_height()
	test_zero_gem_durability()
	test_gem_weights_and_empty_slots()
	test_zero_attack_interval()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func test_zero_layer_height() -> void:
	var p := TerrainProfile.new()
	p.layer_height = 0
	_check("layer_height 0 is treated as 1 row per layer", p.rows_per_layer() == 1)
	_check("layer_of works with layer_height 0", p.layer_of(5) == 5)
	var t := Terrain.new()
	t.profile = p
	_check("barrier_y works with layer_height 0", t.barrier_y(3) == 3.0 * Terrain.TILE)
	_check("barrier_layer_in_rect works with layer_height 0", t.barrier_layer_in_rect(Rect2(0, 0, 10, 10)) >= -1)
	t.free()


func test_zero_gem_durability() -> void:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	var def := GemDef.new()
	def.durability = 0.0
	t.gem_defs = [def]
	t.gem_chance = 1.0 # every dirt tile hides a gem
	var cell := Vector2i(2, 4)
	_check("test cell holds the zero-durability gem", t.gem_at(cell) == def)
	var f := t.gem_fraction(cell)
	_check("gem_fraction is finite with durability 0", is_finite(f))
	t.damage(cell, 1.0e9, true) # dig the dirt away
	_check("zero-durability gem breaks on the first hit", t.damage(cell, 1.0, true))
	t.free()


func test_gem_weights_and_empty_slots() -> void:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	var good := GemDef.new()
	var negative := GemDef.new()
	negative.weight = -5.0
	t.gem_defs = [null, negative, good]
	t.gem_chance = 1.0
	var all_good := true
	for x in 40:
		if t.gem_at(Vector2i(x, 3)) != good:
			all_good = false
	_check("negative weight and empty slots are never picked, the valid gem always is", all_good)
	t.gem_defs = [negative]
	_check("only a negative-weight gem means no gem", t.gem_at(Vector2i(1, 3)) == null)
	t.free()


func test_zero_attack_interval() -> void:
	var d := Drill.new()
	d.attack_interval = 0.0
	_check("safe_attack_interval never goes below the floor", d.safe_attack_interval() == Drill.MIN_ATTACK_INTERVAL)
	_check("dig_power is finite with attack_interval 0", is_finite(d.dig_power()))
	d.attack_interval = 0.4
	_check("normal attack_interval is unchanged", is_equal_approx(d.safe_attack_interval(), 0.4))
	d.free()
