class_name TurretBehavior
extends WeaponBehavior
## Turret (#111): deploys a small gun mount behind the drill (opposite its facing). The turret shoots
## the nearest enemy with the starting gun's base stats, and every enemy it hits switches to chasing
## the turret instead of the drill. It lasts `lifetime` seconds; enemy hits shorten that.

## The starting gun, whose base speed, damage and fire interval the turret copies (never the drill's
## buffed stats).
const BASE_GUN := preload("res://data/weapons/basic_gun.tres")

## How far behind the drill's centre the turret is placed, in pixels.
@export var drop_offset := 28.0
## Seconds the turret lasts if nothing hits it.
@export var lifetime := 10.0
## Seconds of lifetime lost per point of damage an enemy deals to it.
@export var seconds_per_damage := 0.1
## How far the turret can see enemies, in pixels.
@export var range_px := 240.0


func fire(drill: Drill, _weapon: Weapon, _aim: Vector2, _delta: float) -> void:
	var turret := Turret.new()
	var gun := BASE_GUN.behavior as ProjectileBehavior
	turret.setup(drill.terrain, drill.position - Vector2(drill.facing) * drop_offset, self, \
		gun.speed, BASE_GUN.damage, (BASE_GUN.limiter as CooldownLimiter).interval)
	drill.get_parent().add_child(turret)
