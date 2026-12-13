class_name SonicPulse
extends Node2D
## Placeholder visual for one sonic cannon pulse: a few rings expanding from the drill to the
## pulse radius, fading as they go. Set `radius` before adding to the tree.

## Seconds the pulse stays on screen.
const SHOW := 0.3
const RINGS := 3

var radius := 80.0
var _age := 0.0


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= SHOW:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / SHOW, 0.0, 1.0)
	for i in RINGS:
		# Each ring trails the one before it.
		var ring_t := clampf(t * 1.5 - i * 0.25, 0.0, 1.0)
		if ring_t <= 0.0:
			continue
		draw_arc(Vector2.ZERO, radius * ring_t, 0.0, TAU, 40, Color(0.75, 0.6, 1.0, 1.0 - ring_t), 2.0)
