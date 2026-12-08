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
var exploded := false
var _since_blast := 0.0


func setup(ground: Terrain, at: Vector2, tuning: BombBehavior) -> void:
	terrain = ground
	position = at
	fuse = tuning.fuse_seconds
	radius = tuning.radius_px
	dirt_damage = tuning.dirt_damage
	enemy_damage = tuning.enemy_damage


func _physics_process(delta: float) -> void:
	if exploded:
		_since_blast += delta
		if _since_blast >= BLAST_SHOW:
			queue_free()
		return
	fuse -= delta
	if fuse <= 0.0:
		explode()
	queue_redraw()


## Blasts dirt and enemies in the radius. Only the first call does anything.
func explode() -> void:
	if exploded:
		return
	exploded = true
	_blast_dirt()
	_blast_enemies()
	queue_redraw()


func _blast_dirt() -> void:
	var reach := Vector2(radius, radius)
	var min_cell := terrain.world_to_cell(position - reach)
	var max_cell := terrain.world_to_cell(position + reach)
	for y in range(min_cell.y, max_cell.y + 1):
		for x in range(min_cell.x, max_cell.x + 1):
			var cell := Vector2i(x, y)
			# TODO(#54): drop the upgrade-item skip once items become pickups after their dirt breaks.
			if not terrain.is_dirt(cell) or terrain.upgrade_at(cell) != null:
				continue
			var center := (Vector2(cell) + Vector2(0.5, 0.5)) * Terrain.TILE
			if position.distance_to(center) > radius:
				continue
			# Grown a little so a line straight up or down (zero width) still meets the barrier.
			if terrain.barrier_layer_in_rect(Rect2(position, Vector2.ZERO).expand(center).grow(0.5)) >= 1:
				continue # an unbroken barrier shields what is behind it
			terrain.damage(cell, dirt_damage, false)


func _blast_enemies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		if node.has_method("is_dying") and node.is_dying():
			continue
		var box: Rect2 = node.rect()
		var nearest := position.clamp(box.position, box.end)
		if position.distance_to(nearest) <= radius:
			node.take_damage(enemy_damage)


func _draw() -> void:
	if exploded:
		var t := clampf(_since_blast / BLAST_SHOW, 0.0, 1.0)
		draw_arc(Vector2.ZERO, radius * (0.6 + 0.4 * t), 0.0, TAU, 32, Color(1.0, 0.6, 0.2, 1.0 - t), 3.0)
		return
	draw_circle(Vector2.ZERO, BODY_RADIUS, Color(0.08, 0.08, 0.1))
	# The red light blinks faster as the fuse runs out.
	var rate := 4.0 if fuse > 0.5 else 12.0
	if fmod(fuse * rate, 1.0) < 0.5:
		draw_circle(Vector2(0, -BODY_RADIUS * 0.4), 2.0, Color(1.0, 0.15, 0.1))
