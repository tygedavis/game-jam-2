class_name ChestOffer
extends RefCounted
## What one secondary weapon chest offers (#60), and applying the player's pick. Pure logic, so
## tests can drive it without the menu.
##
## Chest rule (Tyge, 2026-12-11, replacing the 2026-12-08 rule):
## - No secondary yet: pick one of up to `CHOICES` random secondaries.
## - Have a secondary: pick one of up to `CHOICES` options drawn at random, all equally likely, from
##   everything that could be offered: the secondary's upgrades (a path to choose, an uncapped pick
##   from the current path's pool, or a switch to another path, #59) and every other secondary to
##   replace it with. An upgrade may or may not be among them. "Keep ..." always closes the chest
##   without a change.
## - Drill upgrades (#124, Tyge 2026-12-11: chests raise dig power now that the drill upgrade items
##   are gone) join either pool, equally likely, while under their cap.

const KIND_SECONDARY := 0
const KIND_MIXED := 1

## Options offered at once (fewer if fewer exist).
const CHOICES := 3

var kind := KIND_SECONDARY
## WeaponDefs (a secondary to take, or to replace the current one with), UpgradePath or
## WeaponUpgrade picks for the current secondary, and DrillUpgrades.
var options: Array[Resource] = []


## Builds the offer for a chest opened now. `weapon` is the drill's secondary, or null.
## `secondaries` is every secondary that may be offered (WeaponCatalog secondaries; surface
## unlocks, #61, will narrow it later). `drill_upgrades` are the drill upgrades still under their cap
## (Drill.available_upgrades).
static func build(weapon: Weapon, secondaries: Array[WeaponDef], rng: RandomNumberGenerator,
		drill_upgrades: Array[DrillUpgrade] = []) -> ChestOffer:
	var offer := ChestOffer.new()
	offer.kind = KIND_SECONDARY if weapon == null else KIND_MIXED
	var pool: Array[Resource] = []
	if weapon != null:
		pool.append_array(weapon.upgrade_candidates())
	for def in secondaries:
		if def.slot == WeaponDef.SLOT_SECONDARY and (weapon == null or def != weapon.def):
			pool.append(def)
	pool.append_array(drill_upgrades)
	while offer.options.size() < CHOICES and not pool.is_empty():
		offer.options.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return offer


## Every secondary in the catalog.
static func catalog_secondaries() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for def in WeaponCatalog.all():
		if def.slot == WeaponDef.SLOT_SECONDARY:
			out.append(def)
	return out


## The heading shown on the chest menu.
func title() -> String:
	var only_weapons := options.all(func(o: Resource) -> bool: return o is WeaponDef)
	return "Chest: choose a secondary weapon" if kind == KIND_SECONDARY and only_weapons else "Chest: choose one"


## Button text for each option, in order, then "Keep ..." when the drill has a secondary.
## `drill` (optional) shows the next stack number on drill upgrades.
func labels(weapon: Weapon, drill: Drill = null) -> Array[String]:
	var out: Array[String] = []
	for option in options:
		var text: String = option.display_name
		var description: String = option.description
		if option is DrillUpgrade:
			text = "Drill: %s" % text
			if option.max_stacks > 1 and drill != null:
				text += " (%d/%d)" % [drill.stacks_of_upgrade(option) + 1, option.max_stacks]
		elif option is WeaponDef and weapon != null:
			text = "Replace with %s (loses %s and its upgrades)" % [text, weapon.def.display_name]
		elif option is WeaponUpgrade and weapon != null:
			text = "%s: %s" % [weapon.def.display_name, text]
			if option.max_stacks > 1:
				text += " (%d/%d)" % [weapon.stacks_of(option) + 1, option.max_stacks]
		elif option is UpgradePath and weapon != null:
			if weapon.path != null:
				text = "%s: switch to %s (starts over at level 1)" % [weapon.def.display_name, text]
			else:
				text = "%s: %s" % [weapon.def.display_name, text]
		out.append(text + ("\n" + description if description != "" else ""))
	if weapon != null:
		out.append("Keep %s as it is" % weapon.def.display_name)
	return out


## Applies the pick at `index` (an index into labels()) to `drill`. The "Keep" entry (past the
## options) changes nothing. Returns false if nothing changed.
func apply(drill: Drill, index: int) -> bool:
	if index < 0 or index >= options.size():
		return false # "Keep", or out of range
	var pick := options[index]
	if pick is DrillUpgrade:
		return drill.apply_upgrade(pick)
	if pick is WeaponDef:
		drill.equip(pick) # a replace loses the old secondary and its upgrades
		return true
	return drill.secondary != null and drill.secondary.apply(pick)
