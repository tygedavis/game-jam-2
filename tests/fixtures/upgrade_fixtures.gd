## Load with preload("res://tests/fixtures/upgrade_fixtures.gd"); no class_name so it stays out of the global namespace.
extends RefCounted
## Builds a test secondary with two upgrade paths, for upgrade framework tests (#59).
## Path A: entering +5% enemy damage; pool: +10% range (3 stacks), dirt burning (once).
## Path B: entering sets burns_dirt and -25% enemy damage; pool: +5% cone (3 stacks), +1 s fuel (2 stacks).


static func change(property: String, operation: int, value: float, target := WeaponStatChange.TARGET_BEHAVIOR) -> WeaponStatChange:
	var c := WeaponStatChange.new()
	c.target = target
	c.property = property
	c.operation = operation
	c.value = value
	return c


static func upgrade(upgrade_name: String, max_stacks: int, changes: Array[WeaponStatChange]) -> WeaponUpgrade:
	var u := WeaponUpgrade.new()
	u.display_name = upgrade_name
	u.max_stacks = max_stacks
	u.changes = changes
	return u


static func def() -> WeaponDef:
	var d := WeaponDef.new()
	d.slot = WeaponDef.SLOT_SECONDARY
	d.display_name = "Test Flame"
	var b := FlamethrowerBehavior.new()
	b.range_px = 100.0
	b.cone_half_angle_degrees = 20.0
	b.enemy_damage_per_second = 40.0
	d.behavior = b
	d.limiter = FuelLimiter.new()
	var a := UpgradePath.new()
	a.display_name = "A"
	a.entering = upgrade("A entering", 1, [change("enemy_damage_per_second", WeaponStatChange.OP_PERCENT, 0.05)])
	a.pool = [
		upgrade("Range", 3, [change("range_px", WeaponStatChange.OP_PERCENT, 0.1)]),
		upgrade("Burn", 1, [change("burns_dirt", WeaponStatChange.OP_SET, 1.0)]),
	] as Array[WeaponUpgrade]
	var bp := UpgradePath.new()
	bp.display_name = "B"
	bp.entering = upgrade("B entering", 1, [
		change("burns_dirt", WeaponStatChange.OP_SET, 1.0),
		change("enemy_damage_per_second", WeaponStatChange.OP_PERCENT, -0.25),
	])
	bp.pool = [
		upgrade("Cone", 3, [change("cone_half_angle_degrees", WeaponStatChange.OP_PERCENT, 0.05)]),
		upgrade("Fuel", 2, [change("capacity", WeaponStatChange.OP_ADD, 1.0, WeaponStatChange.TARGET_LIMITER)]),
	] as Array[WeaponUpgrade]
	d.upgrade_paths = [a, bp] as Array[UpgradePath]
	return d
