class_name Enemy
extends Node2D
## A burrowing enemy: heads straight for the player, digging through any dirt in the way.
## Call setup() before adding to the tree.

signal killed(def: EnemyDef, at: Vector2)

var def: EnemyDef
var terrain: Terrain
var target: Drill
## Something this enemy chases instead of the player, such as a turret that shot it (see distract).
var decoy: Node2D
var hp := 0.0
var _flash := 0.0
## Active slow (see apply_slow): the speed multiplier and the seconds it has left.
var _slow_factor := 1.0
var _slow_left := 0.0
## Active burn (see apply_burn): damage per second and the seconds it has left.
var _burn_dps := 0.0
var _burn_left := 0.0
## Active knockback (see knock_back), in pixels per second. Decays each frame.
var _knockback := Vector2.ZERO
## Set by arm_slam: damage taken, and dealt to the dirt, if this push slams the enemy into dirt.
var _slam_damage := 0.0
var _slam_dirt_damage := 0.0

## How fast a knockback dies away (per second, exponential). 8 means an impulse of v px/s carries
## the enemy about v / 8 px in total.
const KNOCKBACK_DAMPING := 8.0
## Knockback slower than this (px/s) is dropped.
const KNOCKBACK_STOP := 5.0

## The enemy art (an AutoSprite child). Its texture comes from the EnemyDef's sprite.
@onready var _sprite: AutoSprite = $Sprite


func setup(enemy_def: EnemyDef, ground: Terrain, player: Drill) -> void:
	def = enemy_def
	terrain = ground
	target = player
	hp = def.max_hp


func _ready() -> void:
	add_to_group("enemies")
	_sprite.visible = def.sprite != null
	_sprite.texture = def.sprite
	_sprite.hframes = maxi(def.sprite_hframes, 1)
	_sprite.vframes = maxi(def.sprite_vframes, 1)
	_sprite.fps = def.sprite_fps
	# Spawn code doesn't know our size; make sure a big enemy doesn't start inside a barrier wall.
	if terrain != null and target != null:
		position.y = terrain.clamp_spawn_y(position.y, target.position.y, def.size)
	# Burrow out of the ground at the spawn point so we never start embedded.
	_clear_around(position)


func rect() -> Rect2:
	var half := Vector2(def.size, def.size) * 0.5
	return Rect2(position - half, half * 2.0)


func take_damage(amount: float) -> void:
	if is_dying():
		return # already killed this frame; don't emit killed twice
	hp -= amount
	_flash = 0.1
	if hp <= 0.0:
		killed.emit(def, position)
		queue_free()


## Slows this enemy to `factor` of its speed (0.5 = half speed) for `seconds`. Any weapon can use
## it. While a slow is active, a stronger factor replaces a weaker one and the longer time is kept.
func apply_slow(factor: float, seconds: float) -> void:
	factor = clampf(factor, 0.0, 1.0)
	_slow_factor = factor if _slow_left <= 0.0 else minf(_slow_factor, factor)
	_slow_left = maxf(_slow_left, seconds)


## Sets this enemy on fire: it takes `dps` damage per second for `seconds`. Any weapon can use it
## (the flamethrower's Ignite upgrade, #112). Burning again refreshes it, keeping the stronger
## damage and the longer time.
func apply_burn(dps: float, seconds: float) -> void:
	_burn_dps = dps if _burn_left <= 0.0 else maxf(_burn_dps, dps)
	_burn_left = maxf(_burn_left, seconds)


## True while a burn is still damaging this enemy.
func is_burning() -> bool:
	return _burn_left > 0.0


## Pushes this enemy with `impulse` (pixels per second), dying away over a short time. Any weapon can
## use it. A pushed enemy slides only through open ground: dirt, barriers, the player and other
## enemies stop it, and it never digs while being pushed.
func knock_back(impulse: Vector2) -> void:
	_knockback += impulse


## Drags this enemy toward `point` at `speed` pixels per second for this physics step, stopping at
## it (never past). Any weapon can use it (the bomb's Path of the Black Hole, #145). It moves like a
## push: only through open ground, and the enemy neither walks nor digs meanwhile. Call it every step.
func pull_toward(point: Vector2, speed: float, delta: float) -> void:
	var to := point - rect().get_center()
	if to.length() < 1.0:
		return
	_knockback = to.normalized() * minf(speed, to.length() / maxf(delta, 0.001))


