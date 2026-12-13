extends SceneTree
## Headless tests for the developer panel: opening and closing, pausing, toggles, status line,
## run-only controls, and cleanup. Uses the panel DevMode adds to itself on startup.
## Run: godot --headless --path . --script tests/dev_panel_test.gd

const PANEL := "res://scripts/dev/dev_panel.gd"

var _failed := false
var _dev: Node
var _panel: Node


func _check(test_name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + test_name)
	if not ok:
		_failed = true


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


func _init() -> void:
	await process_frame
	_dev = root.get_node("DevMode")
	_panel = _dev.get_node_or_null("DevPanel")
	_check("panel: DevMode added it on startup", _panel != null)
	if _panel == null:
		quit(1)
		return
	test_open_and_close()
	test_keys()
	test_toggles_and_status()
	test_money_toggle()
	await test_perf_overlay()
	test_run_only_controls_without_a_run()
	await test_run_controls_with_a_run()
	test_freed_while_open_unpauses()
	test_does_not_repause_after_the_other_pauser_let_go()
	await test_controls_disable_when_the_run_ends()
	await test_backtick_works_with_the_shop_open()
	await test_shop_money_refreshes_when_infinite_money_toggles()
	quit(1 if _failed else 0)


func test_open_and_close() -> void:
	paused = false
	_panel.set_open(true)
	_check("open: shows and pauses", _panel.is_open() and paused)
	_panel.set_open(false)
	_check("close: hides and unpauses", not _panel.is_open() and not paused)
	paused = true # something else (e.g. the results screen) already paused the game
	_panel.set_open(true)
	_panel.set_open(false)
	_check("close: leaves the game paused when it was already paused", paused)
	paused = false


func test_keys() -> void:
	_panel._input(_key(KEY_QUOTELEFT))
	_check("key: backtick opens", _panel.is_open())
	_panel._input(_key(KEY_QUOTELEFT))
	_check("key: backtick closes", not _panel.is_open())
	_panel.set_open(true)
	_panel._input(_key(KEY_ESCAPE))
	_check("key: Esc closes", not _panel.is_open())
	_panel._input(_key(KEY_ESCAPE))
	_check("key: Esc does nothing when closed", not _panel.is_open())
	paused = false


func test_toggles_and_status() -> void:
	_panel.controls["invincible"].button_pressed = true
	_check("toggle: invincible flips DevMode", _dev.invincible)
	_check("status: label shows it", _panel.controls["status"].text == "DEV: invincible"
		and _panel.controls["status"].visible)
	_panel.controls["invincible"].button_pressed = false
	_check("status: hidden again when nothing is on", not _panel.controls["status"].visible)
	_panel.controls["noclip"].button_pressed = true
	_panel.controls["spawning_paused"].button_pressed = true
	_check("toggle: noclip and spawn pause flip DevMode", _dev.noclip and _dev.spawning_paused)
	_panel.controls["noclip"].button_pressed = false
	_panel.controls["spawning_paused"].button_pressed = false
	_panel.controls["show_chests"].button_pressed = true
	_check("toggle: show chests flips DevMode", _dev.show_chests)
	_panel.controls["show_chests"].button_pressed = false
	_check("toggle: show chests off again", not _dev.show_chests)


func test_money_toggle() -> void:
	var save: Node = root.get_node("Save")
	_panel.controls["infinite_money"].button_pressed = true
	_check("money: toggle starts the save sandbox", save.sandbox and _dev.infinite_money)
	_panel.controls["infinite_money"].button_pressed = false
	_check("money: toggle off leaves it", not save.sandbox)


func test_perf_overlay() -> void:
	var overlay: Control = _panel.perf_overlay
	var toggle: CheckButton = _panel.controls["perf_overlay"]
	_check("perf: off by default", not _dev.perf_overlay and not toggle.button_pressed and not overlay.visible)
	toggle.button_pressed = true
	_check("perf: toggle flips DevMode and shows the overlay", _dev.perf_overlay and overlay.visible)
	var text: String = overlay.text()
	_check("perf: overlay lists the stats", text.contains("FPS") and text.contains("Frame") and text.contains("Physics")
		and text.contains("Draw calls") and text.contains("Static mem") and text.contains("Nodes")
		and text.contains("Orphans") and text.contains("Enemies"))
	_check("perf: not in the cheat status line", _panel.controls["status"].text == "" and not _panel.controls["status"].visible)
	_panel.set_open(true)
	_panel.set_open(false)
	_check("perf: stays visible after the panel closes", overlay.visible)
	_panel.set_open(true)
	overlay._label.text = ""
	await create_timer(0.4, true).timeout
	_check("perf: keeps updating while the panel has the game paused", paused and overlay.text().contains("FPS"))
	_panel.set_open(false)
	_dev.set_flag(&"perf_overlay", false)
	_check("perf: checkbox follows DevMode", not toggle.button_pressed and not overlay.visible)
	toggle.button_pressed = true
	toggle.button_pressed = false
	_check("perf: toggling off hides it", not _dev.perf_overlay and not overlay.visible)
	paused = false


func test_run_only_controls_without_a_run() -> void:
	_panel.set_open(true)
	_check("no run: skip and kill are disabled", _panel.controls["skip_down"].disabled
		and _panel.controls["skip_up"].disabled
		and _panel.controls["kill"].disabled and _panel.controls["upgrade"].disabled)
	_panel.set_open(false)


