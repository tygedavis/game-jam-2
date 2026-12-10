extends SceneTree
## Headless test: the drill art points right; facing left mirrors it (never upside down), up/down rotate it.
## Run: godot --headless --path . --script tests/drill_facing_test.gd

var _failed := false


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	root.add_child(d)
	_face(d, sprite, Vector2i.RIGHT, 0.0, 1.0, "right: unrotated, not mirrored")
	_face(d, sprite, Vector2i.LEFT, 0.0, -1.0, "left: mirrored, not rotated (so not upside down)")
	_face(d, sprite, Vector2i.DOWN, PI / 2.0, 1.0, "down: rotated a quarter turn")
	_face(d, sprite, Vector2i.UP, -PI / 2.0, 1.0, "up: rotated a quarter turn back")
	d.queue_free()
	quit(1 if _failed else 0)


func _face(d: Drill, sprite: Node2D, facing: Vector2i, rot: float, scale_x: float, label: String) -> void:
	d.facing = facing
	d._update_visuals()
	_check(label, is_equal_approx(sprite.rotation, rot) and is_equal_approx(sprite.scale.x, scale_x))
