class_name FlameEffect
extends Node2D
## TEMPORARY flamethrower visual, so upgrade differences can be seen while playtesting (#112 review).
## Fire particles fly to the end of the flame's range and spread across its cone, and a faint outline
## shows the exact area that deals damage. Hotter flames are brighter; a dirt-burning (Volcano)
## flame is darker red. Replace with real art later.
## The drill owns one, as a child named NODE_NAME; FlamethrowerBehavior.fire() refreshes it every
## frame it fires, and it stops emitting shortly after the last refresh.

const NODE_NAME := "FlameEffect"
## Seconds a particle lives; its speed is set so it reaches the end of the range in that time.
const LIFETIME := 0.35
## How long the flame keeps emitting after the last fire() call.
const HOLD_SECONDS := 0.1
## Enemy damage per second that counts as a normal flame, for the brightness.
const BASE_DPS := 30.0

var particles: CPUParticles2D
var _direction := Vector2.DOWN
var _range := 0.0
var _half_angle := 0.0
var _hold := 0.0


## The drill's flame effect, created on first use.
static func on(drill: Node2D) -> FlameEffect:
	var effect := drill.get_node_or_null(NODE_NAME) as FlameEffect
	if effect == null:
		effect = FlameEffect.new()
		effect.name = NODE_NAME
		drill.add_child(effect)
	return effect


func _init() -> void:
	z_index = 5
	particles = CPUParticles2D.new()
	particles.emitting = false
	particles.amount = 120
	particles.lifetime = LIFETIME
	particles.local_coords = true # the flame follows the drill as it moves
	particles.gravity = Vector2.ZERO
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 3.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.6, 1.0))
	ramp.set_color(1, Color(0.9, 0.15, 0.0, 0.0))
	particles.color_ramp = ramp
	add_child(particles)


## Show the flame for this frame: aimed along `direction`, reaching `range_px`, `half_angle_degrees`
## each side of the aim.
func show_flame(direction: Vector2, range_px: float, half_angle_degrees: float, damage_per_second: float, \
		burns_dirt: bool) -> void:
	_direction = direction
	_range = range_px
	_half_angle = deg_to_rad(half_angle_degrees)
	_hold = HOLD_SECONDS
	particles.direction = direction
	particles.spread = half_angle_degrees
	particles.initial_velocity_min = range_px / LIFETIME
	particles.initial_velocity_max = range_px / LIFETIME
	var heat := clampf(damage_per_second / BASE_DPS, 0.25, 2.0)
	var tint := Color(1.0, 0.45, 0.35) if burns_dirt else Color.WHITE
	particles.color = tint * Color(heat, heat, heat, 1.0)
	particles.emitting = true
	queue_redraw()


## True while the flame is showing.
func is_showing() -> bool:
	return _hold > 0.0


func _process(delta: float) -> void:
	if _hold <= 0.0:
		return
	_hold -= delta
	if _hold <= 0.0:
		particles.emitting = false
		queue_redraw()


func _draw() -> void:
	if _hold <= 0.0:
		return
	var outline := Color(1.0, 0.6, 0.2, 0.35)
	var left := _direction.rotated(-_half_angle) * _range
	var right := _direction.rotated(_half_angle) * _range
	var start := _direction.angle() - _half_angle
	draw_line(Vector2.ZERO, left, outline)
	draw_line(Vector2.ZERO, right, outline)
	draw_arc(Vector2.ZERO, _range, start, start + 2.0 * _half_angle, 24, outline)
	draw_arc(Vector2.ZERO, FlamethrowerBehavior.NEAR, 0.0, TAU, 24, outline) # always-hit circle
