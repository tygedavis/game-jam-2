class_name ChestOffer
extends RefCounted
## What one secondary weapon chest offers (#60), and applying the player's pick. Pure logic, so
## tests can drive it without the menu.
##
## Chest rule (Tyge, 2026-12-08):
## - No secondary yet: pick one of up to `SECONDARY_CHOICES` secondaries.
## - Have a secondary: the first `UPGRADE_CHESTS_FIRST` chests give it upgrades (the path choice,
##   then a pick from the current path's pool or a switch to another path, #59).
## - After that: each chest randomly offers either an upgrade or the option to replace the
##   secondary (`REPLACE_CHANCE`). A secondary with nothing left to upgrade (no paths yet, or all
##   capped) always gets the replace offer.

const KIND_SECONDARY := 0
const KIND_UPGRADE := 1
const KIND_REPLACE := 2

## Most secondaries offered at once (fewer if fewer exist).
const SECONDARY_CHOICES := 3
## Chests that always upgrade the current secondary before replace offers can start.
const UPGRADE_CHESTS_FIRST := 2
## After those, the chance a chest offers a replacement instead of an upgrade.
const REPLACE_CHANCE := 0.5

var kind := KIND_SECONDARY
## WeaponDefs (secondary or replace) or UpgradePath/WeaponUpgrade picks (upgrade).
var options: Array[Resource] = []


## Which kind of chest this is for `weapon` (the drill's secondary, or null).
static func roll_kind(weapon: Weapon, rng: RandomNumberGenerator) -> int:
	if weapon == null:
		return KIND_SECONDARY
	if weapon.is_maxed():
		return KIND_REPLACE
	if weapon.chest_upgrades < UPGRADE_CHESTS_FIRST:
		return KIND_UPGRADE
	return KIND_REPLACE if rng.randf() < REPLACE_CHANCE else KIND_UPGRADE


## Builds the offer for a chest opened now. `secondaries` is every secondary that may be offered
## (WeaponCatalog secondaries; surface unlocks, #61, will narrow it later).
static func build(weapon: Weapon, secondaries: Array[WeaponDef], rng: RandomNumberGenerator) -> ChestOffer:
	var offer := ChestOffer.new()
	offer.kind = roll_kind(weapon, rng)
	if offer.kind == KIND_UPGRADE:
		offer.options = weapon.next_offer(rng, 1)
		return offer
	var pool: Array[WeaponDef] = []
	for def in secondaries:
		if def.slot == WeaponDef.SLOT_SECONDARY and (weapon == null or def != weapon.def):
			pool.append(def)
	while offer.options.size() < SECONDARY_CHOICES and not pool.is_empty():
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
	match kind:
		KIND_UPGRADE:
			return "Chest: choose a path" if not options.is_empty() and options[0] is UpgradePath else "Chest: upgrade"
		KIND_REPLACE:
			return "Chest: replace your secondary?"
	return "Chest: choose a secondary weapon"


## Button text for each option, in order, then "Keep ..." for a replace offer.
func labels(weapon: Weapon) -> Array[String]:
	var out: Array[String] = []
	for option in options:
		var text: String = option.display_name
		var description: String = option.description
		if option is WeaponUpgrade and weapon != null and option.max_stacks > 1:
			text += " (%d/%d)" % [weapon.stacks_of(option) + 1, option.max_stacks]
		elif option is UpgradePath and weapon != null and weapon.path != null:
			text = "Switch to %s (starts over at level 1)" % text
		out.append(text + ("\n" + description if description != "" else ""))
	if kind == KIND_REPLACE and weapon != null:
		out.append("Keep %s" % weapon.def.display_name)
	return out


## Applies the pick at `index` (an index into labels()) to `drill`. A replace offer's last entry
## keeps the current secondary. Returns false if nothing changed.
func apply(drill: Drill, index: int) -> bool:
	if index < 0 or index >= options.size():
		return false # "Keep" on a replace offer, or out of range
	var pick := options[index]
	if kind == KIND_UPGRADE:
		if drill.secondary == null or not drill.secondary.apply(pick):
			return false
		drill.secondary.chest_upgrades += 1
		return true
	drill.equip(pick as WeaponDef) # a replace loses the old secondary and its upgrades
	return true