## Arms the current push: if it slams this enemy into dirt it takes `damage` once, and the struck
## dirt takes `dirt_damage` (the sonic cannon's Path of the Tsunami, #148). Ends with the push.
func arm_slam(damage: float, dirt_damage := 0.0) -> void:
	_slam_damage = maxf(_slam_damage, damage)
	_slam_dirt_damage = maxf(_slam_dirt_damage, dirt_damage)


## True while a knockback is still moving this enemy.
func is_knocked_back() -> bool:
	return _knockback != Vector2.ZERO


## The current speed multiplier: 1.0 unless a slow is active.
func speed_multiplier() -> float:
	return _slow_factor if _slow_left > 0.0 else 1.0


## Makes this enemy chase `by` instead of the player until `by` is freed or reports is_expired().
## `by` needs rect() and take_damage() (touching it deals contact damage to it, not the player).
func distract(by: Node2D) -> void:
	decoy = by


## What this enemy is heading for right now: a live decoy, or else the player.
func chase_target() -> Node2D:
	if decoy != null and (not is_instance_valid(decoy) or decoy.is_queued_for_deletion() \
			or (decoy.has_method("is_expired") and decoy.is_expired())):
		decoy = null
	return decoy if decoy != null else target


## True once the enemy has been killed. It stays in the tree (and the "enemies" group) until the end of the frame.
func is_dying() -> bool:
	return hp <= 0.0 or is_queued_for_deletion()


func _physics_process(delta: float) -> void:
	var chase := chase_target()
	var dir := (chase.position - position).normalized()
	var move_speed := def.speed * speed_multiplier()
	_slow_left = maxf(_slow_left - delta, 0.0)
	if is_knocked_back():
		_apply_knockback(delta) # being pushed: no walking or digging until it dies away
	else:
		_move_axis(Vector2(dir.x, 0.0) * move_speed * delta, delta)
		_move_axis(Vector2(0.0, dir.y) * move_speed * delta, delta)
	_separate(delta)
	if rect().grow(1.0).intersects(target.rect()): # touching counts
		target.take_damage(def.contact_damage)
	if chase != target and rect().grow(1.0).intersects(chase.rect()):
		chase.take_damage(def.contact_damage)
	_flash = maxf(_flash - delta, 0.0)
	_sprite.flip_h = (chase.position.x < position.x) != def.sprite_faces_left # face what it chases
	# Hit flash (red tint); orange while burning (temporary, to see Ignite while playtesting).
	_sprite.modulate = Color(1, 0.3, 0.3) if _flash > 0.0 else (Color(1, 0.6, 0.2) if is_burning() else Color.WHITE)
	if def.sprite == null:
		queue_redraw() # only the placeholder square is drawn by this node (flash colour)
	_tick_burn(delta)


## Last in the frame, since the burn can kill (and free) this enemy.
func _tick_burn(delta: float) -> void:
	if _burn_left <= 0.0:
		return
	var step := minf(delta, _burn_left)
	_burn_left -= step
	take_damage(_burn_dps * step)


func _move_axis(offset: Vector2, delta: float) -> void:
	if offset == Vector2.ZERO:
		return
	var next := Rect2(rect().position + offset, rect().size)
	if next.intersects(target.rect()) or (decoy != null and next.intersects(decoy.rect())):
		return # solid: stop against the player (or the decoy) instead of overlapping
	if _would_bump_enemy(next):
		return # solid: queue up behind other enemies instead of stacking on them
	var a := terrain.world_to_cell(next.position)
	var b := terrain.world_to_cell(next.end - Vector2(0.01, 0.01))
	# A barrier stops enemies, but only the player can damage it.
	var blocked := terrain.barrier_layer_in_rect(next) >= 1
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var cell := Vector2i(x, y)
			if terrain.is_solid(cell):
				blocked = true
				terrain.damage(cell, def.dig_dps * delta)
	if not blocked:
		position += offset


func _apply_knockback(delta: float) -> void:
	if _knockback == Vector2.ZERO:
		return
	var offset := _knockback * delta
	for axis_offset: Vector2 in [Vector2(offset.x, 0.0), Vector2(0.0, offset.y)]:
		if axis_offset == Vector2.ZERO:
			continue
		var next := Rect2(rect().position + axis_offset, rect().size)
		if _blocked_by_ground(next) or next.intersects(target.rect()) or _would_bump_enemy(next):
			# Hit something solid: that direction of the push is spent.
			_slam_into_dirt(next)
			if axis_offset.x != 0.0:
				_knockback.x = 0.0
			else:
				_knockback.y = 0.0
			continue
		position += axis_offset
	_knockback *= exp(-KNOCKBACK_DAMPING * delta)
	if _knockback.length() < KNOCKBACK_STOP:
		_knockback = Vector2.ZERO
	if _knockback == Vector2.ZERO:
		_slam_damage = 0.0
		_slam_dirt_damage = 0.0


