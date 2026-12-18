class_name Turret
extends Node2D
## A deployed turret (#111). Shoots the nearest live enemy in range; enemies it hits chase it (see
## Enemy.distract). Expires after its lifetime, which enemy hits shorten; then enemies go back to
## the drill. Call setup() before adding to the tree.

const HALF := 7.0
## A mini turret (the Hydra path, #151) is this much the size of a full one.
const MINI_SCALE := 0.6
## Where the minis land around the destroyed turret, tried in order.
const MINI_OFFSETS: Array[Vector2] = [Vector2(-14, -4), Vector2(14, -4), Vector2(0, 10)]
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
## Half the turret's size in pixels (smaller for a mini).
var half := HALF
## Multiplies the fire rate (1.0 = the starting gun's). Raised for minis by the Hydra upgrades.
var fire_rate := 1.0
var is_mini := false
var _tuning: TurretBehavior
var _max_time := 0.0
## The minis from one split, shared so each can tell the others when it goes down (Rally).
var _squad: Array[Turret] = []
var _ended := false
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
	_tuning = tuning
	_max_time = tuning.lifetime


func _ready() -> void:
	add_to_group("turrets")


func rect() -> Rect2:
	return Rect2(position - Vector2(half, half), Vector2(half, half) * 2.0)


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
		_end()
		return
	_reload = maxf(_reload - delta, 0.0)
	var enemy := nearest_enemy()
	if enemy != null:
		_barrel = ((enemy.rect() as Rect2).get_center() - position).normalized()
		if _reload <= 0.0:
			_reload = shot_interval / maxf(fire_rate, 0.01)
			_shoot()
	queue_redraw()


## The turret is destroyed (its lifetime ran out, by time or by hits). A Hydra turret splits into
## minis; a destroyed mini may explode and speed up the rest of its squad. Happens once.
func _end() -> void:
	if _ended:
		return
	_ended = true
	if is_mini:
		_end_mini()
	elif _tuning != null and _tuning.split_count > 0:
		_split()
	queue_free()


func _split() -> void:
	var minis: Array[Turret] = []
	for i in _tuning.split_count:
		var mini := Turret.new()
		mini.setup(terrain, _mini_spot(i), _tuning, shot_speed, shot_damage, shot_interval)
		mini.is_mini = true
		mini.half = HALF * MINI_SCALE
		mini.time_left = _max_time * _tuning.mini_health_fraction
		mini.fire_rate = _tuning.mini_fire_rate
		mini._squad = minis
		minis.append(mini)
		get_parent().add_child(mini)


## Where mini number `index` lands: beside the old turret, or on it if that spot is solid dirt (a shot
## fired from inside dirt would stop at once).
func _mini_spot(index: int) -> Vector2:
	var spot := position + MINI_OFFSETS[index % MINI_OFFSETS.size()]
	return position if terrain.is_solid(terrain.world_to_cell(spot)) else spot


func _end_mini() -> void:
	_squad.erase(self)
	if _tuning.mini_rally:
		for other in _squad:
			if is_instance_valid(other) and not other.is_expired():
				other.fire_rate *= _tuning.mini_rally_boost
	if _tuning.mini_explodes:
		for node in get_tree().get_nodes_in_group("enemies"):
			if node.has_method("is_dying") and node.is_dying():
				continue
			var box: Rect2 = node.rect()
			if position.distance_to(position.clamp(box.position, box.end)) <= _tuning.mini_explosion_radius:
				node.take_damage(_tuning.mini_explosion_damage)
		var burst := SonicPulse.new() # placeholder blast ring until real art
		burst.position = position
		burst.radius = _tuning.mini_explosion_radius
		get_parent().add_child(burst)


func _shoot() -> void:
	var shot := Projectile.new()
	shot.setup(terrain, position, _barrel, shot_speed, shot_damage)
	shot.shooter = self
	shot.pierce = shot_pierce
	get_parent().add_child(shot)


func _draw() -> void:
	# Placeholder: a square metal mount with a barrel that turns toward its target.
	draw_rect(Rect2(-Vector2(half, half), Vector2(half, half) * 2.0), Color(0.55, 0.58, 0.62))
	draw_rect(Rect2(-Vector2(half, half), Vector2(half, half) * 2.0), Color(0.3, 0.32, 0.36), false, 1.5)
	draw_line(Vector2.ZERO, _barrel * (half + 6.0), Color(0.25, 0.27, 0.3), 3.0)
	draw_circle(Vector2.ZERO, half * 0.45, Color(0.35, 0.37, 0.4))
