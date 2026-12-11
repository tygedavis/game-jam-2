extends SceneTree
## Headless tests for secondary weapon chests (issue #60): generation, the chest rule, applying
## picks, and opening one in a real run.
## Run: godot --headless --path . --script tests/chest_test.gd

var _failed := false


func check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _initialize() -> void:
	await process_frame
	_test_generation()
	_test_exposing_and_opening()
	_test_first_chest_offers_secondaries()
	_test_upgrades_first_then_upgrade_or_replace()
	_test_no_paths_offers_replace()
	_test_replace_and_keep()
	_test_switch_from_a_chest()
	await _test_in_a_run()
	quit(1 if _failed else 0)


func _terrain(seed_value: int, chance := 0.01) -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
	t.upgrade_chance = 0.0
	t.chest_chance = chance
	root.add_child(t)
	t._seed = seed_value
	return t


func _chests(t: Terrain) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-2, 120):
		for x in range(-60, 60):
			if t.chest_at(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func _drill() -> Drill:
	var d := Drill.new()
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	d.add_child(sprite)
	root.add_child(d)
	d.set_physics_process(false)
	return d


func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func _test_generation() -> void:
	var a := _terrain(1234)
	var b := _terrain(1234)
	var c := _terrain(999)
	var found := _chests(a)
	check("chests are generated", not found.is_empty())
	check("same run seed, same chests", found == _chests(b))
	check("another seed places them differently", found != _chests(c))
	check("never in the sky", found.all(func(cell: Vector2i) -> bool: return cell.y >= 0))
	var none := _terrain(1234, 0.0)
	check("chest_chance 0 means no chests", _chests(none).is_empty())
	var deep := _terrain(1234)
	deep.chest_min_layer = 1
	var rows := deep.profile.layer_height
	check("chest_min_layer keeps the top layer empty", _chests(deep).all(func(cell: Vector2i) -> bool: return cell.y >= rows))
	var crowded := _terrain(1234, 1.0)
	crowded.gem_chance = 0.05
	crowded.gem_defs = [GemDef.new()] as Array[GemDef]
	var overlap := false
	for cell in _chests(crowded):
		overlap = overlap or crowded.gem_at(cell) != null
	check("a gem tile never also holds a chest", not overlap)
	for t in [a, b, c, none, deep, crowded]:
		t.free()


func _test_exposing_and_opening() -> void:
	var t := _terrain(77, 1.0)
	var cell := Vector2i(2, 6)
	check("a buried chest is not exposed", t.chest_at(cell) and not t.chest_exposed(cell))
	var box := Rect2(Vector2(cell) * Terrain.TILE + Vector2(4, 4), Vector2(24, 24))
	check("a buried chest can't be touched", t.chest_touching(box) == null)
	t.damage(cell, 1.0e9)
	check("digging its dirt exposes it", t.chest_exposed(cell))
	check("an exposed chest doesn't block the drill", not t.is_blocked(cell))
	check("touching an exposed chest finds it", t.chest_touching(box) == cell)
	t.open_chest(cell)
	check("an opened chest can't be opened again", not t.chest_exposed(cell) and t.chest_touching(box) == null)
	t.free()


func _test_first_chest_offers_secondaries() -> void:
	var secondaries := ChestOffer.catalog_secondaries()
	check("catalog has at least 3 secondaries to offer", secondaries.size() >= 3)
	var offer := ChestOffer.build(null, secondaries, _rng(5))
	check("no secondary: the chest offers secondaries", offer.kind == ChestOffer.KIND_SECONDARY)
	check("it offers 3 of them", offer.options.size() == mini(3, secondaries.size()))
	var unique := {}
	for o in offer.options:
		unique[o] = true
	check("offered secondaries are all different", unique.size() == offer.options.size())
	check("only secondaries are offered", offer.options.all(func(o: Resource) -> bool: return o is WeaponDef and o.slot == WeaponDef.SLOT_SECONDARY))
	check("choices are deterministic for a seed", ChestOffer.build(null, secondaries, _rng(5)).options == offer.options)
	var d := _drill()
	check("picking one equips it", offer.apply(d, 1) and d.secondary != null and d.secondary.def == offer.options[1])
	d.free()


func _test_upgrades_first_then_upgrade_or_replace() -> void:
	var d := _drill()
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	d.equip(flame)
	var secondaries := ChestOffer.catalog_secondaries()
	var first := ChestOffer.build(d.secondary, secondaries, _rng(1))
	check("first chest with a secondary upgrades it", first.kind == ChestOffer.KIND_UPGRADE)
	check("the first upgrade is the path choice", first.options.size() == 2 and first.options[0] is UpgradePath)
	check("choosing a path applies it", first.apply(d, 0) and d.secondary.path == flame.upgrade_paths[0])
	var second := ChestOffer.build(d.secondary, secondaries, _rng(2))
	check("second chest is also an upgrade, drawn from the path's pool", second.kind == ChestOffer.KIND_UPGRADE \
		and d.secondary.path.pool.has(second.options[0]))
	check("it also offers switching to the other path", second.options.size() == 2 and second.options[1] == flame.upgrade_paths[1] \
		and second.labels(d.secondary)[1].begins_with("Switch to"))
	second.apply(d, 0)
	check("chest upgrades are counted", d.secondary.chest_upgrades == 2)
	var kinds := {}
	for s in 40:
		kinds[ChestOffer.roll_kind(d.secondary, _rng(s))] = true
	check("after that a chest can offer an upgrade or a replace", kinds.has(ChestOffer.KIND_UPGRADE) and kinds.has(ChestOffer.KIND_REPLACE) \
		and not kinds.has(ChestOffer.KIND_SECONDARY))
	d.free()


func _test_no_paths_offers_replace() -> void:
	var d := _drill()
	d.equip(load("res://data/weapons/bomb.tres"))
	var offer := ChestOffer.build(d.secondary, ChestOffer.catalog_secondaries(), _rng(3))
	check("a secondary with nothing to upgrade gets the replace offer", offer.kind == ChestOffer.KIND_REPLACE)
	check("the replace offer leaves out the equipped weapon", not offer.options.has(d.secondary.def) and not offer.options.is_empty())
	var labels := offer.labels(d.secondary)
	check("the replace offer has a Keep option last", labels.size() == offer.options.size() + 1 and labels[-1].begins_with("Keep"))
	d.free()


func _test_replace_and_keep() -> void:
	var d := _drill()
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	d.equip(flame)
	d.secondary.apply(flame.upgrade_paths[1])
	d.secondary.chest_upgrades = ChestOffer.UPGRADE_CHESTS_FIRST
	var offer := ChestOffer.new()
	offer.kind = ChestOffer.KIND_REPLACE
	offer.options = [load("res://data/weapons/bomb.tres")] as Array[Resource]
	var before := d.secondary
	check("Keep changes nothing", not offer.apply(d, 1) and d.secondary == before and d.secondary.path != null)
	check("replace equips the new secondary", offer.apply(d, 0) and d.secondary.def.id() == "bomb")
	d.equip(flame)
	check("the old secondary's upgrades are gone", d.secondary.path == null and d.secondary.chest_upgrades == 0)
	d.free()


func _test_switch_from_a_chest() -> void:
	var d := _drill()
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	d.equip(flame)
	var dragon := flame.upgrade_paths[0]
	d.secondary.apply(dragon)
	d.secondary.apply(dragon.pool[0])
	var offer := ChestOffer.new()
	offer.kind = ChestOffer.KIND_UPGRADE
	offer.options = [dragon.pool[0], flame.upgrade_paths[1]] as Array[Resource]
	check("picking the switch moves to the other path", offer.apply(d, 1) and d.secondary.path == flame.upgrade_paths[1])
	check("the switched-to path starts at level 1", d.secondary.taken.size() == 1 and d.secondary.stacks_of(dragon.pool[0]) == 0)
	d.free()


func _test_in_a_run() -> void:
	paused = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var t: Terrain = main.terrain
	t.gem_chance = 0.0
	t.upgrade_chance = 0.0
	t.chest_chance = 1.0 # every tile holds a chest
	t.carve(Rect2i(0, 5, 1, 3))
	var cell := Vector2i(0, 6)
	main.drill.position = (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
	main.drill.set_physics_process(false)
	await process_frame
	var menu: ChestMenu = main._chest_menu
	check("run: touching a dug-out chest opens the chest menu", menu.is_open() and paused)
	check("run: no secondary yet, so it offers secondaries", menu.title_text().contains("secondary weapon") and menu.buttons.size() >= 2)
	check("run: the chest is marked opened", not t.chest_exposed(cell))
	menu.buttons[0].pressed.emit()
	check("run: picking equips a secondary and resumes", main.drill.secondary != null and not paused and not menu.is_open())
	var dev := root.get_node("DevMode")
	check("run: buried chests hidden by default", not t.reveal_buried_chests)
	dev.set_flag(&"show_chests", true)
	check("run: the dev toggle reveals buried chests", t.reveal_buried_chests)
	dev.set_flag(&"show_chests", false)
	check("run: and hides them again", not t.reveal_buried_chests)
	main.queue_free()
	await process_frame
