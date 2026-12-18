class_name BombBehavior
extends WeaponBehavior
## Drops a bomb at the drill. After a short fuse it explodes: the circular blast clears dirt and
## deals low damage to enemies (#56). It never hurts the player, never collects gems or upgrade
## items, and cannot damage or blast through an unbroken barrier.

## Seconds from drop to explosion, so the player can get clear.
@export var fuse_seconds := 1.5
## Blast radius, in pixels.
@export var radius_px := 56.0
## Damage to each dirt tile in the blast. Fixed here, not buffed by primary upgrades.
@export var dirt_damage := 200.0
## Damage to each enemy in the blast. Low on purpose: the bomb is mainly for clearing dirt.
@export var enemy_damage := 15.0
## Whether the blast is a cross (four arms along the axes) instead of a circle (the Path of the
## Supernova, #144). The circular `radius_px` still sets the Black Hole's pull area.
@export var cross := false
## How far each arm of the cross reaches from the center, in pixels, while `cross` is on.
@export var arm_length_px := 96.0
## How wide each arm is, in pixels, while `cross` is on. Under one tile, so a thin arm clears a row.
@export var arm_width_px := 24.0
## Whether a small circular blast also goes off at the end of each arm (Supernova's Star Burst).
@export var end_blasts := false
## Radius of each end blast, in pixels.
@export var end_blast_radius_px := 28.0
## Damage each end blast deals to every enemy in it.
@export var end_blast_damage := 8.0
## Seconds the bomb pulls enemies toward its center after the fuse ends, before it explodes (the Path
## of the Black Hole, #145). 0 = no pull: it explodes the moment the fuse ends.
@export var pull_seconds := 0.0
## How far the pull reaches, as a multiple of the explosion radius (1.0 = the same area).
@export var pull_radius_scale := 1.0
## How fast the pull drags an enemy, in pixels per second. It never carries one past the center.
@export var pull_speed := 320.0


func fire(drill: Drill, _weapon: Weapon, _aim: Vector2, _delta: float) -> void:
	var bomb := Bomb.new()
	bomb.setup(drill.terrain, drill.position, self)
	drill.get_parent().add_child(bomb)