## An armed push ran into `area`: if dirt is in the way, hurt this enemy once and the dirt it hit.
## Barriers, the player and other enemies are not slams.
func _slam_into_dirt(area: Rect2) -> void:
	if _slam_damage <= 0.0:
		return
	var a := terrain.world_to_cell(area.position)
	var b := terrain.world_to_cell(area.end - Vector2(0.01, 0.01))
	var hit := false
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var cell := Vector2i(x, y)
			if terrain.is_dirt(cell):
				hit = true
				if _slam_dirt_damage > 0.0:
					terrain.damage(cell, _slam_dirt_damage)
	if hit:
		var damage := _slam_damage
		_slam_damage = 0.0 # once per push
		_slam_dirt_damage = 0.0
		take_damage(damage)


## Every enemy in the tree, shared by all enemies for one physics step so each does not rebuild the
## list from the group (that was O(n^2) allocations per step). Rebuilt when the physics frame or the
## number of enemies changes.
static var _all_frame := -1
static var _all_count := -1
static var _all: Array[Enemy] = []


## Every enemy in the tree, shared and read-only. Callers skip themselves, freed and dying ones
## (see _is_other_live) so a kill frees the space right away.
func _all_enemies() -> Array[Enemy]:
	if not is_inside_tree():
		return []
	var tree := get_tree()
	var frame := Engine.get_physics_frames()
	var count := tree.get_node_count_in_group("enemies")
	if frame != _all_frame or count != _all_count:
		_all.clear()
		for node in tree.get_nodes_in_group("enemies"):
			var enemy := node as Enemy
			if enemy:
				_all.append(enemy)
		_all_frame = frame
		_all_count = count
	return _all


func _is_other_live(other: Enemy) -> bool:
	return other != self and is_instance_valid(other) and not other.is_dying()


## True if moving into `next` would push further into another enemy. A move that reduces an
## existing overlap (e.g. after two spawned on the same spot) is allowed, so we never get stuck
## inside one; _separate() pushes overlapping enemies apart.
func _would_bump_enemy(next: Rect2) -> bool:
	var here := rect()
	for other in _all_enemies():
		if not _is_other_live(other):
			continue
		var theirs := other.rect()
		if next.intersection(theirs).get_area() > here.intersection(theirs).get_area() + 0.001:
			return true
	return false


## Pushes this enemy out of any enemy it overlaps, so stacked enemies spread out and each one is
## visibly hit. Only moves into open ground (it never digs or passes a barrier to separate).
func _separate(delta: float) -> void:
	var push := Vector2.ZERO
	for other in _all_enemies():
		if not _is_other_live(other) or not rect().intersects(other.rect()):
			continue
		var away := position - other.position
		if away.is_zero_approx():
			# Exactly on top of each other: pick a stable direction so the pair splits apart.
			away = Vector2.RIGHT.rotated(float(get_instance_id() % 360))
		push += away.normalized()
	if push == Vector2.ZERO:
		return
	var offset := push.normalized() * def.speed * delta
	for axis_offset in [Vector2(offset.x, 0.0), Vector2(0.0, offset.y)]:
		var next := Rect2(rect().position + axis_offset, rect().size)
		if not _blocked_by_ground(next) and not next.intersects(target.rect()):
			position += axis_offset


## True if `area` overlaps solid dirt or an unbroken barrier.
func _blocked_by_ground(area: Rect2) -> bool:
	if terrain.barrier_layer_in_rect(area) >= 1:
		return true
	var a := terrain.world_to_cell(area.position)
	var b := terrain.world_to_cell(area.end - Vector2(0.01, 0.01))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			if terrain.is_solid(Vector2i(x, y)):
				return true
	return false


func _clear_around(center: Vector2) -> void:
	var half := Vector2(def.size, def.size) * 0.5
	var a := terrain.world_to_cell(center - half)
	var b := terrain.world_to_cell(center + half)
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			terrain.damage(Vector2i(x, y), 1.0e30)


func _draw() -> void:
	if def.sprite != null:
		return # the Sprite child draws the enemy
	var half := Vector2(def.size, def.size) * 0.5
	draw_rect(Rect2(-half, half * 2.0), Color.WHITE if _flash > 0.0 else def.color)
