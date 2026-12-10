class_name ChainLightningBehavior
extends WeaponBehavior
## Arc lightning (#57): an aimed bolt that passes through dirt and barriers. The first enemy on its
## path (A) takes damage and is slowed. If another enemy (B) is within `chain_range_px` of A, an
## animated arc jumps A to B; then from B to a C within range of B, and so on, up to `max_chains`
## jumps (A to D for the base weapon). Each jump picks at random among the enemies in range and
## never returns to one already hit. It ignores dirt, gems, upgrade items and barriers entirely.

## How far the bolt travels from the drill, in pixels.
@export var range_px := 160.0
## Half the width of the bolt when checking what it touches, in pixels.
@export var bolt_half_width := 4.0
## How close (gap between enemy edges, in pixels) the next enemy must be for the bolt to chain.
@export var chain_range_px := 20.0
## Most jumps after the first hit (so up to 1 + max_chains enemies are hit).
@export var max_chains := 3
## Seconds between one hit and the next jump, so the chain is seen travelling enemy to enemy.
@export var hop_seconds := 0.08
## Damage to each enemy hit.
@export var enemy_damage := 15.0
## Speed multiplier applied to each enemy hit (0.5 = half speed).
@export_range(0.0, 1.0) var slow_factor := 0.5
## How long the slow lasts, in seconds.
@export var slow_seconds := 2.0

var _rng: RandomNumberGenerator


func fire(drill: Drill, _weapon: Weapon, aim: Vector2, _delta: float) -> void:
	var origin := drill.position
	var direction := aim.normalized() if not aim.is_zero_approx() else Vector2(drill.facing)
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	var hits := targets(origin, direction, drill.get_tree().get_nodes_in_group("enemies"), _rng)
	var bolt := LightningBolt.new()
	bolt.setup(origin, origin + direction * range_px, hits, self)
	drill.get_parent().add_child(bolt)
	bolt.advance(0.0) # the first hit lands right away; the chain jumps follow over time


## Hits one enemy: damage and the slow. Called by the LightningBolt as each jump arrives.
func strike(enemy: Node) -> void:
	enemy.take_damage(enemy_damage)
	if enemy.has_method("apply_slow"):
		enemy.apply_slow(slow_factor, slow_seconds)


## The enemies one shot hits, in order: the first one on the bolt's path, then each chain jump,
## picked at random (with `rng`) among the unhit enemies within chain range of the last one.
## Terrain is ignored on purpose (the bolt passes through walls).
func targets(origin: Vector2, direction: Vector2, candidates: Array, rng: RandomNumberGenerator) -> Array[Node]:
	var live: Array[Node] = []
	for node in candidates:
		if not (node.has_method("is_dying") and node.is_dying()):
			live.append(node)
	var hits: Array[Node] = []
	var end := origin + direction * range_px
	var first: Node = null
	var first_t := INF
	for node in live:
		var t := segment_entry(origin, end, (node.rect() as Rect2).grow(bolt_half_width))
		if t >= 0.0 and t < first_t:
			first = node
			first_t = t
	if first == null:
		return hits
	hits.append(first)
	while hits.size() <= max_chains:
		var from: Rect2 = hits[-1].rect()
		var in_range: Array[Node] = []
		for node in live:
			if not hits.has(node) and rect_gap(from, node.rect()) <= chain_range_px:
				in_range.append(node)
		if in_range.is_empty():
			break
		hits.append(in_range[rng.randi_range(0, in_range.size() - 1)])
	return hits


## Where (0-1 along the segment) the segment from `a` to `b` first touches `box`, or -1 if it
## misses. 0 when `a` starts inside the box.
static func segment_entry(a: Vector2, b: Vector2, box: Rect2) -> float:
	var t_min := 0.0
	var t_max := 1.0
	var d := b - a
	for axis in 2:
		var lo: float = box.position[axis]
		var hi: float = box.end[axis]
		if is_zero_approx(d[axis]):
			if a[axis] < lo or a[axis] > hi:
				return -1.0
			continue
		var t1: float = (lo - a[axis]) / d[axis]
		var t2: float = (hi - a[axis]) / d[axis]
		t_min = maxf(t_min, minf(t1, t2))
		t_max = minf(t_max, maxf(t1, t2))
		if t_min > t_max:
			return -1.0
	return t_min


## Shortest distance between the edges of two boxes (0 when they touch or overlap).
static func rect_gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return Vector2(dx, dy).length()
