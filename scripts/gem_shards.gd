class_name GemShards
extends Node2D
## The shards of a broken gem: they burst out of the gem's tile, circle the drill, then spiral
## into it. Main spawns one per broken gem, so gems that break close together each play the
## whole effect, and counts the gem when `absorbed` fires.
## Lives in world space (add it under Main, not under the drill). Frees itself when done.

## Emitted once, when the last shard reaches the drill. The gem counts from this moment.
signal absorbed(def: GemDef)

## Seconds the shards fly outward from the gem.
@export var burst_time := 0.25
## How far the shards fly out from the gem's centre, in pixels.
@export var burst_distance := 20.0
## Seconds the shards circle the drill.
@export var orbit_time := 0.5
## Seconds at the start of the orbit spent gliding from where the burst left them onto the circle.
@export var settle_time := 0.3
## Distance from the drill's centre to the circling shards, in pixels (the drill is 48x48).
@export var orbit_radius := 34.0
## Seconds the shards take to spiral from the circle into the drill.
@export var absorb_time := 0.6
## How small the shards get as they reach the drill (1 = full size).
@export var absorb_end_scale := 0.3
## How fast the shards circle, in turns per second.
@export var orbit_turns_per_second := 1.25
## How fast each shard spins on its own axis, in turns per second.
@export var spin_turns_per_second := 2.0

var def: GemDef
var target: Node2D
var _origin := Vector2.ZERO
var _angles: Array[float] = []
var _sprites: Array[Sprite2D] = []
var _time := 0.0
var _done := false


## Starts the effect for `gem_def` broken at `at` (world position), circling `follow`.
func setup(gem_def: GemDef, at: Vector2, follow: Node2D) -> void:
	def = gem_def
	target = follow
	_origin = at
	z_index = 5 # above the terrain and the drill
	var count := def.shards.size()
	var offset := randf() * TAU
	for i in count:
		var sprite := Sprite2D.new()
		sprite.texture = def.shards[i]
		sprite.rotation = randf() * TAU
		add_child(sprite)
		_sprites.append(sprite)
		_angles.append(offset + TAU * i / count)
	_place_shards()


func _process(delta: float) -> void:
	advance(delta)


## Moves the effect `delta` seconds forward. Called every frame; tests call it directly.
func advance(delta: float) -> void:
	if _done:
		return
	_time += delta
	for sprite in _sprites:
		sprite.rotation += spin_turns_per_second * TAU * delta
		sprite.scale = Vector2.ONE * lerpf(1.0, absorb_end_scale, _absorb_progress())
	_place_shards()
	if _time >= total_time() or _sprites.is_empty():
		_done = true
		absorbed.emit(def)
		queue_free()


## How long the whole effect lasts, in seconds.
func total_time() -> float:
	return burst_time + orbit_time + absorb_time


## Where shard `i` is right now, in world space.
func shard_position(i: int) -> Vector2:
	var burst_end := _origin + Vector2.from_angle(_angles[i]) * burst_distance
	if _time < burst_time:
		var k := _ease_out(_time / burst_time) if burst_time > 0.0 else 1.0
		return _origin.lerp(burst_end, k)
	var t := _time - burst_time
	var center := target.global_position if is_instance_valid(target) else _origin
	# While spiralling in, the circle steadily shrinks to nothing and the shards circle faster
	# (about one extra turn), so they visibly wind inwards into the drill.
	var k := _absorb_progress()
	var angle := _angles[i] + orbit_turns_per_second * TAU * t + k * k * TAU
	var on_circle := center + Vector2.from_angle(angle) * orbit_radius * (1.0 - k)
	if t < settle_time:
		return burst_end.lerp(on_circle, _ease_out(t / settle_time))
	return on_circle


## 0 until the shards start spiralling into the drill, rising to 1 as they reach it.
func _absorb_progress() -> float:
	if absorb_time <= 0.0:
		return 1.0 if _time >= burst_time + orbit_time else 0.0
	return clampf((_time - burst_time - orbit_time) / absorb_time, 0.0, 1.0)


func _place_shards() -> void:
	for i in _sprites.size():
		_sprites[i].global_position = shard_position(i)


static func _ease_out(k: float) -> float:
	var c := clampf(k, 0.0, 1.0)
	return 1.0 - (1.0 - c) * (1.0 - c)
