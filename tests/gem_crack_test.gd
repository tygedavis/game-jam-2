extends SceneTree
## Headless tests: gem crack stages follow remaining durability, and an exposed gem shakes when hit.
## Run: godot --headless --path . --script tests/gem_crack_test.gd

var _failed := false


func _init() -> void:
	test_crack_stage_three_frames()
	test_crack_stage_edge_cases()
	test_hit_shakes_gem()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func test_crack_stage_three_frames() -> void:
	_check("untouched gem is whole", GemDef.crack_stage(1.0, 3) == 0)
	_check("lightly dug gem (80%) is still whole", GemDef.crack_stage(0.8, 3) == 0)
	_check("67% is still whole", GemDef.crack_stage(0.67, 3) == 0)
	_check("60% is cracked", GemDef.crack_stage(0.6, 3) == 1)
	_check("34% is cracked", GemDef.crack_stage(0.34, 3) == 1)
	_check("30% is badly cracked", GemDef.crack_stage(0.3, 3) == 2)
	_check("0% is badly cracked (last frame)", GemDef.crack_stage(0.0, 3) == 2)


func test_crack_stage_edge_cases() -> void:
	_check("one frame always shows frame 0", GemDef.crack_stage(0.1, 1) == 0)
	_check("zero frames does not divide by zero", GemDef.crack_stage(0.1, 0) == 0)
	_check("fraction above 1 clamps to whole", GemDef.crack_stage(1.5, 3) == 0)
	_check("negative fraction clamps to last frame", GemDef.crack_stage(-0.5, 3) == 2)
	_check("4 frames: 50% is frame 2", GemDef.crack_stage(0.5, 4) == 2)


func test_hit_shakes_gem() -> void:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	var def := GemDef.new()
	def.durability = 100.0
	t.gem_defs = [def]
	t.gem_chance = 1.0 # every dirt tile hides a gem
	var cell := Vector2i(3, 5)
	_check("test cell holds a gem", t.gem_at(cell) == def)
	_check("buried gem does not shake", t.gem_shake_offset(cell) == Vector2.ZERO)
	t.damage(cell, 1.0e9, true) # dig the dirt away
	_check("gem is exposed", t.gem_exposed(cell))
	_check("exposed, unhit gem does not shake", t.gem_shake_offset(cell) == Vector2.ZERO)
	t.damage(cell, 10.0, true)
	_check("hit gem shakes", t.gem_shake_offset(cell) != Vector2.ZERO)
	var off := t.gem_shake_offset(cell)
	_check("shake is small", absf(off.x) <= t.gem_shake_px + 0.5 and absf(off.y) <= t.gem_shake_px + 0.5)
	t.gem_shake_time = 0.0
	_check("shake can be turned off", t.gem_shake_offset(cell) == Vector2.ZERO)
	t.free()