func test_run_controls_with_a_run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	_panel.set_open(true)
	_check("run: controls enabled", not _panel.controls["skip_down"].disabled
		and not _panel.controls["upgrade"].disabled)
	_panel.controls["skip_down"].pressed.emit()
	_check("run: Skip layer down breaks barrier 1", not main.terrain.barrier_alive(1))
	_check("run: no Give item row (drill upgrade items removed, #124)",
		not _panel.controls.has("give") and not _panel.controls.has("item_list"))
	var drill_list: OptionButton = _panel.controls["drill_upgrade_list"]
	_check("run: drill upgrade list is every drill upgrade", drill_list.item_count == DrillUpgrade.all().size() and drill_list.item_count >= 1)
	var power: float = main.drill.dig_power()
	drill_list.select(0)
	_panel.controls["upgrade_drill"].pressed.emit()
	_check("run: Upgrade drill raises dig power", main.drill.dig_power() > power)
	_check("run: the list shows the new stack count", drill_list.get_item_text(0).contains("(1/"))
	var weapons := WeaponCatalog.all()
	_check("run: weapon list is the weapon catalog", _panel.controls["weapon_list"].item_count == weapons.size())
	_panel.controls["weapon_list"].select(weapons.find(load("res://data/weapons/flamethrower.tres")))
	_panel.controls["equip"].pressed.emit()
	_check("run: Equip puts the selected weapon on the drill", main.drill.secondary != null and main.drill.secondary.def.id() == "flamethrower")
	var fixture_def: WeaponDef = preload("res://tests/fixtures/upgrade_fixtures.gd").def()
	DevActions.equip_weapon(main, fixture_def)
	_panel._fill_upgrades()
	var upgrades: OptionButton = _panel.controls["upgrade_list"]
	_check("run: upgrade list shows the secondary's paths", upgrades.item_count == 2 and upgrades.get_item_text(0).begins_with("Path"))
	upgrades.select(1)
	_panel.controls["upgrade"].pressed.emit()
	_check("run: Upgrade secondary applies the selected path", main.drill.secondary.path == fixture_def.upgrade_paths[1])
	_check("run: upgrade list then shows the path's pool and the switch", upgrades.item_count == fixture_def.upgrade_paths[1].pool.size() + 1 \
		and upgrades.get_item_text(upgrades.item_count - 1).begins_with("Switch to"))
	_panel.set_open(false)
	main.queue_free()
	await process_frame


func test_freed_while_open_unpauses() -> void:
	paused = false
	var extra: Node = load(PANEL).new()
	root.add_child(extra)
	extra.set_open(true)
	_check("cleanup: second panel paused the tree", paused)
	extra.free()
	_check("cleanup: freeing an open panel unpauses the tree", not paused)


## Something else (the return prompt, the results screen) paused the game; the panel opens on top of
## it; that other thing unpauses (Esc on the prompt, Space or Return on the results screen); closing
## the panel must not pause the game again.
func test_does_not_repause_after_the_other_pauser_let_go() -> void:
	paused = true
	_panel.set_open(true)
	paused = false
	_panel.set_open(false)
	_check("pause: closing the panel does not re-pause after the other pauser let go", not paused)
	var extra: Node = load(PANEL).new()
	root.add_child(extra)
	paused = true
	extra.set_open(true)
	paused = false
	extra.free()
	_check("pause: freeing an open panel does not re-pause either", not paused)
	paused = false


## The run ends (scene change) while the panel is open: Skip/Kill/Give must switch off.
func test_controls_disable_when_the_run_ends() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	_panel.set_open(true)
	_check("run ends: controls enabled while the run exists", not _panel.controls["skip_down"].disabled)
	main.free()
	_check("run ends: controls disabled the moment the run goes away",
		_panel.controls["skip_down"].disabled
		and _panel.controls["kill"].disabled)
	_panel.set_open(false)
	paused = false


## (Loaded by path: naming ShopMenu would compile this test before the autoloads exist.)
func _shop() -> Node:
	var shop: Node = load("res://scripts/shop_menu.gd").new()
	root.add_child(shop)
	shop.open()
	return shop


## The shop swallows key presses, but the panel (infinite money is used in the shop) must still open.
func test_backtick_works_with_the_shop_open() -> void:
	var shop := _shop()
	root.push_input(_key(KEY_QUOTELEFT))
	_check("shop: backtick still opens the panel while the shop is open", _panel.is_open())
	_panel.set_open(false)
	root.push_input(_key(KEY_ESCAPE))
	_check("shop: Esc still closes the shop", not shop.visible)
	shop.free()
	paused = false


func test_shop_money_refreshes_when_infinite_money_toggles() -> void:
	var shop := _shop()
	_panel.controls["infinite_money"].button_pressed = true
	_check("shop: open shop shows the sandbox wallet", shop._title.text.contains(str(root.get_node("Save").SANDBOX_MONEY)))
	_panel.controls["infinite_money"].button_pressed = false
	_check("shop: and the real wallet again afterwards", not shop._title.text.contains(str(root.get_node("Save").SANDBOX_MONEY)))
	shop.free()
