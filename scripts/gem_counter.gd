class_name GemCounter
extends Label
## The HUD's gem count and value. Pulses (grows, then settles back with a gold flash) each time a
## gem is absorbed into the drill.

## How big the counter grows at the start of a pulse (1 = no growth).
@export var pulse_scale := 1.35
## Seconds the counter takes to settle back after a pulse.
@export var pulse_time := 0.3
## Colour the counter flashes at the start of a pulse, fading back to normal.
@export var pulse_color := Color(1.0, 0.85, 0.3)

var _tween: Tween


func show_counts(count: int, value: int) -> void:
	text = "Gems %d (value %d)" % [count, value]


## Plays the pulse from the start. A new gem mid-pulse restarts it, so every gem is felt.
func pulse() -> void:
	if _tween:
		_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE * pulse_scale
	modulate = pulse_color
	_tween = create_tween().set_parallel()
	_tween.tween_property(self, "scale", Vector2.ONE, pulse_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate", Color.WHITE, pulse_time)


## True while a pulse is still playing.
func is_pulsing() -> bool:
	return _tween != null and _tween.is_running()
