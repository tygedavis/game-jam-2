extends Node
## Autoload "Sfx": plays named sound effects from data/sfx_library.tres.
##
##     Sfx.play(&"dirt_break")
##
## Each sound gets one AudioStreamPlayer with an AudioStreamRandomizer, which picks a clip, varies
## pitch and volume, and lets up to max_voices copies overlap. A sound with no clips, or a name that
## isn't in the library, is silently skipped (unknown names warn once), so gameplay code can call
## sounds before the audio exists. Streams are set before the players enter the tree, so the
## HeadlessAudio autoload silences them in CI. Never swap a player's stream at runtime: that would
## bypass HeadlessAudio and break the CI export check.

const LIBRARY_PATH := "res://data/sfx_library.tres"

## Set before adding to the tree to use another library (tests). Defaults to LIBRARY_PATH.
var library: SfxLibrary

var _players := {} # name -> AudioStreamPlayer (only sounds that have clips)
var _known := {} # name -> SfxDef (every sound in the library)
var _last_played := {} # name -> Time.get_ticks_msec() of the last accepted play
var _warned := {} # unknown names already warned about


func _ready() -> void:
	# Keep playing while the tree is paused (chest and pause menus), so a sound that starts right
	# before a menu opens isn't frozen, and menus can have sounds too.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if library == null:
		library = load(LIBRARY_PATH) as SfxLibrary
	if library == null:
		push_warning("Sfx: no library at %s; all sounds are silent" % LIBRARY_PATH)
		return
	for error in library.validate():
		push_warning("Sfx: " + error)
	for def in library.sounds:
		if def == null or _known.has(def.name):
			continue
		_known[def.name] = def
		var clips := def.valid_streams()
		if clips.is_empty():
			continue
		_players[def.name] = _make_player(def, clips)


func _make_player(def: SfxDef, clips: Array[AudioStream]) -> AudioStreamPlayer:
	var randomizer := AudioStreamRandomizer.new()
	randomizer.random_pitch = def.random_pitch
	randomizer.random_volume_offset_db = def.random_volume_db
	for clip in clips:
		randomizer.add_stream(-1, clip)
	var player := AudioStreamPlayer.new()
	player.name = String(def.name)
	player.stream = randomizer # before add_child, so HeadlessAudio sees it
	player.volume_db = def.volume_db
	player.max_polyphony = def.max_voices
	player.bus = def.bus if AudioServer.get_bus_index(def.bus) >= 0 else &"Master"
	add_child(player)
	return player


## Plays a sound by name. Returns true if the call was accepted (known name, not throttled by
## min_interval); a sound with no clips still counts as accepted but makes no noise.
func play(sound: StringName) -> bool:
	var def: SfxDef = _known.get(sound)
	if def == null:
		if not _warned.has(sound):
			_warned[sound] = true
			push_warning("Sfx: unknown sound \"%s\" (add it to %s)" % [sound, LIBRARY_PATH])
		return false
	var now := Time.get_ticks_msec()
	if _last_played.has(sound) and now - int(_last_played[sound]) < int(def.min_interval * 1000.0):
		return false
	_last_played[sound] = now
	var player: AudioStreamPlayer = _players.get(sound)
	if player != null and player.stream != null:
		player.play()
	return true


func has_sound(sound: StringName) -> bool:
	return _known.has(sound)


## True if the sound has at least one clip loaded (false for placeholders).
func is_audible(sound: StringName) -> bool:
	return _players.has(sound)
