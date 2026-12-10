class_name Drill
extends Node2D
## Player drill vehicle. Moves in four directions; blocked by dirt.
## Digging is automatic: whenever dirt or a gem touches the drill's leading edge, it damages that
## dirt continuously. Attacks come from weapons: a primary (left click) and an optional secondary
## (right click), both aimed at the mouse. See scripts/weapons/.
## Dig power is derived from the primary's attack stats, so attack upgrades also speed up digging.

@export var speed := 180.0
## Seconds between attacks.
@export var attack_interval := 0.4
## Damage per attack.
@export var attack_damage := 10.0
## How close (px) the drill must be to dirt, in the steering direction, to dig it.
@export var dig_contact := 4.0

signal died

@export var max_hp := 100.0
## Seconds of invulnerability after taking a hit.
@export var hit_cooldown := 0.6

var terrain: Terrain
var hp := 0.0
var _invuln := 0.0
var facing := Vector2i.DOWN
var _half := Vector2(12, 12)
## The weapons in the two slots. The primary is the default weapon; the secondary starts empty.
var primary: Weapon
var secondary: Weapon
## Stats before any upgrade item, and the items found this run (id -> {def, stacks, level}).
var _baseline := {}
var _items := {}

const DEFAULT_PRIMARY := preload("res://data/weapons/basic_gun.tres")
const BUFFED_PROPERTIES := ["attack_damage", "attack_interval", "speed"]
## World y of the ground line (top of row 0). The drill can drive along it but never rise above it.
const GROUND_Y := 0.0

## The drill art (an AutoSprite child named Sprite). Artists swap its texture in the editor.
## The art should point DOWN; it is rotated to match the facing direction.
@onready var _sprite: Node2D = $Sprite


func _ready() -> void:
	hp = max_hp
	if primary == null:
		equip(DEFAULT_PRIMARY)


## Puts a weapon in the slot its def names, replacing what was there.
func equip(def: WeaponDef) -> void:
	var weapon := Weapon.create(def)
	if def.slot == WeaponDef.SLOT_SECONDARY:
		secondary = weapon
	else:
		primary = weapon


## A DevMode toggle. Looked up by path (not the DevMode identifier) so this script still compiles
## where autoloads are not registered yet, such as headless test scripts; false if absent.
func _dev_flag(flag: StringName) -> bool:
	var dev := get_node_or_null("/root/DevMode")
	return dev != null and bool(dev.get(flag))


func rect() -> Rect2:
	return Rect2(position - _half, _half * 2.0)


func take_damage(amount: float) -> void:
	if _dev_flag(&"invincible") or _invuln > 0.0 or hp <= 0.0:
		return
	hp -= amount
	_invuln = hit_cooldown
	if hp <= 0.0:
		died.emit()


## Records the current stats as the baseline that item buffs apply to. Call once at run start,
## before any item stacks are added.
func capture_baseline() -> void:
	for p in BUFFED_PROPERTIES:
		_baseline[p] = get(p)


## Adds one stack of an upgrade item for this run. Returns false (and changes nothing) at the cap.
## `shop_level` is the item's persistent shop level, which sets how strong each stack is.
func add_upgrade(def: UpgradeItemDef, shop_level: int) -> bool:
	if _baseline.is_empty():
		capture_baseline()
	var entry: Dictionary = _items.get(def.id(), {"def": def, "stacks": 0, "level": shop_level})
	if entry["stacks"] >= def.max_stacks:
		return false
	entry["stacks"] += 1
	_items[def.id()] = entry
	_apply_buffs()
	return true


func stacks_of(def: UpgradeItemDef) -> int:
	return _items.get(def.id(), {"stacks": 0})["stacks"]


## Sum of all stack buffs for one stat, as a fraction (0.1 = +10%).
func total_buff(property: String) -> float:
	var total := 0.0
	for entry in _items.values():
		var def: UpgradeItemDef = entry["def"]
		if def.property == property:
			total += entry["stacks"] * def.buff_at_level(entry["level"])
	return total


func _apply_buffs() -> void:
	for p in BUFFED_PROPERTIES:
		var factor := 1.0 + total_buff(p)
		# A positive attack_interval buff means faster attacks, so it divides.
		set(p, _baseline[p] / factor if p == "attack_interval" else _baseline[p] * factor)


func _physics_process(delta: float) -> void:
	_invuln = maxf(_invuln - delta, 0.0)
	var input := _read_input()
	# On the ground line only digging down goes anywhere, so don't flip the drill to face the sky or sideways.
	if input != Vector2i.ZERO and (input == Vector2i.DOWN or not on_ground_line()):
		facing = input
	var step := Vector2(input) * speed * delta
	_move_axis(Vector2(step.x, 0))
	_move_axis(Vector2(0, step.y))

	if not _dev_flag(&"noclip"):
		_dig(delta) # digs whatever the leading edge touches, even when standing still

	var aim := aim_from(get_global_mouse_position())
	if primary:
		primary.update(self, delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), aim)
	if secondary:
		secondary.update(self, delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT), aim)
	_update_visuals()
	queue_redraw()


