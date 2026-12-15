class_name Weapon
extends RefCounted
## A weapon in use: a WeaponDef plus its own copies of the behavior and limiter, so cooldowns, fuel
## and upgrades are never shared between drills or runs. It also holds this run's upgrade state
## (#59): the current path and how many stacks of each upgrade were taken. Equipping a new weapon
## makes a new Weapon, so replacing a secondary resets its upgrades.

var def: WeaponDef
var behavior: WeaponBehavior
var limiter: WeaponLimiter
## The current upgrade path, or null before the first upgrade. Paths act like separate weapon
## types that look like one weapon: switching to another path drops the old path's upgrades and
## the new one starts at level 1 (its entering upgrade). Switching back starts over too.
var path: UpgradePath
## Upgrades taken on the current path (the entering one included), in order, with repeats for
## stacks.
var taken: Array[WeaponUpgrade] = []


static func create(weapon_def: WeaponDef) -> Weapon:
	var w := Weapon.new()
	w.def = weapon_def
	w.behavior = weapon_def.behavior.duplicate() as WeaponBehavior if weapon_def.behavior else null
	w.limiter = weapon_def.limiter.duplicate() as WeaponLimiter
	return w


## Damage for one shot (or one second): the drill's buffed attack damage for the primary.
func damage(drill: Drill) -> float:
	return drill.attack_damage if def.scales_with_drill_stats else def.damage


## Call every physics frame. `aim` must be non-zero. Returns true if the weapon fired this frame.
func update(drill: Drill, delta: float, wants_fire: bool, aim: Vector2) -> bool:
	if def.scales_with_drill_stats and limiter is CooldownLimiter:
		(limiter as CooldownLimiter).interval = drill.safe_attack_interval()
	if limiter.update(delta, wants_fire):
		behavior.fire(drill, self, aim, delta)
		return true
	return false


## True if this weapon has upgrade paths at all.
func has_upgrades() -> bool:
	return not def.upgrade_paths.is_empty()


## How many stacks of `upgrade` were taken this run.
func stacks_of(upgrade: WeaponUpgrade) -> int:
	return taken.count(upgrade)


## Pool entries of the chosen path that are not at their cap yet (empty before a path is chosen).
func available_upgrades() -> Array[WeaponUpgrade]:
	var out: Array[WeaponUpgrade] = []
	if path == null:
		return out
	for upgrade in path.pool:
		if upgrade != null and stacks_of(upgrade) < upgrade.max_stacks and not out.has(upgrade):
			out.append(upgrade)
	return out


## The weapon's other paths, which an offer can switch to (every path before one is chosen).
func other_paths() -> Array[UpgradePath]:
	var out: Array[UpgradePath] = []
	for p in def.upgrade_paths:
		if p != null and p != path:
			out.append(p)
	return out


## True when there is nothing left to offer: no paths, or the current path's pool is all capped
## and there is no other path to switch to.
func is_maxed() -> bool:
	if not has_upgrades():
		return true
	return path != null and available_upgrades().is_empty() and other_paths().is_empty()


## Every upgrade that could be offered now, for chests to draw from (#60): every path before one
## is chosen; after that every uncapped pick from the current path's pool and every other path to
## switch to. Empty when maxed.
func upgrade_candidates() -> Array[Resource]:
	var out: Array[Resource] = []
	if not has_upgrades():
		return out
	if path == null:
		out.assign(def.upgrade_paths)
		return out
	out.append_array(available_upgrades())
	out.append_array(other_paths())
	return out


## The next upgrade offer. Before a path is chosen it is the path choice (every path, in order).
## After that it is up to `count` different upgrades drawn at random from the current path's pool
## (skipping capped ones), followed by every other path to switch to. Empty when maxed.
func next_offer(rng: RandomNumberGenerator, count := 1) -> Array[Resource]:
	var offer: Array[Resource] = []
	if not has_upgrades():
		return offer
	if path == null:
		offer.assign(def.upgrade_paths)
		return offer
	var left := available_upgrades()
	while offer.size() < count and not left.is_empty():
		offer.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	offer.append_array(other_paths())
	return offer


## Applies one pick from an offer: an UpgradePath of this weapon other than the current one
## (choosing or switching: drops the current path's upgrades and applies the new path's entering
## upgrade, so it starts at level 1), or a WeaponUpgrade from the current path's pool that is
## under its cap. Returns false, changing nothing, for anything else.
func apply(pick: Resource) -> bool:
	if pick is UpgradePath:
		if pick == path or not def.upgrade_paths.has(pick):
			return false
		path = pick
		taken.clear()
		if path.entering != null:
			taken.append(path.entering)
		_recompute()
		return true
	if pick is WeaponUpgrade and available_upgrades().has(pick):
		taken.append(pick)
		_recompute()
		return true
	return false


## Sets every property any of this weapon's upgrades can touch (on any path) from the def's base
## value plus the taken changes, so switching paths also undoes the old path's changes. Limiter
## state (fuel, cooldown timers) is kept because only those properties change.
func _recompute() -> void:
	var percent := {}
	var added := {}
	var replaced := {}
	var keys := {}
	for p in def.upgrade_paths:
		for upgrade in [p.entering] + p.pool:
			if upgrade != null:
				for change in upgrade.changes:
					keys["%d:%s" % [change.target, change.property]] = true
	for upgrade in taken:
		for change in upgrade.changes:
			var key := "%d:%s" % [change.target, change.property]
			match change.operation:
				WeaponStatChange.OP_PERCENT:
					percent[key] = percent.get(key, 0.0) + change.value
				WeaponStatChange.OP_ADD:
					added[key] = added.get(key, 0.0) + change.value
				_:
					replaced[key] = change.value
	for key: String in keys:
		var on_behavior := key.get_slice(":", 0).to_int() == WeaponStatChange.TARGET_BEHAVIOR
		var property := key.get_slice(":", 1)
		var source: Resource = def.behavior if on_behavior else def.limiter
		var target: Resource = behavior if on_behavior else limiter
		var base = source.get(property)
		if base == null:
			push_warning("WeaponUpgrade changes unknown property %s" % property)
			continue
		if typeof(base) == TYPE_BOOL:
			target.set(property, replaced.get(key, 1.0 if base else 0.0) != 0.0)
			continue
		var value: float = replaced.get(key, base)
		value = value * (1.0 + percent.get(key, 0.0)) + added.get(key, 0.0)
		target.set(property, int(round(value)) if typeof(base) == TYPE_INT else value)
