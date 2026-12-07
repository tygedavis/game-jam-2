extends SceneTree
## Headless tests: every gem on the run's Terrain has its art (sprite, crack stages, shards),
## and the crack-stage sheet splits into whole square frames.
## Run: godot --headless --path . --script tests/gem_art_test.gd

var _failed := false


func _init() -> void:
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var terrain := main.find_child("Terrain") as Terrain
	_check("main.tscn has a Terrain with gems", terrain != null and not terrain.gem_defs.is_empty())
	if terrain:
		var names := {}
		for def in terrain.gem_defs:
			_check_gem(def)
			names[def.display_name] = true
		_check("gem names are unique", names.size() == terrain.gem_defs.size())
	main.free()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func _check_gem(def: GemDef) -> void:
	var n := def.display_name
	_check(n + " has a sprite", def.sprite != null)
	_check(n + " has a fracture sheet", def.fracture_sheet != null)
	_check(n + " has at least 2 crack stages", def.fracture_frames >= 2)
	if def.fracture_sheet and def.fracture_frames > 0:
		var w := def.fracture_sheet.get_width()
		var h := def.fracture_sheet.get_height()
		_check(n + " fracture sheet splits into whole frames", w % def.fracture_frames == 0)
		_check(n + " fracture frames are square", w / def.fracture_frames == h)
	_check(n + " has 3 shards", def.shards.size() == 3)
	_check(n + " shards are all set", def.shards.all(func(t: Texture2D) -> bool: return t != null))
