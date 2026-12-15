class_name Drill
extends Node2D
## Player drill vehicle. Moves in four directions; blocked by dirt.
## Digging is automatic: whenever dirt or a gem touches the drill's leading edge, it damages that
## dirt continuously. Attacks come from weapons: a primary (left click) and an optional secondary
## (right click), both aimed at the mouse. See scripts/weapons/.
## Dig power starts from the drill's own attack stats below (damage / interval) and is raised only by
## DrillUpgrades from chests (#124), which never change attacks. Weapon upgrades only change weapons.

## Floor for `attack_interval`, so a 0 (typed in, or from an upgrade) can't make dig power
## infinite or fire every frame (#32).
const MIN_ATTACK_INTERVAL := 0.05

@export var speed := 180.0
## Seconds between attacks (never treated as less than MIN_ATTACK_INTERVAL).
@export_range(0.05, 10, 0.01, "or_greater") var attack_interval := 0.4
## Damage per attack.
@export var attack_damage := 10.0
## How close (px) the drill must be to dirt, in the steering direction, to dig it.
@export var dig_contact := 4.0

signal died
## Took damage and survived it (a hit while invulnerable doesn't count).
signal hurt
## A weapon fired (once per shot, or every frame for continuous weapons like the flamethrower).
signal weapon_fired(def: WeaponDef)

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

## DrillUpgrades taken this run, with repeats for stacks (a new run has a new Drill, so they reset).
var upgrades: Array[DrillUpgrade] = []

const DEFAULT_PRIMARY := preload("res://data/weapons/basic_gun.tres")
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
	else:
		hurt.emit()


## Restores up to `amount` HP, never above max_hp. Returns how much was actually restored.
func heal(amount: float) -> float:
	if hp <= 0.0:
		return 0.0
	var before := hp
	hp = minf(hp + maxf(amount, 0.0), max_hp)
	return hp - before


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
		if primary.update(self, delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), aim):
			weapon_fired.emit(primary.def)
	if secondary:
		if secondary.update(self, delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT), aim):
			weapon_fired.emit(secondary.def)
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
## whole path, so a step larger than the wall's thickness (frame hitches) can't skip it. Only the
## part of the path outside the current rect counts, so a drill already overlapping a wall (teleport,
## a bigger drill) can still move off it (#21).
func _crosses_barrier(center: Vector2) -> bool:
	var now := rect()
	var path := now.merge(Rect2(center - _half, _half * 2.0))
	var dy := center.y - position.y
	if dy != 0.0:
		var top := now.end.y if dy > 0.0 else path.position.y
		if terrain.barrier_layer_in_rect(Rect2(path.position.x, top, path.size.x, absf(dy))) >= 1:
			return true
	var dx := center.x - position.x
	if dx != 0.0:
		# Walls span the full width, so a sideways strip only hits the wall the drill is already in.
		var left := now.end.x if dx > 0.0 else path.position.x
		var layer := terrain.barrier_layer_in_rect(Rect2(left, path.position.y, absf(dx), path.size.y))
		if layer >= 1 and layer != terrain.barrier_layer_in_rect(now):
			return true
	return false


## Dirt damage per second while digging: the base (damage / interval) raised by drill upgrades.
func dig_power() -> float:
	var bonus := 0.0
	for upgrade in upgrades:
		bonus += upgrade.dig_power_percent
	return attack_damage / safe_attack_interval() * (1.0 + bonus)


## `attack_interval`, never below MIN_ATTACK_INTERVAL.
func safe_attack_interval() -> float:
	return maxf(attack_interval, MIN_ATTACK_INTERVAL)


func stacks_of_upgrade(upgrade: DrillUpgrade) -> int:
	return upgrades.count(upgrade)


## The drill upgrades from `all` that are not at their cap yet.
func available_upgrades(all: Array[DrillUpgrade]) -> Array[DrillUpgrade]:
	var out: Array[DrillUpgrade] = []
	for upgrade in all:
		if upgrade != null and stacks_of_upgrade(upgrade) < upgrade.max_stacks and not out.has(upgrade):
			out.append(upgrade)
	return out


## Takes one stack of a drill upgrade. Returns false (and changes nothing) at its cap.
func apply_upgrade(upgrade: DrillUpgrade) -> bool:
	if upgrade == null or stacks_of_upgrade(upgrade) >= upgrade.max_stacks:
		return false
	upgrades.append(upgrade)
	return true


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
