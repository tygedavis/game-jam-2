class_name FlameEffect
extends Node2D
## The flamethrower's visual: animated fireballs (`flame-sheet.png`) fly from the drill to the end of
## the flame's range, spread across its cone. Each fireball plays the sheet once over its life: a
## spark, a growing fireball, then a burst that breaks up as it reaches the range. Hotter flames are
## brighter; a dirt-burning (Volcano) flame is darker red.
## The drill owns one, as a child named NODE_NAME; FlamethrowerBehavior.fire() refreshes it every
## frame it fires, and it stops emitting shortly after the last refresh.

const NODE_NAME := "FlameEffect"
## Fireball sheet: FRAMES frames of 32x32 in one row. The art faces right.
const SHEET := preload("res://assets/sprites/flame-sheet.png")
const FRAMES := 10
## Seconds a fireball lives; its speed is set so it reaches the end of the range in that time.
const LIFETIME := 0.35
## How long the flame keeps emitting after the last fire() call.
const HOLD_SECONDS := 0.1
## Enemy damage per second that counts as a normal flame, for the brightness.
const BASE_DPS := 30.0

var particles: CPUParticles2D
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
	particles.amount = 40
	particles.lifetime = LIFETIME
	particles.local_coords = true # the flame follows the drill as it moves
	particles.gravity = Vector2.ZERO
	particles.texture = SHEET
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST # crisp pixel art
	var sheet_material := CanvasItemMaterial.new()
	sheet_material.particles_animation = true
	sheet_material.particles_anim_h_frames = FRAMES
	sheet_material.particles_anim_v_frames = 1
	sheet_material.particles_anim_loop = false
	particles.material = sheet_material
	# Speed 1 plays every frame exactly once over a fireball's life.
	particles.anim_speed_min = 1.0
	particles.anim_speed_max = 1.0
	add_child(particles)


## Show the flame for this frame: aimed along `direction`, reaching `range_px`, `half_angle_degrees`
## each side of the aim.
func show_flame(direction: Vector2, range_px: float, half_angle_degrees: float, damage_per_second: float, \
		burns_dirt: bool) -> void:
	_hold = HOLD_SECONDS
	particles.direction = direction
	particles.spread = half_angle_degrees
	particles.initial_velocity_min = range_px / LIFETIME
	particles.initial_velocity_max = range_px / LIFETIME
	# The art faces right, so turn each fireball to the aim.
	particles.angle_min = rad_to_deg(direction.angle())
	particles.angle_max = particles.angle_min
	var heat := clampf(damage_per_second / BASE_DPS, 0.25, 2.0)
	var tint := Color(1.0, 0.45, 0.35) if burns_dirt else Color.WHITE
	particles.color = tint * Color(heat, heat, heat, 1.0)
	particles.emitting = true


## True while the flame is showing.
func is_showing() -> bool:
	return _hold > 0.0


func _process(delta: float) -> void:
	if _hold <= 0.0:
		return
	_hold -= delta
	if _hold <= 0.0:
		particles.emitting = false
