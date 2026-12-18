class_name Bomb
extends Node2D
## A dropped bomb (#56). Ticks down its fuse, then explodes once and shows a short blast ring.
## Call setup() before adding to the tree.

const BODY_RADIUS := 6.0
## How long the blast ring stays on screen, in seconds.
const BLAST_SHOW := 0.25

var terrain: Terrain
var fuse := 0.0
var radius := 0.0
var dirt_damage := 0.0
var enemy_damage := 0.0
var cross := false
var arm_length := 0.0
var arm_width := 0.0
var end_blasts := false
var end_blast_radius := 0.0
var end_blast_damage := 0.0
var pull_seconds := 0.0
var pull_radius := 0.0
var pull_speed := 0.0
var exploded := false
var _pull_left := -1.0 # -1 until the fuse ends and a pull starts
var _since_blast := 0.0


func setup(ground: Terrain, at: Vector2, tuning: BombBehavior) -> void:
	terrain = ground
	position = at
	fuse = tuning.fuse_seconds
	radius = tuning.radius_px
	dirt_damage = tuning.dirt_damage
	enemy_damage = tuning.enemy_damage
	cross = tuning.cross
	arm_length = tuning.arm_length_px
	arm_width = tuning.arm_width_px
	end_blasts = tuning.cross and tuning.end_blasts
	end_blast_radius = tuning.end_blast_radius_px
	end_blast_damage = tuning.end_blast_damage
	pull_seconds = tuning.pull_seconds
	pull_radius = tuning.radius_px * tuning.pull_radius_scale
	pull_speed = tuning.pull_speed


func _physics_process(delta: float) -> void:
	if exploded:
		_since_blast += delta
		if _since_blast >= BLAST_SHOW:
			queue_free()
		return
	if fuse > 0.0:
		fuse -= delta
		if fuse <= 0.0:
			if pull_seconds > 0.0:
				_pull_left = pull_seconds # the fuse is out: pull first, then explode
			else:
				explode()
	elif _pull_left >= 0.0:
		_pull(delta)
		_pull_left -= delta
		if _pull_left <= 0.0:
			explode()
	queue_redraw()


## True while the bomb is dragging enemies in, between the end of the fuse and the blast.
func is_pulling() -> bool:
	return not exploded and _pull_left >= 0.0


func _pull(delta: float) -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		var nearest := position.clamp(box.position, box.end)
		if position.distance_to(nearest) <= pull_radius and node.has_method("pull_toward"):
			node.pull_toward(position, pull_speed, delta)


## Blasts dirt and enemies in the radius. Only the first call does anything.
func explode() -> void:
	if exploded:
		return
	exploded = true
	if cross:
		_blast_cross()
	else:
		_blast_dirt()
		_blast_enemies()
	queue_redraw()


## The two bars of the cross, centered on the bomb: one long sideways, one long up and down.
func cross_bars() -> Array[Rect2]:
	return [
		Rect2(position.x - arm_length, position.y - arm_width * 0.5, arm_length * 2.0, arm_width),
		Rect2(position.x - arm_width * 0.5, position.y - arm_length, arm_width, arm_length * 2.0),
	]


## The center of each arm's end, where a Star Burst goes off.
func arm_ends() -> Array[Vector2]:
	return [position + Vector2(arm_length, 0), position - Vector2(arm_length, 0), \
		position + Vector2(0, arm_length), position - Vector2(0, arm_length)]


## The Supernova blast (#144): dirt and enemies under either bar, plus a small circle at each arm's
## end with Star Burst. A tile counts if the bar overlaps it at all.
func _blast_cross() -> void:
	var bars := cross_bars()
	var min_cell := terrain.world_to_cell(position - Vector2(arm_length, arm_length))
	var max_cell := terrain.world_to_cell(position + Vector2(arm_length, arm_length))
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			if not terrain.is_dirt(cell):
				continue
			var tile := Rect2(Vector2(cell) * Terrain.TILE, Vector2(Terrain.TILE, Terrain.TILE))
			if bars.any(func(bar: Rect2) -> bool: return bar.intersects(tile)):
				_damage_dirt(cell)
	for node in get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		if bars.any(func(bar: Rect2) -> bool: return bar.intersects(box)):
			node.take_damage(enemy_damage)
	if end_blasts:
		for end in arm_ends():
			_end_blast(end)


## One small circular blast at `center`: dirt tiles it touches and enemies in it.
func _end_blast(center: Vector2) -> void:
	var reach := Vector2(end_blast_radius, end_blast_radius)
	var min_cell := terrain.world_to_cell(center - reach)
	var max_cell := terrain.world_to_cell(center + reach)
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			if not terrain.is_dirt(cell):
				continue
			var tile := Rect2(Vector2(cell) * Terrain.TILE, Vector2(Terrain.TILE, Terrain.TILE))
			if center.distance_to(center.clamp(tile.position, tile.end)) <= end_blast_radius:
				_damage_dirt(cell)
	for node in get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		if center.distance_to(center.clamp(box.position, box.end)) <= end_blast_radius:
			node.take_damage(end_blast_damage)


## Damages one dirt tile, unless an unbroken barrier lies between it and the bomb.
func _damage_dirt(cell: Vector2i) -> void:
	var center := (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
	# Grown a little so a line straight up or down (zero width) still meets the barrier.
	if terrain.barrier_layer_in_rect(Rect2(position, Vector2.ZERO).expand(center).grow(0.5)) >= 1:
		return # an unbroken barrier shields what is behind it
	terrain.damage(cell, dirt_damage, false)


func _blast_dirt() -> void:
	var reach := Vector2(radius, radius)
	var min_cell := terrain.world_to_cell(position - reach)
	var max_cell := terrain.world_to_cell(position + reach)
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			if not terrain.is_dirt(cell):
				continue
			var center := (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
			if position.distance_to(center) > radius:
				continue
			_damage_dirt(cell)


func _blast_enemies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		var nearest := position.clamp(box.position, box.end)
		if position.distance_to(nearest) <= radius:
			node.take_damage(enemy_damage)


func _draw() -> void:
	if exploded and cross:
		var fade := 1.0 - clampf(_since_blast / BLAST_SHOW, 0.0, 1.0)
		for bar in cross_bars():
			draw_rect(Rect2(bar.position - position, bar.size), Color(1.0, 0.6, 0.2, 0.6 * fade))
		if end_blasts:
			for end in arm_ends():
				draw_circle(end - position, end_blast_radius, Color(1.0, 0.85, 0.3, 0.6 * fade))
		return
	if exploded:
		var t := clampf(_since_blast / BLAST_SHOW, 0.0, 1.0)
		draw_arc(Vector2.ZERO, radius * (0.6 + 0.4 * t), 0.0, TAU, 32, Color(1.0, 0.6, 0.2, 1.0 - t), 3.0)
		return
	draw_circle(Vector2.ZERO, BODY_RADIUS, Color(0.08, 0.08, 0.1))
	if is_pulling():
		# Placeholder: rings shrinking into the bomb across the pull area.
		for i in 3:
			var ring := fposmod(_pull_left * 3.0 + i / 3.0, 1.0)
			draw_arc(Vector2.ZERO, pull_radius * ring, 0.0, TAU, 32, Color(0.6, 0.3, 0.9, 1.0 - ring), 2.0)
		return
	# The red light blinks faster as the fuse runs out.
	var rate := 4.0 if fuse > 0.5 else 12.0
	if fmod(fuse * rate, 1.0) < 0.5:
		draw_circle(Vector2(0, -BODY_RADIUS * 0.4), 2.0, Color(1.0, 0.15, 0.1))
