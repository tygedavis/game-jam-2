extends SceneTree
## Headless tests for the Sfx autoload, its sound library, and the dirt-break hook.
## Run: godot --headless --path . --script tests/sfx_test.gd

const SFX_SCRIPT := preload("res://scripts/sfx.gd")

var _failed := false


func _init() -> void:
	await process_frame
	test_shipped_library_is_valid()
	test_validate_catches_bad_entries()
	await test_unknown_and_placeholder_sounds()
	await test_min_interval_throttles()
	await test_clips_are_silenced_when_headless()
	test_tile_broken_fires_for_player_only()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func _def(sound: StringName, interval := 0.0, clips: Array[AudioStream] = []) -> SfxDef:
	var d := SfxDef.new()
	d.name = sound
	d.min_interval = interval
	d.streams = clips
	return d


func _make_sfx(sounds: Array[SfxDef]) -> Node:
	var lib := SfxLibrary.new()
	lib.sounds = sounds
	var sfx: Node = SFX_SCRIPT.new()
	sfx.library = lib
	root.add_child(sfx)
	return sfx


func test_shipped_library_is_valid() -> void:
	var lib := load(SFX_SCRIPT.LIBRARY_PATH) as SfxLibrary
	_check("library: loads", lib != null)
	if lib == null:
		return
	_check("library: no validation errors", lib.validate().is_empty())
	var buses_ok := true
	for d in lib.sounds:
		buses_ok = buses_ok and AudioServer.get_bus_index(d.bus) >= 0
	_check("library: every sound's bus exists in default_bus_layout.tres", buses_ok)
	var names := lib.sounds.map(func(d: SfxDef) -> StringName: return d.name)
	_check("library: has dirt_break", names.has(&"dirt_break"))
	_check("library: has the default weapon fire_sound", names.has(WeaponDef.new().fire_sound))
	_check("buses: Music and SFX exist", AudioServer.get_bus_index(&"Music") >= 0 and AudioServer.get_bus_index(&"SFX") >= 0)


func test_validate_catches_bad_entries() -> void:
	var lib := SfxLibrary.new()
	lib.sounds = [_def(&"a"), _def(&"a"), _def(&""), null]
	_check("validate: duplicate, empty and null entries all reported", lib.validate().size() == 3)


func test_unknown_and_placeholder_sounds() -> void:
	var sfx := _make_sfx([_def(&"placeholder")])
	await process_frame
	_check("unknown sound: rejected without crashing", sfx.play(&"nope") == false and sfx.play(&"nope") == false)
	_check("placeholder (no clips): known", sfx.has_sound(&"placeholder"))
	_check("placeholder (no clips): accepted but not audible", sfx.play(&"placeholder") and not sfx.is_audible(&"placeholder"))
	sfx.free()


func test_min_interval_throttles() -> void:
	var sfx := _make_sfx([_def(&"fast", 10.0), _def(&"free")])
	await process_frame
	_check("min_interval: first play accepted", sfx.play(&"fast"))
	_check("min_interval: immediate repeat ignored", not sfx.play(&"fast"))
	_check("min_interval: 0 never throttles", sfx.play(&"free") and sfx.play(&"free"))
	sfx.free()


func test_clips_are_silenced_when_headless() -> void:
	var wav := AudioStreamWAV.new()
	wav.data = PackedByteArray([0, 0, 0, 0])
	var sfx := _make_sfx([_def(&"beep", 0.0, [wav, null])])
	await process_frame
	_check("clips: a null (missing) clip is skipped, the rest load", sfx.is_audible(&"beep"))
	var player: AudioStreamPlayer = sfx.get_node("beep")
	_check("clips: HeadlessAudio cleared the stream in headless mode", player.stream == null)
	_check("clips: play() is accepted and plays nothing", sfx.play(&"beep") and not player.playing)
	sfx.free()


func test_tile_broken_fires_for_player_only() -> void:
	var terrain := Terrain.new()
	terrain.profile = TerrainProfile.new()
	root.add_child(terrain)
	var broken: Array[Vector2i] = []
	terrain.tile_broken.connect(func(cell: Vector2i) -> void: broken.append(cell))
	var cell := Vector2i(3, 2)
	var hp := terrain.max_hp(cell.y)
	terrain.damage(cell, hp * 0.5, true)
	_check("tile_broken: not fired on partial damage", broken.is_empty())
	terrain.damage(cell, hp, true)
	terrain.damage(cell, hp, true)
	_check("tile_broken: fired once when the player breaks a tile", broken == [cell])
	terrain.damage(Vector2i(4, 2), 1.0e30)
	_check("tile_broken: not fired for enemy digging", broken.size() == 1)
	terrain.free()
