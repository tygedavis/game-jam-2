class_name Weapon
extends RefCounted
## A weapon in use: a WeaponDef plus its own copies of the behavior and limiter, so cooldowns, fuel
## and upgrades are never shared between drills or runs. It also holds this run's upgrade state
## (#59): the chosen path and how many stacks of each upgrade were taken. Equipping a new weapon
## makes a new Weapon, so replacing a secondary resets its upgrades.

var def: WeaponDef
var behavior: WeaponBehavior
var limiter: WeaponLimiter
## The upgrade path chosen this run, or null before the first upgrade.
var path: UpgradePath
## Upgrades taken this run (the entering one included), in order, with repeats for stacks.
var taken: Array[WeaponUpgrade] = []
## Chests that gave this weapon an upgrade so far this run (the chest rule, #60, counts them).
var chest_upgrades := 0


static func create(weapon_def: WeaponDef) -> Weapon:
	var w := Weapon.new()
	w.def = weapon_def
	w.behavior = weapon_def.behavior.duplicate() as WeaponBehavior if weapon_def.behavior else null
	w.limiter = weapon_def.limiter.duplicate() as WeaponLimiter
	return w


## Damage for one shot (or one second): the drill's buffed attack damage for the primary.
func damage(drill: Drill) -> float:
	return drill.attack_damage if def.scales_with_drill_stats else def.damage


## Call every physics frame. `aim` must be non-zero.
func update(drill: Drill, delta: float, wants_fire: bool, aim: Vector2) -> void:
	if def.scales_with_drill_stats and limiter is CooldownLimiter:
		(limiter as CooldownLimiter).interval = drill.attack_interval
	if limiter.update(delta, wants_fire):
		behavior.fire(drill, self, aim, delta)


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


## True when there is nothing left to offer (no paths, or the chosen path's pool is all capped).
func is_maxed() -> bool:
	return not has_upgrades() or (path != null and available_upgrades().is_empty())


## The next upgrade offer. Before a path is chosen it is always the path choice (every path, in
## order). After that it is up to `count` different upgrades drawn at random from the chosen
## path's pool, skipping capped ones. Empty when maxed.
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
	return offer


## Applies one pick from an offer: an UpgradePath (only before a path is chosen; also applies its
## entering upgrade) or a WeaponUpgrade from the chosen path's pool that is under its cap.
## Returns false, changing nothing, for anything else.
func apply(pick: Resource) -> bool:
	if pick is UpgradePath:
		if path != null or not def.upgrade_paths.has(pick):
			return false
		path = pick
		if path.entering != null:
			taken.append(path.entering)
		_recompute()
		return true
	if pick is WeaponUpgrade and available_upgrades().has(pick):
		taken.append(pick)
		_recompute()
		return true
	return false


## Sets every property any taken upgrade touches from the def's base value plus all taken changes.
## Limiter state (fuel, cooldown timers) is kept because only the touched properties change.
func _recompute() -> void:
	var percent := {}
	var added := {}
	var replaced := {}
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
	var keys := {}
	for d in [percent, added, replaced]:
		keys.merge(d)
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
