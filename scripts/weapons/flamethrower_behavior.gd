class_name FlamethrowerBehavior
extends WeaponBehavior
## A short-range cone of fire that hurts enemies continuously while held.
## The base flamethrower does not touch dirt. With `burns_dirt` on (the Path of the Volcano upgrade,
## #12) it also burns dirt through any thickness, up to range. The base flame leaves gems alone for
## the player to mine; only the Volcano's Gem Breaker upgrade (`burns_gems`, #152) breaks them. It
## cannot burn through an unbroken barrier.

## How far the flame reaches, in pixels.
@export var range_px := 96.0
## Half the width of the cone, in degrees.
@export var cone_half_angle_degrees := 25.0
## Whether the flame burns dirt. Off for the base flamethrower; an upgrade turns it on.
@export var burns_dirt := false
## Whether the flame also damages and breaks exposed gems in the cone (needs `burns_dirt`). Off for the
## base flamethrower; the Path of the Volcano's Gem Breaker upgrade turns it on.
@export var burns_gems := false
## Damage per second to dirt tiles in the cone, when `burns_dirt` is on. Fixed here, not buffed by primary upgrades.
@export var dirt_damage_per_second := 60.0
## Damage per second to enemies in the cone.
@export var enemy_damage_per_second := 30.0
## Whether enemies the flame touches keep burning (the Path of the Dragon's Ignite upgrade, #112).
@export var ignites := false
## Burn damage per second, while `ignites` is on.
@export var ignite_damage_per_second := 10.0
## How long a burn lasts after the flame last touched the enemy, in seconds.
@export var ignite_seconds := 3.0

## Cells closer than this to the drill are always in the flame, whatever the aim.
const NEAR := 16.0


func fire(drill: Drill, _weapon: Weapon, aim: Vector2, delta: float) -> void:
	var direction := aim.normalized() if not aim.is_zero_approx() else Vector2(drill.facing)
	var terrain := drill.terrain
	var half_angle := deg_to_rad(cone_half_angle_degrees)
	var origin := drill.position
	FlameEffect.on(drill).show_flame(direction, range_px, cone_half_angle_degrees, enemy_damage_per_second, burns_dirt)
	if burns_dirt:
		_burn_dirt(terrain, origin, direction, half_angle, delta)
	for node in drill.get_tree().get_nodes_in_group("enemies"):
		var box: Rect2 = node.rect()
		if _in_flame(origin, box.get_center(), direction, half_angle):
			node.take_damage(enemy_damage_per_second * delta)
			if ignites and node.has_method("apply_burn"):
				node.apply_burn(ignite_damage_per_second, ignite_seconds)


func _burn_dirt(terrain: Terrain, origin: Vector2, direction: Vector2, half_angle: float, delta: float) -> void:
	# Only cells inside the square around the drill that the flame can reach are worth checking.
	var min_cell := terrain.world_to_cell(origin - Vector2(range_px, range_px))
	var max_cell := terrain.world_to_cell(origin + Vector2(range_px, range_px))
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			if not terrain.is_dirt(cell) and not (burns_gems and terrain.gem_exposed(cell)):
				continue
			var center := (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
			if not _in_flame(origin, center, direction, half_angle):
				continue
			# Grown a little so a line straight up or down (zero width) still meets the barrier.
			if terrain.barrier_layer_in_rect(Rect2(origin, Vector2.ZERO).expand(center).grow(0.5)) >= 1:
				continue # an unbroken barrier is in the way
			terrain.damage(cell, dirt_damage_per_second * delta, burns_gems)


func _in_flame(origin: Vector2, point: Vector2, direction: Vector2, half_angle: float) -> bool:
	var offset := point - origin
	var dist := offset.length()
	if dist > range_px:
		return false
	return dist <= NEAR or absf(direction.angle_to(offset)) <= half_angle
