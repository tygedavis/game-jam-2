class_name LightningBolt
extends Node2D
## One chain lightning shot, animated: the bolt strikes the first enemy, then the arc jumps to each
## next enemy every `hop_seconds`, striking it as it arrives (so damage lands with the visual).
## Arcs are drawn between enemies' current positions and fade out after the last jump.
## Call setup() before adding to the tree; a miss just shows a short fading bolt to `miss_end`.

## Seconds an arc stays on screen after its jump.
const SHOW := 0.15
## How far each kink strays from the straight line, in pixels.
const JITTER := 4.0

var origin := Vector2.ZERO
var miss_end := Vector2.ZERO
var tuning: ChainLightningBehavior
## The chain, in order (see ChainLightningBehavior.targets).
var hits: Array[Node] = []
## How many of `hits` have been struck so far.
var struck := 0
var _age := 0.0
var _last_points := PackedVector2Array()
var _kinks := {} # hop index -> Array of jitter offsets, fixed so arcs don't flicker shape


func setup(from: Vector2, end: Vector2, chain: Array[Node], weapon: ChainLightningBehavior) -> void:
	origin = from
	miss_end = end
	hits = chain
	tuning = weapon


func _physics_process(delta: float) -> void:
	advance(delta)


## Moves the animation on by `delta` seconds, striking every enemy whose jump has arrived. Frees
## itself once the last arc has faded.
func advance(delta: float) -> void:
	_age += delta
	var hop := maxf(tuning.hop_seconds, 0.0)
	while struck < hits.size() and (hop <= 0.0 or _age >= struck * hop - 0.0001):
		var enemy := hits[struck]
		struck += 1
		var alive := is_instance_valid(enemy)
		_last_points.append((enemy.rect() as Rect2).get_center() if alive else _last_points[-1] if not _last_points.is_empty() else origin)
		if alive and not (enemy.has_method("is_dying") and enemy.is_dying()):
			tuning.strike(enemy)
	var done_at := maxf(hits.size() - 1, 0) * hop + SHOW
	if _age >= done_at:
		queue_free()
		return
	queue_redraw()


## World points of the arcs shown so far: the drill, then each struck enemy (or the miss end).
func points() -> PackedVector2Array:
	var out := PackedVector2Array([origin])
	if hits.is_empty():
		out.append(miss_end)
		return out
	for i in struck:
		if is_instance_valid(hits[i]) and not hits[i].is_queued_for_deletion():
			_last_points[i] = (hits[i].rect() as Rect2).get_center() # follow a live enemy
		out.append(_last_points[i])
	return out


func _draw() -> void:
	var pts := points()
	if pts.size() < 2:
		return
	var alpha := 1.0 - clampf((_age - maxf(struck - 1, 0) * tuning.hop_seconds) / SHOW, 0.0, 1.0) * 0.7
	var path := PackedVector2Array()
	for i in range(1, pts.size()):
		if not _kinks.has(i):
			_kinks[i] = [randf_range(-JITTER, JITTER), randf_range(-JITTER, JITTER), randf_range(-JITTER, JITTER)]
		var a := pts[i - 1] - global_position
		var b := pts[i] - global_position
		var normal := (b - a).orthogonal().normalized()
		path.append(a)
		for k in 3:
			path.append(a.lerp(b, (k + 1) / 4.0) + normal * float(_kinks[i][k]))
	path.append(pts[-1] - global_position)
	draw_polyline(path, Color(0.55, 0.8, 1.0, alpha), 3.0)
	draw_polyline(path, Color(1.0, 1.0, 1.0, alpha), 1.0)
