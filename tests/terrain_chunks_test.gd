extends SceneTree
## Headless tests: the terrain's dirt is drawn by chunks that cover the view, are freed once far
## outside it, and only redraw when one of their own tiles changes (issue #130).
## Run: godot --headless --path . --script tests/terrain_chunks_test.gd

var _failed := false
var _terrain: Terrain


func _init() -> void:
	await process_frame
	_terrain = Terrain.new()
	_terrain.profile = TerrainProfile.new()
	root.add_child(_terrain)
	await test_chunks_cover_view()
	await test_only_changed_chunk_redraws()
	await test_camera_move_does_not_redraw_dirt()
	await test_far_chunks_freed()
	await test_gems_cached_per_chunk()
	quit(1 if _failed else 0)


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failed = true


func _view_at(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * Terrain.TILE), Vector2(1280, 720))


func _redraws_after(action: Callable) -> int:
	await process_frame
	var before := _terrain.chunk_redraws
	action.call()
	await process_frame
	return _terrain.chunk_redraws - before


func test_chunks_cover_view() -> void:
	_terrain.set_view(_view_at(Vector2i(0, 100)))
	await process_frame
	var tiles := Vector2i(1280 / Terrain.TILE, 720 / Terrain.TILE)
	var covered := true
	for y in range(100, 100 + tiles.y + 1):
		for x in range(0, tiles.x + 1):
			if not _terrain._chunks.has(_terrain._chunk_of(Vector2i(x, y))):
				covered = false
	_check("every tile in view has a chunk", covered)
	_terrain.set_view(_view_at(Vector2i(0, -30)))
	await process_frame
	var any_above := false
	for coord: Vector2i in _terrain._chunks:
		if coord.y < 0:
			any_above = true
	_check("no chunks above the surface", not any_above)


func test_only_changed_chunk_redraws() -> void:
	_terrain.set_view(_view_at(Vector2i(0, 100)))
	await process_frame
	var cell := Vector2i(5, 105)
	var n := await _redraws_after(func() -> void: _terrain.damage(cell, 1.0))
	_check("damaging a tile redraws one chunk (got %d)" % n, n == 1)
	n = await _redraws_after(func() -> void:
		_terrain.damage(cell, 1.0)
		_terrain.damage(cell + Vector2i.RIGHT, 1.0))
	_check("two hits in one chunk in a frame redraw it once (got %d)" % n, n == 1)
	n = await _redraws_after(func() -> void: pass)
	_check("nothing changed: no chunk redraws (got %d)" % n, n == 0)


func test_camera_move_does_not_redraw_dirt() -> void:
	_terrain.set_view(_view_at(Vector2i(0, 100)))
	await process_frame
	var n := await _redraws_after(func() -> void: _terrain.set_view(_view_at(Vector2i(0, 100)).grow(-2.0)))
	_check("a small camera change redraws no chunks (got %d)" % n, n == 0)


func test_far_chunks_freed() -> void:
	_terrain.set_view(_view_at(Vector2i(0, 100)))
	await process_frame
	var old: Terrain.Chunk = _terrain._chunks[_terrain._chunk_of(Vector2i(0, 100))]
	_terrain.set_view(_view_at(Vector2i(0, 400)))
	await process_frame
	_check("chunks far from the view are freed", not is_instance_valid(old))
	_check("chunk count stays bounded (%d)" % _terrain._chunks.size(), _terrain._chunks.size() <= 8 * 5)


func test_gems_cached_per_chunk() -> void:
	var def := GemDef.new()
	_terrain.gem_defs = [def]
	_terrain.gem_chance = 1.0
	_terrain._gems_by_chunk.clear()
	var gems := _terrain._gems_in_chunk(Vector2i(2, 20))
	_check("every tile of a chunk is listed when all hide gems", gems.size() == Terrain.CHUNK * Terrain.CHUNK)
	_check("chunk gem lookup is cached", _terrain._gems_in_chunk(Vector2i(2, 20)) == gems)
	_check("chunks straddling the surface skip sky rows", _terrain._gems_in_chunk(Vector2i(0, -1)).is_empty())
