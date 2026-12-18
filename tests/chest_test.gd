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
	_test_mixed_offer()
	_test_no_paths_offers_only_secondaries()
	_test_apply_picks()
	_test_switch_from_a_chest()
	_test_drill_upgrade_offers()
	await _test_in_a_run()
	quit(1 if _failed else 0)


func _terrain(seed_value: int, chance := 0.01) -> Terrain:
	var t := Terrain.new()
	t.profile = TerrainProfile.new()
	t.gem_chance = 0.0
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


## With a secondary, every chest draws 3 options at random from its upgrades and the other
## secondaries; an upgrade may or may not be among them (Tyge, 2026-12-11).
func _test_mixed_offer() -> void:
	var d := _drill()
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	d.equip(flame)
	d.secondary.apply(flame.upgrade_paths[1]) # Volcano: its pool upgrades + switch to Dragon
	var secondaries := ChestOffer.catalog_secondaries()
	var candidates := d.secondary.upgrade_candidates()
	check("upgrade candidates are the path's pool plus the other path", candidates.size() == flame.upgrade_paths[1].pool.size() + 1 \
		and candidates.has(flame.upgrade_paths[0]) and flame.upgrade_paths[1].pool.has(candidates[0]))
	var with_upgrade := 0
	var without_upgrade := 0
	for seed_value in 60:
		var offer := ChestOffer.build(d.secondary, secondaries, _rng(seed_value))
		if offer.kind != ChestOffer.KIND_MIXED or offer.options.size() != 3 or offer.options.has(flame):
			check("every chest offers 3 options, never the equipped weapon (seed %d)" % seed_value, false)
			break
		var unique := {}
		for o in offer.options:
			unique[o] = true
		if unique.size() != 3:
			check("offered options are all different (seed %d)" % seed_value, false)
			break
		if offer.options.any(func(o: Resource) -> bool: return not o is WeaponDef):
			with_upgrade += 1
		else:
			without_upgrade += 1
	check("some chests include an upgrade", with_upgrade > 0)
	check("some chests offer no upgrade at all", without_upgrade > 0)
	var labels := ChestOffer.build(d.secondary, secondaries, _rng(1)).labels(d.secondary)
	check("a Keep option is always last", labels.size() == 4 and labels[-1].begins_with("Keep"))
	var first := ChestOffer.new()
	first.kind = ChestOffer.KIND_MIXED
	d.equip(flame)
	first.options = d.secondary.upgrade_candidates()
	check("before a path is chosen, the candidates are the paths", first.options == Array(flame.upgrade_paths, TYPE_OBJECT, "Resource", null))
	d.free()


func _test_no_paths_offers_only_secondaries() -> void:
	var d := _drill()
	var pathless := (load("res://data/weapons/bomb.tres") as WeaponDef).duplicate() as WeaponDef
	pathless.upgrade_paths = [] as Array[UpgradePath] # whatever has paths today, this one has none
	d.equip(pathless)
	var offer := ChestOffer.build(d.secondary, ChestOffer.catalog_secondaries(), _rng(3))
	check("a secondary with no paths gets only other secondaries", offer.options.all(func(o: Resource) -> bool: return o is WeaponDef) \
		and not offer.options.has(d.secondary.def) and not offer.options.is_empty())
	check("replace options say what they replace", offer.labels(d.secondary)[0].begins_with("Replace with"))
	d.free()


func _test_apply_picks() -> void:
	var d := _drill()
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	d.equip(flame)
	var offer := ChestOffer.new()
	offer.kind = ChestOffer.KIND_MIXED
	offer.options = [flame.upgrade_paths[1], load("res://data/weapons/bomb.tres")] as Array[Resource]
	var before := d.secondary
	check("Keep changes nothing", not offer.apply(d, 2) and d.secondary == before and d.secondary.path == null)
	check("picking a path applies it", offer.apply(d, 0) and d.secondary.path == flame.upgrade_paths[1])
	check("replace equips the new secondary", offer.apply(d, 1) and d.secondary.def.id() == "bomb")
	d.equip(flame)
	check("the old secondary's upgrades are gone", d.secondary.path == null)
	d.free()


func _test_switch_from_a_chest() -> void:
	var d := _drill()
	var flame: WeaponDef = load("res://data/weapons/flamethrower.tres")
	d.equip(flame)
	var dragon := flame.upgrade_paths[0]
	d.secondary.apply(dragon)
	d.secondary.apply(dragon.pool[0])
	var offer := ChestOffer.new()
	offer.kind = ChestOffer.KIND_MIXED
	offer.options = [dragon.pool[0], flame.upgrade_paths[1]] as Array[Resource]
	check("switch options say they start over", offer.labels(d.secondary)[1].contains("switch to") \
		and offer.labels(d.secondary)[1].contains("level 1"))
	check("picking the switch moves to the other path", offer.apply(d, 1) and d.secondary.path == flame.upgrade_paths[1])
	check("the switched-to path starts at level 1", d.secondary.taken.size() == 1 and d.secondary.stacks_of(dragon.pool[0]) == 0)
	d.free()


