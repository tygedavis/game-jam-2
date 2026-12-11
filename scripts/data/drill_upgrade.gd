class_name DrillUpgrade
extends Resource
## An upgrade to the drill itself, offered by chests during a run (#124) once bought at the shop (#61). It lasts for the run only
## and stacks up to `max_stacks`. Add one by dropping a DrillUpgrade .tres in data/drill_upgrades/;
## there is no list to update. Today it only raises dig power, which nothing else changes since the
## drill upgrade items (Sharp Tip, Turbo Tread, Fast Gears) were removed.

const DIR := "res://data/drill_upgrades/"

@export var display_name := "Drill Upgrade"
@export_multiline var description := ""
## How many times it can be taken in one run.
@export var max_stacks := 5
## Shop price to unlock it, so chests can offer it (#61).
@export var unlock_cost := 100
## Chests can offer it without buying it first.
@export var unlocked_from_start := false
## Dig power added per stack, as a fraction of the drill's base dig power (0.2 = +20%). Stacks add
## up, not compound: 3 x +20% = +60%. Only digging changes; attacks do not.
@export var dig_power_percent := 0.2


## Stable key, taken from the file name.
func id() -> String:
	return resource_path.get_file().get_basename()


## Every drill upgrade in data/drill_upgrades/, sorted by file name. Uses ResourceLoader so it also
## works in exported builds, where resource files are remapped.
static func all() -> Array[DrillUpgrade]:
	var out: Array[DrillUpgrade] = []
	var files := Array(ResourceLoader.list_directory(DIR))
	files.sort()
	for file in files:
		if not file.ends_with(".tres"):
			continue
		var upgrade := load(DIR + file) as DrillUpgrade
		if upgrade != null:
			out.append(upgrade)
	return out
