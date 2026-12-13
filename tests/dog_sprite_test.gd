extends SceneTree
## Headless tests: the surface dog shows its idle pose when still and its walk cycle when moving.
## Run: godot --headless --path . --script tests/dog_sprite_test.gd

var _failed := false


func _init() -> void:
	await process_frame # autoloads (Save) are ready after the first frame
	var surface: Node2D = load("res://scenes/surface.tscn").instantiate()
	root.add_child(surface)
	var dog: Sprite2D = surface.get_node("Dog")
	var idle := dog.texture
	_check("idle dog starts on one frame", dog.hframes == 1)
	_check("walk sheet is wired up", surface.dog_walk_texture != null)
	surface._set_dog_walking(true)
	_check("walking shows the walk sheet", dog.texture == surface.dog_walk_texture)
	_check("walk sheet is split into 6 frames", dog.hframes == 6)
	surface._set_dog_walking(false)
	_check("stopping shows the idle pose again", dog.texture == idle)
	_check("idle pose is one frame", dog.hframes == 1 and dog.frame == 0)
	surface.free()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true
