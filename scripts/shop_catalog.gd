class_name ShopCatalog
extends RefCounted
## What the owner's shop sells (#61): every secondary weapon and every drill upgrade. Buying one
## unlocks it for good, and chests only offer unlocked things. A bought weapon brings all its paths
## and upgrades with it (Tyge, 2026-12-11). Things marked `unlocked_from_start` are never sold.
## New weapons and drill upgrades are picked up from their data folders; there is no list here.


## Everything the shop can list, starters included: secondaries (sorted by id), then drill upgrades.
static func all() -> Array[Resource]:
	var out: Array[Resource] = []
	for def in WeaponCatalog.all():
		if def.slot == WeaponDef.SLOT_SECONDARY:
			out.append(def)
	out.append_array(DrillUpgrade.all())
	return out


## The things for sale: everything except the starters.
static func for_sale() -> Array[Resource]:
	return all().filter(func(r: Resource) -> bool: return not starts_unlocked(r))


## Stable save key, prefixed by kind so a weapon and a drill upgrade can share a file name.
## Empty for anything the shop doesn't sell.
static func key(r: Resource) -> String:
	if r is WeaponDef and r.slot == WeaponDef.SLOT_SECONDARY:
		return "weapon/" + r.id()
	if r is DrillUpgrade:
		return "drill/" + r.id()
	return ""


static func cost(r: Resource) -> int:
	return maxi(int(r.get("unlock_cost")), 0) if r is WeaponDef or r is DrillUpgrade else 0


static func starts_unlocked(r: Resource) -> bool:
	return (r is WeaponDef or r is DrillUpgrade) and bool(r.get("unlocked_from_start"))
