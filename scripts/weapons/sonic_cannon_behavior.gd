class_name SonicCannonBehavior
extends WeaponBehavior
## Sonic cannon (#110): one pulse of sound around the drill that knocks every enemy in range
## directly away from it. Crowd control only: no damage for now (Notion: subject to change). It
## ignores dirt, gems and barriers.
## With `aura` on (the Path of the Discordant, #149) it is a constant field instead: no knockback,
## every enemy inside takes damage over time and can be slowed, while fire is held.

## Pulse radius around the drill, in pixels (measured to the nearest point of each enemy).
@export var radius_px := 80.0
## Starting knockback speed given to each enemy, in pixels per second (see Enemy.knock_back).
@export var push_speed := 480.0
## Damage an enemy takes when the push slams it into dirt (the Path of the Tsunami, #148). 0 = none.
@export var slam_damage := 0.0
## Damage the struck dirt takes from that slam (Tsunami's Breaking Wave). 0 = none.
@export var slam_dirt_damage := 0.0
## Whether this is a constant damaging field (Discordant) instead of a knockback pulse.
@export var aura := false
## Damage per second to each enemy in the field, while `aura` is on. The pulse itself deals none.
@export var aura_damage_per_second := 10.0
## How much enemies in the field are slowed, as a fraction (0.25 = 25% slower), while `aura` is on.
@export var aura_slow := 0.0

## Seconds between the ring visuals while the field is held.
const AURA_RING_EVERY := 0.3

var _ring_timer := 0.0


func fire(drill: Drill, _weapon: Weapon, _aim: Vector2, delta: float) -> void:
	if aura:
		_fire_aura(drill, delta)
		return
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
			if slam_damage > 0.0 and node.has_method("arm_slam"):
				node.arm_slam(slam_damage, slam_dirt_damage)
	var pulse := SonicPulse.new()
	pulse.position = origin
	pulse.radius = radius_px
	drill.get_parent().add_child(pulse)


func _fire_aura(drill: Drill, delta: float) -> void:
	var origin := drill.position
	for node in drill.get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		if origin.distance_to(origin.clamp(box.position, box.end)) > radius_px:
			continue
		node.take_damage(aura_damage_per_second * delta)
		if aura_slow > 0.0 and node.has_method("apply_slow"):
			# Refreshed every frame, so the slow ends a moment after the enemy leaves the field.
			node.apply_slow(1.0 - aura_slow, 0.2)
	_ring_timer -= delta
	if _ring_timer <= 0.0:
		_ring_timer = AURA_RING_EVERY
		var pulse := SonicPulse.new()
		pulse.position = origin
		pulse.radius = radius_px
		drill.get_parent().add_child(pulse)
