extends SceneTree
## Headless tests for the owner's shop screen. It sells nothing since the drill upgrade items were
## removed (#124).
## Run: godot --headless --path . --script tests/shop_menu_test.gd

var _failed := false
# Loaded at runtime: shop_menu.gd names the Save autoload, which does not exist yet when this script compiles.
var _shop_script: GDScript


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame # autoloads are registered by now
	_shop_script = load("res://scripts/shop_menu.gd")
	_test_scene_wiring()
	_test_menu_open_close()
	quit(1 if _failed else 0)


## The removed item catalog must not linger on either scene.
func _test_scene_wiring() -> void:
	for path in ["res://scenes/main.tscn", "res://scenes/surface.tscn"]:
		var node: Node = load(path).instantiate()
		check(path + " has no item catalog", node.get("catalog") == null)
		node.free()


func _nothing_label(menu) -> bool:
	for c in menu._box.get_children():
		if c is Label and c.text.contains("Nothing for sale yet"):
			return true
	return false


func _space_event() -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SPACE
	ev.pressed = true
	ev.echo = false
	return ev


func _test_menu_open_close() -> void:
	var menu = _shop_script.new()
	root.add_child(menu)
	var closed_count := [0]
	menu.closed.connect(func(): closed_count[0] += 1)
	menu.open()
	check("opens", menu.visible)
	check("shows Nothing for sale", _nothing_label(menu))
	check("title shows the wallet", menu._title.text.contains("Money:"))
	menu._input(_space_event())
	check("Space hides the menu", not menu.visible)
	check("Space emits closed", closed_count[0] == 1)
	menu.open()
	menu.close()
	check("close hides", not menu.visible)
	menu.free()
