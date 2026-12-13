extends SceneTree
## Headless tests for saves made before the drill upgrade items were removed (#124). Those saves
## hold "unlocked" and "item_levels" for Sharp Tip, Turbo Tread and Fast Gears. They must load
## without errors, keep their money, and lose the item data on the next save.
## (Shop unlocks since #61 use "kind/id" keys, so old bare item ids never count.)
## Run: godot --headless --path . --script tests/old_item_save_test.gd

const TEST_PATH := "user://old_item_save_test.json"
const OLD_SAVE := {"money": 145, "unlocked": ["sharp_tip", "turbo_tread", "fast_gears"],
	"item_levels": {"sharp_tip": 3, "turbo_tread": 1, "fast_gears": 5}}

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _save() -> Node:
	var s = load("res://scripts/save.gd").new()
	s.path = TEST_PATH
	return s


func _write(text: String) -> void:
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _cleanup() -> void:
	for p in [TEST_PATH, TEST_PATH + ".bad", TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _initialize() -> void:
	_cleanup()
	_test_old_save_loads()
	_test_old_save_with_bad_item_fields()
	_cleanup()
	quit(1 if _failed else 0)


func _test_old_save_loads() -> void:
	_write(JSON.stringify(OLD_SAVE))
	var s = _save()
	s.load_game()
	check("old save: money kept", s.money == 145)
	check("old save: not quarantined", not FileAccess.file_exists(TEST_PATH + ".bad"))
	check("old save: bare item ids are dropped from unlocked", s.unlocked.is_empty() and s.get("item_levels") == null)
	s.bank(5)
	var data = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	check("next save: money written", data is Dictionary and int(data["money"]) == 150)
	check("next save: item data dropped", data is Dictionary and data.get("unlocked") == [] and not data.has("item_levels"))
	var s2 = _save()
	s2.load_game()
	check("round-trip money", s2.money == 150)
	s.free()
	s2.free()


## Whatever shape the old item fields have, they are ignored and money still loads.
func _test_old_save_with_bad_item_fields() -> void:
	_write(JSON.stringify({"money": 20, "unlocked": 5, "item_levels": [1, "x", null]}))
	var s = _save()
	s.load_game()
	check("bad item fields: money kept", s.money == 20)
	check("bad item fields: not quarantined", not FileAccess.file_exists(TEST_PATH + ".bad"))
	s.free()
