extends SceneTree
## Headless tests that enemies collide with each other instead of stacking on one spot, so a shot
## visibly hits the enemy the player is looking at.
## Run: godot --headless --path . --script tests/enemy_separation_test.gd

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")

var _failed := false
var _terrain: Terrain
var _drill: Drill


func _init() -> void:
	await process_frame
	_terrain = Terrain.new()
	_terrain.profile = load("res://data/terrain_profile.tres")
	root.add_child(_terrain)
	_terrain.carve(Rect2i(-12, 4, 25, 8)) # an open pocket underground
	_drill = Drill.new()
	_drill.terrain = _terrain
	var sprite := Node2D.new()
	sprite.name = "Sprite"
	_drill.add_child(sprite)
	_drill.position = Vector2(-300, 8 * 32 + 16)
	root.add_child(_drill)
	_drill.set_physics_process(false)
	await test_stacked_enemies_spread_apart()
	await test_follower_queues_behind_leader()
	await test_dying_enemy_does_not_block()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func _spawn(at: Vector2) -> Enemy:
	var e: Enemy = ENEMY_SCENE.instantiate()
	e.setup(load("res://data/enemies/burrower.tres"), _terrain, _drill)
	e.position = at
	root.add_child(e)
	return e


func _clear() -> void:
	for node in get_nodes_in_group("enemies"):
		node.free()


func test_stacked_enemies_spread_apart() -> void:
	var at := Vector2(100, 8 * 32 + 16)
	var a := _spawn(at)
	var b := _spawn(at)
	var c := _spawn(at)
	_check("stacked: enemies start overlapping", a.rect().intersects(b.rect()))
	for i in 60:
		await physics_frame
	var apart := not a.rect().intersects(b.rect()) and not a.rect().intersects(c.rect()) \
		and not b.rect().intersects(c.rect())
	_check("stacked: enemies spawned on one spot no longer overlap after a second", apart)
	_clear()


func test_follower_queues_behind_leader() -> void:
	var leader := _spawn(Vector2(0, 8 * 32 + 16))
	leader.set_physics_process(false) # holds its spot, like one stuck chewing dirt
	var follower := _spawn(Vector2(60, 8 * 32 + 16))
	var ever_overlapped := false
	for i in 180:
		await physics_frame
		if leader.rect().intersects(follower.rect()):
			ever_overlapped = true
	_check("queue: a following enemy never overlaps the one ahead", not ever_overlapped)
	_check("queue: the follower stops right behind the leader",
		follower.position.x - leader.position.x < 30.0)
	_clear()


func test_dying_enemy_does_not_block() -> void:
	var dead := _spawn(Vector2(0, 8 * 32 + 16))
	dead.set_physics_process(false)
	dead.hp = 0.0 # dying, still in the group until freed
	var mover := _spawn(Vector2(40, 8 * 32 + 16))
	var start := mover.position.x
	for i in 30:
		await physics_frame
	_check("dying: a killed enemy does not block the one behind it", mover.position.x < start - 30.0)
	_clear()
