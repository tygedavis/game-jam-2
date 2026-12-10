class_name LightningBolt
extends Node2D
## Placeholder visual for one chain lightning shot: a jagged line through `points` (world
## positions) that fades out and frees itself. Set `points` before adding to the tree.

## Seconds the bolt stays on screen.
const SHOW := 0.15
## How far each kink strays from the straight line, in pixels.
const JITTER := 4.0

var points := PackedVector2Array()
var _age := 0.0
var _path := PackedVector2Array()


func _ready() -> void:
	# Kinks are chosen once, so the bolt doesn't flicker shape while it fades.
	for i in points.size():
		if i > 0:
			var a := points[i - 1]
			var b := points[i]
			var normal := (b - a).orthogonal().normalized()
			for k in range(1, 4):
				_path.append(a.lerp(b, k / 4.0) + normal * randf_range(-JITTER, JITTER))
		_path.append(points[i])


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= SHOW:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _path.size() < 2:
		return
	var alpha := 1.0 - clampf(_age / SHOW, 0.0, 1.0)
	draw_polyline(_path, Color(0.55, 0.8, 1.0, alpha), 3.0)
	draw_polyline(_path, Color(1.0, 1.0, 1.0, alpha), 1.0)
