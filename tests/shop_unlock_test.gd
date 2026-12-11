extends SceneTree
## Headless tests for shop unlocks in Save and ShopCatalog (#61): what is for sale, buying, the
## starter, and saving/loading unlocks.
## Run: godot --headless --path . --script tests/shop_unlock_test.gd

const TEST_PATH := "user://shop_unlock_test.json"

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _save() -> Node:
	var s = load("res://scripts/save.gd").new()
	s.path = TEST_PATH
	return s


func _cleanup() -> void:
	for p in [TEST_PATH, TEST_PATH + ".bad", TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _initialize() -> void:
	_cleanup()
	_test_catalog()
	_test_buying()
	_test_persistence()
	_cleanup()
	quit(1 if _failed else 0)


func _test_catalog() -> void:
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	var bomb: WeaponDef = load("res://data/weapons/bomb.tres")
	var gun: WeaponDef = load("res://data/weapons/basic_gun.tres")
	var dig: DrillUpgrade = load("res://data/drill_upgrades/dig_power.tres")
	var sale := ShopCatalog.for_sale()
	check("the flamethrower is the starter", ShopCatalog.starts_unlocked(flame))
	check("the starter is not for sale", not sale.has(flame))
	check("other secondaries are for sale", sale.has(bomb) and sale.has(load("res://data/weapons/turret.tres")))
	check("drill upgrades are for sale", sale.has(dig))
	check("primaries are not sold here", not ShopCatalog.all().has(gun))
	check("keys are prefixed by kind", ShopCatalog.key(bomb) == "weapon/bomb" and ShopCatalog.key(dig) == "drill/dig_power")
	check("every item for sale has a price", sale.all(func(r: Resource) -> bool: return ShopCatalog.cost(r) > 0))
	var keys := {}
	for r in ShopCatalog.all():
		keys[ShopCatalog.key(r)] = true
	check("keys are unique", keys.size() == ShopCatalog.all().size())


func _test_buying() -> void:
	var s = _save()
	var bomb: WeaponDef = load("res://data/weapons/bomb.tres")
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	check("fresh: starter unlocked", s.is_unlocked(flame))
	check("fresh: bomb locked", not s.is_unlocked(bomb))
	check("can't buy with no money", not s.can_unlock(bomb) and not s.unlock(bomb))
	check("can't buy the starter", not s.can_unlock(flame))
	s.money = bomb.unlock_cost
	check("buying at the exact price works", s.unlock(bomb))
	check("price paid", s.money == 0)
	check("bomb now unlocked", s.is_unlocked(bomb))
	s.money = 1000
	check("can't buy twice", not s.unlock(bomb) and s.money == 1000)
	check("can't buy something the shop doesn't sell", not s.unlock(load("res://data/weapons/basic_gun.tres")) and s.money == 1000)
	s.free()


func _test_persistence() -> void:
	var s = _save()
	var dig: DrillUpgrade = load("res://data/drill_upgrades/dig_power.tres")
	s.money = 500
	s.unlock(dig)
	var s2 = _save()
	s2.load_game()
	check("round-trip money", s2.money == 500 - dig.unlock_cost)
	check("round-trip unlocks", s2.unlocked == ["drill/dig_power"] and s2.is_unlocked(dig))
	s.free()
	s2.free()

	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"money": 3, "unlocked": ["weapon/bomb", 7, null, "weapon/bomb", "sharp_tip"]}))
	f.close()
	var s3 = _save()
	s3.load_game()
	check("bad entries dropped, duplicates removed", s3.unlocked == ["weapon/bomb"])
	s3.free()
	f = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"money": 3, "unlocked": "weapon/bomb"}))
	f.close()
	var s4 = _save()
	s4.load_game()
	check("wrong type: no unlocks, money kept", s4.unlocked.is_empty() and s4.money == 3)
	s4.free()
