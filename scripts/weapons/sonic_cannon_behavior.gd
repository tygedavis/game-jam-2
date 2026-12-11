class_name SonicCannonBehavior
extends WeaponBehavior
## Sonic cannon (#110): one pulse of sound around the drill that knocks every enemy in range
## directly away from it. Crowd control only: no damage for now (Notion: subject to change). It
## ignores dirt, gems, upgrade items and barriers.

## Pulse radius around the drill, in pixels (measured to the nearest point of each enemy).
@export var radius_px := 80.0
## Starting knockback speed given to each enemy, in pixels per second (see Enemy.knock_back).
@export var push_speed := 480.0


func fire(drill: Drill, _weapon: Weapon, _aim: Vector2, _delta: float) -> void:
	var origin := drill.position
	for node in drill.get_tree().get_nodes_in_group("enemies"):
		# Skip enemies already killed this frame (they stay in the group until the frame ends). The
		# pulse deals no damage for now; this also keeps it from hitting a corpse if damage is
		# added later (Notion: subject to change).
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		if origin.distance_to(origin.clamp(box.position, box.end)) > radius_px:
			continue
		var away := box.get_center() - origin
		if away.is_zero_approx():
			away = Vector2(drill.facing)
		if node.has_method("knock_back"):
			node.knock_back(away.normalized() * push_speed)
	var pulse := SonicPulse.new()
	pulse.position = origin
	pulse.radius = radius_px
	drill.get_parent().add_child(pulse)
