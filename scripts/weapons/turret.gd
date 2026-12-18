class_name Turret
extends Node2D
## A deployed turret (#111). Shoots the nearest live enemy in range; enemies it hits chase it (see
## Enemy.distract). Expires after its lifetime, which enemy hits shorten; then enemies go back to
## the drill. Call setup() before adding to the tree.

const HALF := 7.0
## Seconds between hits that count against the lifetime (like the drill's invulnerability), so an
## enemy pressed against it doesn't drain it every frame.
const HIT_COOLDOWN := 0.6

var terrain: Terrain
var time_left := 0.0
var seconds_per_damage := 0.0
var range_px := 0.0
var shot_speed := 0.0
var shot_damage := 0.0
var shot_interval := 0.0
var shot_pierce := 0
var _reload := 0.0
var _hit_cooldown := 0.0
var _barrel := Vector2.RIGHT


func setup(ground: Terrain, at: Vector2, tuning: TurretBehavior, speed: float, damage: float, interval: float) -> void:
	terrain = ground
	position = at
	time_left = tuning.lifetime
	seconds_per_damage = tuning.seconds_per_damage
	range_px = tuning.range_px
	shot_speed = speed
	shot_damage = damage
	shot_interval = interval
	shot_pierce = tuning.pierce_count


func _ready() -> void:
	add_to_group("turrets")


func rect() -> Rect2:
	return Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)


## True once the lifetime has run out. Enemies stop chasing it from then on.
func is_expired() -> bool:
	return time_left <= 0.0


## An enemy hit: shortens the remaining lifetime.
func take_damage(amount: float) -> void:
	if _hit_cooldown > 0.0 or is_expired():
		return
	_hit_cooldown = HIT_COOLDOWN
	time_left -= amount * seconds_per_damage


## The nearest live enemy within range, or null.
func nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_distance := range_px
	for node in get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var distance := position.distance_to((node.rect() as Rect2).get_center())
		if distance <= best_distance:
			best = node
			best_distance = distance
	return best


func _physics_process(delta: float) -> void:
	time_left -= delta
	_hit_cooldown = maxf(_hit_cooldown - delta, 0.0)
	if is_expired():
		queue_free()
		return
	_reload = maxf(_reload - delta, 0.0)
	var enemy := nearest_enemy()
	if enemy != null:
		_barrel = ((enemy.rect() as Rect2).get_center() - position).normalized()
		if _reload <= 0.0:
			_reload = shot_interval
			_shoot()
	queue_redraw()


func _shoot() -> void:
	var shot := Projectile.new()
	shot.setup(terrain, position, _barrel, shot_speed, shot_damage)
	shot.shooter = self
	shot.pierce = shot_pierce
	get_parent().add_child(shot)


func _draw() -> void:
	# Placeholder: a square metal mount with a barrel that turns toward its target.
	draw_rect(Rect2(-Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0), Color(0.55, 0.58, 0.62))
	draw_rect(Rect2(-Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0), Color(0.3, 0.32, 0.36), false, 1.5)
	draw_line(Vector2.ZERO, _barrel * (HALF + 6.0), Color(0.25, 0.27, 0.3), 3.0)
	draw_circle(Vector2.ZERO, 3.0, Color(0.35, 0.37, 0.4))