func _read_input() -> Vector2i:
	var x := int(Input.is_physical_key_pressed(KEY_D) or Input.is_action_pressed("ui_right")) \
		- int(Input.is_physical_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"))
	var y := int(Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed("ui_down")) \
		- int(Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"))
	# One axis at a time (no diagonals); horizontal wins.
	if x != 0:
		return Vector2i(x, 0)
	return Vector2i(0, y)


func _move_axis(offset: Vector2) -> void:
	# The sky is open air, so nothing else stops the drill going up there: cap the climb at the
	# ground line, or a player who never digs down (or declines the return prompt) can fly.
	offset.y = maxf(offset.y, minf(surface_y() - position.y, 0.0))
	# Nor can it drive along the ground line: the sky gives nothing to dig, so gliding there would
	# skip digging entirely (at run start or after declining the return prompt). Dig down instead.
	if on_ground_line():
		offset.x = 0.0
	if offset == Vector2.ZERO:
		return
	var target := position + offset
	# Dev noclip: dirt, gems and barriers don't stop the drill (enemies still do).
	if _dev_flag(&"noclip") and not _hits_enemy(target):
		position = target
		return
	if not _blocked(target) and not _crosses_barrier(target) and not _hits_enemy(target):
		position = target
		return
	# Blocked: creep up to the obstacle so we end flush against it. Otherwise a big step (speed
	# upgrades, frame hitches) can stop us further away than `dig_contact`, and nothing gets dug.
	var direction := offset.normalized()
	var remaining := offset.length()
	while remaining > 0.0:
		var creep := minf(1.0, remaining)
		var next := position + direction * creep
		if _blocked(next) or _crosses_barrier(next) or _hits_enemy(next):
			return
		position = next
		remaining -= creep


## Highest the drill's center may go: resting on the ground line.
func surface_y() -> float:
	return GROUND_Y - _half.y


## True while the drill rests on the ground line (out of the ground, in the sky row).
func on_ground_line() -> bool:
	return position.y <= surface_y() + 0.001


## True if moving to `center` would newly overlap an enemy (enemies are solid).
func _hits_enemy(center: Vector2) -> bool:
	var next := Rect2(center - _half, _half * 2.0)
	var now := rect()
	for e in get_tree().get_nodes_in_group("enemies"):
		var er: Rect2 = e.rect()
		if next.intersects(er) and not now.intersects(er):
			return true
	return false


func _blocked(center: Vector2) -> bool:
	var a := terrain.world_to_cell(center - _half)
	var b := terrain.world_to_cell(center + _half - Vector2(0.01, 0.01))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			if terrain.is_blocked(Vector2i(x, y)):
				return true
	return false


## True if moving from the current position to `center` would touch an unbroken barrier. Checks the
## whole path, so a step larger than the wall's thickness (speed upgrades, hitches) can't skip it.
func _crosses_barrier(center: Vector2) -> bool:
	return terrain.barrier_layer_in_rect(rect().merge(Rect2(center - _half, _half * 2.0))) >= 1


## Dirt damage per second while digging (same output as the old attack timer).
func dig_power() -> float:
	return attack_damage / attack_interval


## Damages one tile on the drill's leading edge (see dig_target()). Breaking a gem out collects it.
func _dig(delta: float) -> void:
	var body_rect := Rect2(position - _half, _half * 2.0)
	var contact_rect: Rect2
	if facing.x > 0:
		contact_rect = Rect2(body_rect.end.x, body_rect.position.y, dig_contact, body_rect.size.y)
	elif facing.x < 0:
		contact_rect = Rect2(body_rect.position.x - dig_contact, body_rect.position.y, dig_contact, body_rect.size.y)
	elif facing.y > 0:
		contact_rect = Rect2(body_rect.position.x, body_rect.end.y, body_rect.size.x, dig_contact)
	else:
		contact_rect = Rect2(body_rect.position.x, body_rect.position.y - dig_contact, body_rect.size.x, dig_contact)
	var damage_this_frame := dig_power() * delta
	var target = dig_target(contact_rect)
	if target != null:
		terrain.damage(target, damage_this_frame, true)
	var barrier := terrain.barrier_layer_in_rect(contact_rect)
	if barrier >= 1:
		terrain.damage_barrier(barrier, damage_this_frame, contact_rect.get_center().x)


## The single tile to dig this frame, or null if nothing blocking touches the leading edge.
## The drill (24 px) is narrower than a tile (32 px), so its edge can straddle two tiles. Digging both
## at once made digging speed depend on grid alignment (issue #19). Instead it digs the tile under
## the edge's centre first, then whichever blocking edge tile is nearest the centre, so it always
## works on exactly one tile and still clears everything that stops it from advancing.
func dig_target(contact_rect: Rect2) -> Variant:
	var center := contact_rect.get_center()
	var first_cell := terrain.world_to_cell(contact_rect.position)
	var last_cell := terrain.world_to_cell(contact_rect.end - Vector2(0.01, 0.01))
	var best = null
	var best_distance := INF
	for cell_y in range(first_cell.y, last_cell.y + 1):
		for cell_x in range(first_cell.x, last_cell.x + 1):
			var cell := Vector2i(cell_x, cell_y)
			if not terrain.is_blocked(cell):
				continue
			var tile := Rect2(Vector2(cell) * Terrain.TILE, Vector2.ONE * Terrain.TILE)
			# Distance from the edge centre to the tile (0 if the centre is on it).
			var distance := (center.clamp(tile.position, tile.end) - center).length()
			if distance < best_distance:
				best = cell
				best_distance = distance
	return best


## Unit direction from the drill toward a world position; the facing direction if they coincide.
func aim_from(world_target: Vector2) -> Vector2:
	var direction := world_target - global_position
	if direction.is_zero_approx():
		return Vector2(facing)
	return direction.normalized()


func _update_visuals() -> void:
	# Art points right with the treads at the bottom. Facing left mirrors it instead of rotating it
	# 180 degrees, which would flip the drill upside down. Blink while invulnerable.
	_sprite.scale.x = -1.0 if facing.x < 0 else 1.0
	_sprite.rotation = Vector2.RIGHT.angle_to(Vector2(absi(facing.x), facing.y))
	var blink := _invuln > 0.0 and int(_invuln * 20.0) % 2 == 0
	_sprite.modulate.a = 0.5 if blink else 1.0
