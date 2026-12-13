extends SceneTree
## Headless tests for the owner's shop screen (#61): it lists unlocks for chests and buys them.
## Primary weapon rows (#58) are tested in primary_weapons_test.gd.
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
	_test_row_text()
	_test_buying()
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
	check("one row per thing for sale", menu._box.get_child_count() == ShopCatalog.all().size() and not _nothing_label(menu))
	check("title shows the wallet", menu._title.text.contains("Money:"))
	menu._input(_space_event())
	check("Space hides the menu", not menu.visible)
	check("Space emits closed", closed_count[0] == 1)
	menu.open()
	menu.close()
	check("close hides", not menu.visible)
	menu.free()


func _test_row_text() -> void:
	var bomb: WeaponDef = load("res://data/weapons/bomb.tres")
	var locked: String = _shop_script.row_text(bomb, false)
	check("row names the kind and the weapon", locked.begins_with("Weapon: Bomb"))
	check("locked row shows the price", locked.contains("Cost %d" % bomb.unlock_cost))
	var owned: String = _shop_script.row_text(bomb, true)
	check("owned row says Owned, no price", owned.contains("Owned") and not owned.contains("Cost"))
	var dig: String = _shop_script.row_text(load("res://data/drill_upgrades/dig_power.tres"), false)
	check("drill upgrade row", dig.begins_with("Drill: Harder Bit"))


## Buying through the real Save autoload; its state and file are put back afterwards.
func _test_buying() -> void:
	var save = root.get_node("Save")
	var had_file := FileAccess.file_exists(save.path)
	var saved_text := FileAccess.get_file_as_string(save.path) if had_file else ""
	var old := {"money": save.money, "unlocked": save.unlocked.duplicate(), "primary": save.primary}
	save.money = 0
	save.unlocked = []
	save.primary = ""
	var menu = _shop_script.new()
	root.add_child(menu)
	menu.open()
	var first: Resource = load("res://data/weapons/bomb.tres")
	check("rows are disabled without money (the equipped starter too)", menu._box.get_children().all(func(b: Button) -> bool: return b.disabled))
	save.money = ShopCatalog.cost(first)
	menu._buy(menu._items.find(first))
	check("clicking a row buys it", save.is_unlocked(first) and save.money == 0)
	menu.free()
	save.money = old["money"]
	save.unlocked = old["unlocked"]
	save.primary = old["primary"]
	if had_file:
		var f := FileAccess.open(save.path, FileAccess.WRITE)
		f.store_string(saved_text)
	elif FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
