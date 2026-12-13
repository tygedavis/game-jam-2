extends SceneTree
## Headless tests for buying and equipping primary weapons at the shop (#58): the catalog, the
## saved choice, the shop rows and clicks, the Spread Gun, and a run starting with the chosen gun.
## Run: godot --headless --path . --script tests/primary_weapons_test.gd

const TEST_PATH := "user://primary_weapons_test.json"

var _failed := false
var _basic: WeaponDef
var _spread: WeaponDef
var _rapid: WeaponDef


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _init() -> void:
	await process_frame # autoloads are registered by now
	_basic = load("res://data/weapons/basic_gun.tres")
	_spread = load("res://data/weapons/spread_gun.tres")
	_rapid = load("res://data/weapons/rapid_gun.tres")
	_cleanup()
	_test_catalog()
	_test_save()
	_test_persistence()
	_test_spread_gun()
	_test_rapid_gun()
	await _with_real_save(_test_shop)
	await _with_real_save(_test_run)
	_cleanup()
	quit(1 if _failed else 0)


func _save() -> Node:
	var s = load("res://scripts/save.gd").new()
	s.path = TEST_PATH
	return s


func _cleanup() -> void:
	for p in [TEST_PATH, TEST_PATH + ".bad", TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _test_catalog() -> void:
	var primaries := ShopCatalog.primaries()
	check("the shop lists every primary, the starter first, then by price",
		primaries == ([_basic, _spread, _rapid] as Array[WeaponDef]))
	check("primaries come first in the shop", ShopCatalog.all().slice(0, 3) == [_basic, _spread, _rapid])
	check("the Basic Gun is the starter (price 0)", ShopCatalog.is_starter(_basic) and ShopCatalog.cost(_basic) == 0)
	check("bought primaries have a price", ShopCatalog.cost(_spread) > 0 and ShopCatalog.cost(_rapid) > 0)
	check("primary keys use the weapon prefix", ShopCatalog.key(_spread) == "weapon/spread_gun")
	var chest := ShopCatalog.chest_items()
	check("chests never offer primaries", not chest.any(ShopCatalog.is_primary))
	check("chests still offer secondaries and drill upgrades",
		chest.has(load("res://data/weapons/bomb.tres")) and chest.has(load("res://data/drill_upgrades/dig_power.tres")))
	check("the new guns are primaries", _spread.slot == WeaponDef.SLOT_PRIMARY and _rapid.slot == WeaponDef.SLOT_PRIMARY)


func _test_save() -> void:
	var s = _save()
	check("fresh: the starter is owned", s.is_unlocked(_basic) and not s.can_unlock(_basic))
	check("fresh: other primaries are not", not s.is_unlocked(_spread) and not s.is_unlocked(_rapid))
	check("fresh: the starter is equipped", s.equipped_primary() == _basic)
	check("can't equip a primary that wasn't bought", not s.equip_primary(_spread) and s.equipped_primary() == _basic)
	check("can't equip a secondary", not s.equip_primary(load("res://data/weapons/bomb.tres")))
	s.money = _spread.unlock_cost
	check("buying a primary works at its price", s.unlock(_spread) and s.money == 0)
	check("a bought primary can be equipped", s.equip_primary(_spread) and s.equipped_primary() == _spread)
	check("switching back to the starter works", s.equip_primary(_basic) and s.equipped_primary() == _basic)
	s.equip_primary(_spread)
	s.primary = "no_such_gun"
	check("an unknown saved primary falls back to the starter", s.equipped_primary() == _basic)
	s.primary = "rapid_gun"
	check("an unowned saved primary falls back to the starter", s.equipped_primary() == _basic)
	s.equip_primary(_spread)
	s.enter_sandbox()
	s.unlock(_rapid)
	s.equip_primary(_rapid)
	check("sandbox: equipping works", s.equipped_primary() == _rapid)
	s.exit_sandbox()
	check("sandbox: leaving restores the real primary", s.equipped_primary() == _spread and not s.is_unlocked(_rapid))
	s.reset()
	check("New Game: back to the starter", s.equipped_primary() == _basic and s.primary == "")
	s.free()


func _test_persistence() -> void:
	var s = _save()
	s.money = 1000
	s.unlock(_rapid)
	s.equip_primary(_rapid)
	var s2 = _save()
	s2.load_game()
	check("round-trip: the bought primary is owned", s2.is_unlocked(_rapid))
	check("round-trip: the equipped primary is kept", s2.equipped_primary() == _rapid)
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"money": 5, "unlocked": [], "primary": 42}))
	f.close()
	var s3 = _save()
	s3.load_game()
	check("a non-string saved primary is ignored", s3.primary == "" and s3.equipped_primary() == _basic and s3.money == 5)
	for x in [s, s2, s3]:
		x.free()


func _drill() -> Drill:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	root.add_child(t)
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	d.terrain = t
	d.position = Vector2(0, -12)
	root.add_child(d)
	return d


func _shots() -> Array[Node]:
	return root.get_children().filter(func(n: Node) -> bool: return n is Projectile)


