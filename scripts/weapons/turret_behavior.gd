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
## Multiplies the starting gun's damage for the turret's shots (the Tortoise path's Heavier Rounds, #150).
@export var damage_multiplier := 1.0
## How many enemies a turret shot passes through before the next one stops it (0 = none; the
## Tortoise path's Piercing Rounds sets 2, so the third enemy is the one that stops it).
@export var pierce_count := 0
## How many mini turrets the turret splits into when it is destroyed (0 = none; the Hydra path
## sets 3, #151). Minis never split again.
@export var split_count := 0
## A mini turret's lifetime, as a fraction of the main turret's full `lifetime`.
@export var mini_health_fraction := 0.5
## Multiplies a mini turret's fire rate (Hydra's Rapid Minis).
@export var mini_fire_rate := 1.0
## Whether each mini turret destroyed makes the remaining ones shoot faster (Hydra's Rally).
@export var mini_rally := false
## How much faster, as a multiplier, for each mini lost while `mini_rally` is on.
@export var mini_rally_boost := 1.25
## Whether a destroyed mini turret explodes (Hydra's Parting Blast).
@export var mini_explodes := false
## Damage that explosion deals to each enemy in range.
@export var mini_explosion_damage := 12.0
## Radius of that explosion, in pixels.
@export var mini_explosion_radius := 48.0


func fire(drill: Drill, _weapon: Weapon, _aim: Vector2, _delta: float) -> void:
	var turret := Turret.new()
	var gun := BASE_GUN.behavior as ProjectileBehavior
	turret.setup(drill.terrain, drill.position - Vector2(drill.facing) * drop_offset, self, \
		gun.speed, BASE_GUN.damage * damage_multiplier, (BASE_GUN.limiter as CooldownLimiter).interval)
	drill.get_parent().add_child(turret)
