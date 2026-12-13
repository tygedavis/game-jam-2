class_name ShopCatalog
extends RefCounted
## What the owner's shop sells: primary weapons (#58), secondary weapons and drill upgrades (#61).
## A bought primary is owned for good and can be equipped from the shop; a primary priced 0 (the
## Basic Gun) is a starter, always owned and listed so the player can switch back to it.
## A bought secondary or drill upgrade is unlocked for good, and chests only offer unlocked things. A bought weapon brings all its paths
## and upgrades with it (Tyge, 2026-12-11). Nothing starts unlocked: a run with nothing unlocked has
## no chests at all (Tyge's PR #126 review).
## New weapons and drill upgrades are picked up from their data folders; there is no list here.


## Everything the shop lists: primaries (starters first, then by price), secondaries (sorted by
## id), then drill upgrades.
static func all() -> Array[Resource]:
	var out: Array[Resource] = []
	out.append_array(primaries())
	for def in WeaponCatalog.all():
		if def.slot == WeaponDef.SLOT_SECONDARY:
			out.append(def)
	out.append_array(DrillUpgrade.all())
	return out


## Every primary weapon, starters first, then cheapest first (ties by id).
static func primaries() -> Array[WeaponDef]:
	var out: Array[WeaponDef] = []
	for def in WeaponCatalog.all():
		if def.slot == WeaponDef.SLOT_PRIMARY:
			out.append(def)
	out.sort_custom(func(a: WeaponDef, b: WeaponDef) -> bool:
		return a.unlock_cost < b.unlock_cost or (a.unlock_cost == b.unlock_cost and a.id() < b.id()))
	return out


## What chests can offer once bought: secondaries and drill upgrades, not primaries.
static func chest_items() -> Array[Resource]:
	return all().filter(func(r: Resource) -> bool: return not is_primary(r))


static func is_primary(r: Resource) -> bool:
	return r is WeaponDef and r.slot == WeaponDef.SLOT_PRIMARY


## A primary that costs nothing: always owned, never bought.
static func is_starter(r: Resource) -> bool:
	return is_primary(r) and cost(r) == 0


## Stable save key, prefixed by kind so a weapon and a drill upgrade can share a file name.
## Empty for anything the shop doesn't sell.
static func key(r: Resource) -> String:
	if r is WeaponDef:
		return "weapon/" + r.id()
	if r is DrillUpgrade:
		return "drill/" + r.id()
	return ""


static func cost(r: Resource) -> int:
	return maxi(int(r.get("unlock_cost")), 0) if r is WeaponDef or r is DrillUpgrade else 0
