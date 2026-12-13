extends Node
## Autoload "Save": the persistent wallet, what was bought at the shop and the primary weapon
## chosen there (user://save.json).
## `unlocked` holds ShopCatalog keys ("weapon/<id>", "drill/<id>", #61). Older saves hold bare ids
## of the removed drill upgrade items (#124) in "unlocked", and "item_levels": loading drops those,
## and the money is kept.

var path := "user://save.json"

var money := 0
var unlocked: Array = [] # ShopCatalog.key() of everything bought at the shop
## Id of the primary weapon chosen at the shop (#58); "" means the starter. See equipped_primary().
var primary := ""

## Loaded money is clamped to 0..MAX_MONEY so a hand-edited or corrupt file can't break the wallet.
const MAX_MONEY := 1_000_000_000_000

## Dev mode "infinite money": a throwaway session. While on, nothing is written to disk, and
## leaving restores the real wallet and unlocks.
const SANDBOX_MONEY := 999999999
var sandbox := false
var _real := {}


func _ready() -> void:
	load_game()


## True if it was bought at the shop (chests may offer it, or a primary can be equipped). A
## starter primary (price 0) always counts as bought.
func is_unlocked(r: Resource) -> bool:
	return ShopCatalog.is_starter(r) or unlocked.has(ShopCatalog.key(r))


## The primary weapon a run starts with: the one chosen at the shop if it is still owned and still
## exists, else the first starter primary (the Basic Gun). Null only if there is no primary at all.
func equipped_primary() -> WeaponDef:
	var fallback: WeaponDef = null
	for def in ShopCatalog.primaries():
		if def.id() == primary and is_unlocked(def):
			return def
		if fallback == null and ShopCatalog.is_starter(def):
			fallback = def
	return fallback


## Chooses an owned primary for the next runs and saves. Returns false (changing nothing) for a
## primary that wasn't bought, or anything that isn't a primary.
func equip_primary(def: Resource) -> bool:
	if not ShopCatalog.is_primary(def) or not is_unlocked(def):
		return false
	primary = def.id()
	save_game()
	return true


func can_unlock(r: Resource) -> bool:
	return ShopCatalog.key(r) != "" and not is_unlocked(r) and money >= ShopCatalog.cost(r)


## Buys it: pays its price and saves. Returns false (and changes nothing) if it can't.
func unlock(r: Resource) -> bool:
	if not can_unlock(r):
		return false
	money -= ShopCatalog.cost(r)
	unlocked.append(ShopCatalog.key(r))
	save_game()
	return true


## New Game (#129): forgets the wallet and everything bought, and saves that. In the sandbox it
## only clears the sandbox session (nothing is written), like every other change there.
func reset() -> void:
	money = 0
	unlocked = []
	primary = ""
	save_game()


func bank(amount: int) -> void:
	money += amount
	save_game()


## Starts the sandbox: remembers the real state and gives a huge wallet. Does nothing if already on.
func enter_sandbox() -> void:
	if sandbox:
		return
	_real = {"money": money, "unlocked": unlocked.duplicate(), "primary": primary}
	sandbox = true
	money = SANDBOX_MONEY


## Ends the sandbox and puts the real state back. Does nothing if it is not on.
func exit_sandbox() -> void:
	if not sandbox:
		return
	money = _real["money"]
	unlocked = _real["unlocked"]
	primary = _real["primary"]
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
	f.store_string(JSON.stringify({"money": money, "unlocked": unlocked, "primary": primary}))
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
## Money of the wrong type falls back to 0 and is clamped to a sane range. Only "kind/id" strings
## are kept from unlocked (old bare item ids are dropped), and primary must be a string (an
## unknown or unowned id is ignored by equipped_primary()); other keys are ignored.
func load_game() -> void:
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		_quarantine()
		return
	money = clampi(_num(data.get("money", 0)), 0, MAX_MONEY)
	unlocked = []
	var raw = data.get("unlocked", [])
	if raw is Array:
		for k in raw:
			if k is String and k.contains("/") and not unlocked.has(k):
				unlocked.append(k)
	var chosen = data.get("primary", "")
	primary = chosen if chosen is String else ""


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