## Drill upgrades (#124) join the chest pool while under their cap, apply to the drill, and only
## raise dig power.
func _test_drill_upgrade_offers() -> void:
	var d := _drill()
	var dig: DrillUpgrade = load("res://data/drill_upgrades/dig_power.tres")
	check("data: the dig power upgrade is found by DrillUpgrade.all()", DrillUpgrade.all().has(dig))
	var secondaries := ChestOffer.catalog_secondaries()
	var with_dig := [0, 0] # [offers with no secondary, offers with a secondary]
	for seed_value in 60:
		if ChestOffer.build(null, secondaries, _rng(seed_value), d.available_upgrades([dig])).options.has(dig):
			with_dig[0] += 1
	d.equip(load("res://data/weapons/flamethrower.tres"))
	for seed_value in 60:
		if ChestOffer.build(d.secondary, secondaries, _rng(seed_value), d.available_upgrades([dig])).options.has(dig):
			with_dig[1] += 1
	check("offered sometimes, not always, with no secondary", with_dig[0] > 0 and with_dig[0] < 60)
	check("offered sometimes, not always, with a secondary", with_dig[1] > 0 and with_dig[1] < 60)
	check("not offered when not passed in", not ChestOffer.build(d.secondary, secondaries, _rng(1)).options.has(dig))

	var offer := ChestOffer.new()
	offer.options = [dig] as Array[Resource]
	check("title is generic when a drill upgrade is offered", offer.title() == "Chest: choose one")
	var labels := offer.labels(d.secondary, d)
	check("label names the drill and the next stack", labels[0].begins_with("Drill: %s (1/%d)" % [dig.display_name, dig.max_stacks]))
	var power := d.dig_power()
	var damage := d.attack_damage
	var interval := d.attack_interval
	check("picking it applies", offer.apply(d, 0))
	check("dig power goes up by its percent", is_equal_approx(d.dig_power(), power * (1.0 + dig.dig_power_percent)))
	check("attacks are unchanged", d.attack_damage == damage and d.attack_interval == interval)
	offer.apply(d, 0)
	check("stacks add up, not compound", is_equal_approx(d.dig_power(), power * (1.0 + 2.0 * dig.dig_power_percent)))
	for i in dig.max_stacks:
		offer.apply(d, 0)
	check("stops at its cap", d.stacks_of_upgrade(dig) == dig.max_stacks and not offer.apply(d, 0))
	check("a capped upgrade is no longer available", d.available_upgrades([dig]).is_empty())
	var fresh := Drill.new()
	check("a new drill (next run) starts without it", fresh.upgrades.is_empty())
	fresh.free()
	d.free()


func _test_in_a_run() -> void:
	paused = false
	var save = root.get_node("Save")
	var old_unlocked: Array = save.unlocked
	save.unlocked = [] # nothing bought: no chests at all (#61)
	var empty_run: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(empty_run)
	await process_frame
	check("run: nothing bought, so no chests spawn", empty_run.terrain.chest_chance == 0.0)
	empty_run.free()
	var bomb: WeaponDef = load("res://data/weapons/bomb.tres")
	save.unlocked = [ShopCatalog.key(bomb)] # only the bomb bought
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var t: Terrain = main.terrain
	check("run: something bought, so chests spawn", t.chest_chance > 0.0)
	t.gem_chance = 0.0
	t.chest_chance = 1.0 # every tile holds a chest
	t.carve(Rect2i(0, 5, 1, 3))
	var cell := Vector2i(0, 6)
	main.drill.position = (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
	main.drill.set_physics_process(false)
	await process_frame
	var menu: ChestMenu = main._chest_menu
	check("run: touching a dug-out chest opens the chest menu", menu.is_open() and paused)
	var options: Array[Resource] = main._chest_offer.options
	var weapon_at := options.find_custom(func(o: Resource) -> bool: return o is WeaponDef)
	check("run: no secondary yet, so it offers secondaries (and maybe a drill upgrade)", weapon_at >= 0
		and options.all(func(o: Resource) -> bool: return o is WeaponDef or o is DrillUpgrade) and menu.buttons.size() == options.size())
	check("run: only what was bought is offered", options.size() == 1 and options[0] == bomb)
	check("run: the chest is marked opened", not t.chest_exposed(cell))
	menu.buttons[weapon_at].pressed.emit()
	check("run: picking equips a secondary and resumes", main.drill.secondary != null and not paused and not menu.is_open())
	var dev := root.get_node("DevMode")
	check("run: buried chests hidden by default", not t.reveal_buried_chests)
	dev.set_flag(&"show_chests", true)
	check("run: the dev toggle reveals buried chests", t.reveal_buried_chests)
	dev.set_flag(&"show_chests", false)
	check("run: and hides them again", not t.reveal_buried_chests)
	main.queue_free()
	await process_frame
	save.unlocked = old_unlocked