func _test_spread_gun() -> void:
	var behavior := _spread.behavior as SpreadShotBehavior
	check("the Spread Gun uses the spread behavior", behavior != null and behavior.pellets == 3)
	var dirs := behavior.directions(Vector2.RIGHT)
	var half := deg_to_rad(behavior.spread_degrees) / 2.0
	check("pellets fan out evenly around the aim", dirs.size() == 3 and dirs[1].is_equal_approx(Vector2.RIGHT)
		and is_equal_approx(dirs[0].angle(), -half) and is_equal_approx(dirs[2].angle(), half))
	var one := SpreadShotBehavior.new()
	one.pellets = 1
	check("one pellet flies straight", one.directions(Vector2(0, 3)) == ([Vector2.DOWN] as Array[Vector2]))
	var drill := _drill()
	drill.equip(_spread)
	var before := _shots().size()
	drill.primary.update(drill, 0.0, true, Vector2.RIGHT)
	var shots := _shots()
	check("one trigger pull fires three pellets", shots.size() == before + 3)
	check("each pellet deals the gun's own damage, not the drill's",
		shots.slice(before).all(func(p: Projectile) -> bool: return is_equal_approx(p.damage, _spread.damage)))
	check("pellets take the gun's color", (shots[-1] as Projectile).color == _spread.color)
	drill.primary.update(drill, 0.1, true, Vector2.RIGHT)
	check("its own cooldown holds the next shot", _shots().size() == before + 3)
	for n in _shots():
		n.free()


func _test_rapid_gun() -> void:
	var drill := _drill()
	drill.equip(_rapid)
	drill.primary.update(drill, 0.0, true, Vector2.RIGHT)
	var cd := drill.primary.limiter as CooldownLimiter
	check("the Rapid Gun keeps its own interval, not the drill's", is_equal_approx(cd.interval, 0.15))
	check("the Rapid Gun fires faster but weaker than the Basic Gun",
		cd.interval < drill.attack_interval and _rapid.damage < drill.attack_damage)
	for n in _shots():
		n.free()


## Runs `test` against the real Save autoload, putting its state and file back afterwards.
func _with_real_save(test: Callable) -> void:
	var save = root.get_node("Save")
	var had_file := FileAccess.file_exists(save.path)
	var saved_text := FileAccess.get_file_as_string(save.path) if had_file else ""
	var old := {"money": save.money, "unlocked": save.unlocked.duplicate(), "primary": save.primary}
	save.money = 0
	save.unlocked = []
	save.primary = ""
	await test.call(save)
	save.money = old["money"]
	save.unlocked = old["unlocked"]
	save.primary = old["primary"]
	if had_file:
		var f := FileAccess.open(save.path, FileAccess.WRITE)
		f.store_string(saved_text)
	elif FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))


## The row for `def`, skipping rows an earlier refresh queued for deletion.
func _button(menu, def: Resource) -> Button:
	var live: Array = menu._box.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	return live[menu._items.find(def)]


func _test_shop(save) -> void:
	var shop_script: GDScript = load("res://scripts/shop_menu.gd")
	var equipped: String = shop_script.row_text(_basic, true, true)
	check("row: the equipped primary says Equipped", equipped.begins_with("Primary: Basic Gun") and equipped.ends_with("Equipped"))
	var locked: String = shop_script.row_text(_spread, false)
	check("row: an unbought primary offers buy and equip with its price",
		locked.contains("Buy and equip") and locked.contains("Cost %d" % _spread.unlock_cost))
	check("row: an owned primary offers Equip", shop_script.row_text(_spread, true).ends_with("Owned   Equip"))
	var menu = shop_script.new()
	root.add_child(menu)
	menu.open()
	check("shop: the equipped starter row is disabled", _button(menu, _basic).disabled)
	check("shop: an unaffordable primary is disabled", _button(menu, _spread).disabled)
	save.money = _spread.unlock_cost
	menu._refresh()
	check("shop: an affordable primary is enabled", not _button(menu, _spread).disabled)
	menu._buy(menu._items.find(_spread))
	check("shop: buying a primary pays for it and equips it",
		save.is_unlocked(_spread) and save.money == 0 and save.equipped_primary() == _spread)
	check("shop: the starter can be equipped again", not _button(menu, _basic).disabled)
	menu._buy(menu._items.find(_basic))
	check("shop: clicking an owned primary equips it for free", save.equipped_primary() == _basic and save.money == 0)
	check("shop: the bought primary now offers Equip", not _button(menu, _spread).disabled
		and _button(menu, _spread).text.ends_with("Owned   Equip"))
	menu.free()


func _test_run(save) -> void:
	save.unlocked = [ShopCatalog.key(_spread)]
	save.primary = "spread_gun"
	var run: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(run)
	await process_frame
	check("run: starts with the primary chosen at the shop", run.drill.primary.def == _spread)
	check("run: a bought primary alone spawns no chests", run.terrain.chest_chance == 0.0)
	run.free()
	save.primary = ""
	var plain: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(plain)
	await process_frame
	check("run: no choice means the Basic Gun", plain.drill.primary.def == _basic)
	plain.free()
