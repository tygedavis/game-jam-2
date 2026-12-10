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


func fire(drill: Drill, _weapon: Weapon, _aim: Vector2, _delta: float) -> void:
	var bomb := Bomb.new()
	bomb.setup(drill.terrain, drill.position, self)
	drill.get_parent().add_child(bomb)
