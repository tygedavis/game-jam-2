class_name ProjectileBehavior
extends WeaponBehavior
## Fires one projectile from the drill toward the aim direction.

## Projectile speed, in pixels per second.
@export var speed := 600.0


func fire(drill: Drill, weapon: Weapon, aim: Vector2, _delta: float) -> void:
	_shoot(drill, weapon, aim)


## Adds one shot flying in `direction`, with the weapon's damage and color.
func _shoot(drill: Drill, weapon: Weapon, direction: Vector2) -> void:
	var shot := Projectile.new()
	shot.setup(drill.terrain, drill.position, direction, speed, weapon.damage(drill))
	shot.color = weapon.def.color
	drill.get_parent().add_child(shot)
