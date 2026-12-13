class_name SpreadShotBehavior
extends ProjectileBehavior
## Fires a fan of `pellets` projectiles at once, spread evenly across `spread_degrees` and centred
## on the aim direction (the Spread Gun primary, #58). Each pellet deals the weapon's full damage.

## Projectiles per shot.
@export_range(1, 12) var pellets := 3
## Angle between the outermost pellets, in degrees.
@export var spread_degrees := 24.0


func fire(drill: Drill, weapon: Weapon, aim: Vector2, _delta: float) -> void:
	for direction in directions(aim):
		_shoot(drill, weapon, direction)


## The direction of every pellet for one shot toward `aim`, from one edge of the fan to the other.
func directions(aim: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var count := maxi(pellets, 1)
	var spread := deg_to_rad(spread_degrees)
	for i in count:
		var t := 0.0 if count == 1 else float(i) / float(count - 1) - 0.5
		out.append(aim.normalized().rotated(spread * t))
	return out
