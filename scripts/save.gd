extends Node
## Autoload "Save": the persistent wallet (user://save.json).
## Older saves also hold "unlocked" and "item_levels" for the removed drill upgrade items (#124).
## Loading ignores them and the next save drops them; the money is kept.

var path := "user://save.json"

var money := 0

## Loaded money is clamped to 0..MAX_MONEY so a hand-edited or corrupt file can't break the wallet.
const MAX_MONEY := 1_000_000_000_000

## Dev mode "infinite money": a throwaway session. While on, nothing is written to disk, and
## leaving restores the real wallet.
const SANDBOX_MONEY := 999999999
var sandbox := false
var _real := {}


func _ready() -> void:
	load_game()


func bank(amount: int) -> void:
	money += amount
	save_game()


## Starts the sandbox: remembers the real state and gives a huge wallet. Does nothing if already on.
func enter_sandbox() -> void:
	if sandbox:
		return
	_real = {"money": money}
	sandbox = true
	money = SANDBOX_MONEY


## Ends the sandbox and puts the real state back. Does nothing if it is not on.
func exit_sandbox() -> void:
	if not sandbox:
		return
	money = _real["money"]
	_real = {}
	sandbox = false


## Writes the save atomically: the data goes to <path>.tmp, which is then renamed over <path>, so a
## crash mid-write leaves the old save intact (issue #29). Returns false and logs an error if the
## write fails. In the sandbox nothing is written and it returns true.
func save_game() -> bool:
	if sandbox:
		return true
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Save: could not open %s for writing (error %d)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify({"money": money}))
	f.flush()
	var write_err := f.get_error()
	f.close()
	if write_err != OK:
		push_error("Save: writing %s failed (error %d)" % [tmp, write_err])
		DirAccess.remove_absolute(_abs(tmp))
		return false
	var err := DirAccess.rename_absolute(_abs(tmp), _abs(path))
	if err != OK:
		push_error("Save: could not move %s over %s (error %d)" % [tmp, path, err])
		return false
	return true


## Loads the save, validating every field (issue #28). A file that isn't a JSON object is moved to
## <path>.bad with a warning, so the next save can't overwrite whatever is recoverable in it.
## Money of the wrong type falls back to 0 and is clamped to a sane range; other keys are ignored.
func load_game() -> void:
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		_quarantine()
		return
	money = clampi(_num(data.get("money", 0)), 0, MAX_MONEY)


## A JSON number as an int; anything else (string, array, null...) is 0.
static func _num(v) -> int:
	if v is float or v is int:
		return int(clampf(v, -MAX_MONEY, MAX_MONEY))
	return 0


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


func _quarantine() -> void:
	var bad := path + ".bad"
	push_warning("Save: %s is not valid save data; moved it to %s and starting fresh" % [path, bad])
	var err := DirAccess.rename_absolute(_abs(path), _abs(bad))
	if err != OK:
		push_error("Save: could not move %s to %s (error %d)" % [path, bad, err])
