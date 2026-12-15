@tool
class_name Terrain
extends Node2D
## Endless destructible ground. Rows < 0 are open sky; row 0 is the first dirt row, and
## depth and width are unbounded (the surface is the only edge). Only tiles that have been damaged or dug are stored; any other
## tile is untouched dirt whose HP comes from the depth formula (TerrainProfile) or a
## LayerDef override. Dirt is drawn from tile textures (TerrainProfile / LayerDef), or flat colours if none.
## @tool so the editor shows a preview of each layer's tiles (see _draw_preview).
## Dirt, chests and healing pickups are drawn by Chunk children (CHUNK x CHUNK tiles each) that only redraw when one of
## their tiles changes, so moving the camera costs nothing. The Terrain node itself draws what changes
## every frame or spans the view: sky, grass, gems (animated) and barriers, on top of the chunks.

## A gem was dug out and broke at `at` (world position, the centre of its tile). It is not counted
## yet: Main counts it once its shards have been absorbed into the drill (see GemShards).
signal gem_broken(def: GemDef, at: Vector2)
## A barrier took damage. `fraction` is its remaining HP (0..1); `at` is on the wall.
signal barrier_hit(layer: int, fraction: float, at: Vector2)
## A barrier broke. `payout` is the money it awards.
signal barrier_broken(layer: int, payout: int, at: Vector2)
## The player broke a dirt tile (enemy digging doesn't fire this).
signal tile_broken(cell: Vector2i)

const TILE := 32
const SKY_COLOR := Color(0.55, 0.75, 0.9)
const GRASS_COLOR := Color(0.3, 0.6, 0.3)
const GRASS_HEIGHT := 10.0
## Editor preview size: how many layers to sample, and how many tile rows of each.
const PREVIEW_LAYERS := 4
const PREVIEW_ROWS := 3
## Width and height of a dirt chunk, in tiles.
const CHUNK := 8

@export var profile: TerrainProfile
## Optional hand-authored layers (name, colour, HP overrides), keyed by layer_index.
@export var overrides: Array[LayerDef] = []

## Gems that can be buried. Edit on the Terrain node in main.tscn.
@export var gem_defs: Array[GemDef] = []
## Fraction of dirt tiles that hide a gem.
@export var gem_chance := 0.008
## Fraction of dirt tiles that hide a secondary weapon chest (#60). Chests are hidden while buried and
## appear once the dirt covering them is mined. A tile with a gem never also holds a chest.
@export var chest_chance := 0.0006
## Shallowest layer chests can appear in (0 = from the top).
@export var chest_min_layer := 0
## Fraction of dirt tiles that hide a healing pickup. Rarer than gems (gem_chance), more common than
## chests (chest_chance). Visible through the dirt like gems; never in a tile with a gem or a chest.
@export var heal_chance := 0.002

## Thickness of the wall between layers, in pixels. Centred on the layer boundary line.
@export var barrier_thickness := 12.0
## Barrier HP as a multiple of one tile's HP in the layer above it.
@export var barrier_hp_multiplier := 15.0
## Money for breaking the barrier into layer k is barrier_payout_base * k.
@export var barrier_payout_base := 100
## How long an exposed gem shakes each time it is hit, in seconds.
@export var gem_shake_time := 0.12
## How far an exposed gem shakes when hit, in pixels.
@export var gem_shake_px := 1.5

var _seed := 0
var _barriers_hp := {} # layer -> remaining HP (only barriers that have been hit)
var _barriers_done := {} # layer -> true once broken
var _override_by_layer := {}
var _tiles := {} # Vector2i -> current HP (<= 0 means dug out)
var _gem_hp := {} # Vector2i -> remaining gem durability (only gems that have been hit)
var _gems_done := {} # Vector2i -> true once a gem has been collected
## Draws buried, unopened chests through the dirt as an outline (a debugging aid; dev mode sets it).
var reveal_buried_chests := false:
	set(value):
		reveal_buried_chests = value
		for chunk: Chunk in _chunks.values():
			chunk.queue_redraw()
var _chests_opened := {} # Vector2i -> true once a chest has been opened
var _heals_taken := {} # Vector2i -> true once a healing pickup has been picked up
var _gem_hit_at := {} # Vector2i -> Time.get_ticks_msec() of the gem's latest hit (drives the shake)
var _view := Rect2()
# Set by anything that changes how the terrain looks. The terrain redraws at most once per frame
# (from _process), however many times physics digs or damages tiles in that frame.
var _dirty := false
var _chunks := {} # Vector2i chunk coordinate -> Chunk, only for chunks near the view
var _gems_by_chunk := {} # Vector2i chunk coordinate -> {Vector2i cell: GemDef}, filled as chunks come into view
## Running totals of dirt chunk redraws and the time they took, for the dev performance overlay.
var chunk_redraws := 0
var chunk_draw_usec := 0


func _ready() -> void:
	_seed = randi()
	for o in overrides:
		_override_by_layer[o.layer_index] = o


func max_hp(row: int) -> float:
	var layer := profile.layer_of(row)
	var o: LayerDef = _override_by_layer.get(layer)
	if o and o.tile_hp > 0.0:
		return o.tile_hp
	return profile.hp_for_layer(layer)


func layer_color(row: int) -> Color:
	var layer := profile.layer_of(row)
	var o: LayerDef = _override_by_layer.get(layer)
	if o and o.use_color:
		return o.color
	return profile.color_for_layer(layer)


func layer_name(row: int) -> String:
	var layer := profile.layer_of(row)
	var o: LayerDef = _override_by_layer.get(layer)
	return o.display_name if o else "Layer %d" % (layer + 1)


## World y of the boundary between layer `layer - 1` and `layer` (where its barrier sits).
func barrier_y(layer: int) -> float:
	return float(layer * profile.rows_per_layer() * TILE)


func barrier_max_hp(layer: int) -> float:
	return barrier_hp_multiplier * max_hp(layer * profile.rows_per_layer() - 1)


func barrier_payout(layer: int) -> int:
	return barrier_payout_base * layer


## There is no barrier at the surface (layer 0), and a broken one never returns.
func barrier_alive(layer: int) -> bool:
	return layer >= 1 and not _barriers_done.has(layer)


## Breaks a barrier outright: no signals, no payout. Safe to call twice.
func mark_barrier_broken(layer: int) -> void:
	_barriers_done[layer] = true
	_dirty = true


## Clears every dirt tile and gem in `cells` (tile coordinates). Gems are removed without being
## collected, so no signal fires and nothing is paid.
func carve(cells: Rect2i) -> void:
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var cell := Vector2i(x, y)
			if cell.y < 0:
				continue
			_tiles[cell] = 0.0
			if _gem_alive(cell):
				_gems_done[cell] = true
	for cy in range(_chunk_of(cells.position).y, _chunk_of(cells.end - Vector2i.ONE).y + 1):
		for cx in range(_chunk_of(cells.position).x, _chunk_of(cells.end - Vector2i.ONE).x + 1):
			_redraw_chunk(Vector2i(cx, cy))
	_dirty = true


## Remaining HP of a barrier as a fraction (1 = untouched).
func barrier_fraction(layer: int) -> float:
	return _barriers_hp.get(layer, barrier_max_hp(layer)) / barrier_max_hp(layer)


## Layer of an unbroken barrier overlapping `rect`, or -1.
func barrier_layer_in_rect(rect: Rect2) -> int:
	var span := float(profile.rows_per_layer() * TILE)
	var half := barrier_thickness * 0.5
	var first := maxi(floori((rect.position.y - half) / span), 1)
	var last := floori((rect.end.y + half) / span)
	for layer in range(first, last + 1):
		if not barrier_alive(layer):
			continue
		var wall := Rect2(rect.position.x, barrier_y(layer) - half, rect.size.x, barrier_thickness)
		if wall.intersects(rect):
			return layer
	return -1


## Damages a barrier. Returns true if this broke it. Does nothing if it is gone.
func damage_barrier(layer: int, amount: float, at_x: float) -> bool:
	if not barrier_alive(layer):
		return false
	var left := maxf(_barriers_hp.get(layer, barrier_max_hp(layer)) - amount, 0.0)
	_barriers_hp[layer] = left
	var at := Vector2(at_x, barrier_y(layer))
	_dirty = true
	if left > 0.0:
		barrier_hit.emit(layer, left / barrier_max_hp(layer), at)
		return false
	_barriers_done[layer] = true
	barrier_broken.emit(layer, barrier_payout(layer), at)
	return true


## Keeps an enemy spawn y underground (at least two tiles down) and above the first unbroken
## barrier below the player, so nothing spawns on the far side of a wall. `size` is the enemy's
## width: a big enemy is kept far enough up that it does not start overlapping the wall.
func clamp_spawn_y(y: float, player_y: float, size := 0.0) -> float:
	return clampf(y, TILE * 2.0, next_barrier_y(player_y) - spawn_margin(size))


## How far above a barrier line an enemy of `size` must spawn: one tile, or more if the enemy is
## big enough to reach the wall (which extends barrier_thickness/2 above the line).
func spawn_margin(size := 0.0) -> float:
	return maxf(TILE, barrier_thickness * 0.5 + size * 0.5)


## Where an enemy spawns: `distance` px from the player at `angle`. If that is below the first
## unbroken barrier, it is mirrored upward (so it keeps its distance, and stays off screen)
## instead of being squashed onto the player's own height.
func spawn_position(player: Vector2, angle: float, distance: float, size := 0.0) -> Vector2:
	var pos := player + Vector2.from_angle(angle) * distance
	if pos.y > next_barrier_y(player.y) - spawn_margin(size):
		pos.y = player.y - (pos.y - player.y)
	pos.y = clamp_spawn_y(pos.y, player.y, size)
	return pos


## Like spawn_position, at a random angle, but re-picks the angle when clamping (near the
## surface, or in a thin band above a barrier) pulls the spot closer than `min_distance` to the
## player. Returns Vector2.INF if no try out of `tries` lands far enough away.
func find_spawn_position(player: Vector2, distance: float, min_distance: float, size := 0.0, tries := 12) -> Vector2:
	for i in tries:
		var pos := spawn_position(player, randf() * TAU, distance, size)
		if pos.distance_to(player) >= min_distance:
			return pos
	return Vector2.INF


## World y of the first unbroken barrier strictly below `from_y`.
func next_barrier_y(from_y: float) -> float:
	var layer := maxi(floori(from_y / float(profile.rows_per_layer() * TILE)) + 1, 1)
	while not barrier_alive(layer):
		layer += 1
	return barrier_y(layer)


func _hp_at(cell: Vector2i) -> float:
	return _tiles.get(cell, max_hp(cell.y))


func is_solid(cell: Vector2i) -> bool:
	if cell.y < 0:
		return false # sky
	return _hp_at(cell) > 0.0


func is_dirt(cell: Vector2i) -> bool:
	return cell.y >= 0 and _hp_at(cell) > 0.0


## True if something still blocks the drill here: dirt, or a gem that has not been collected.
func is_blocked(cell: Vector2i) -> bool:
	return is_solid(cell) or _gem_alive(cell)


## A gem is in this tile and has not been collected (it may still be buried or already exposed).
func _gem_alive(cell: Vector2i) -> bool:
	return cell.y >= 0 and not _gems_done.has(cell) and gem_at(cell) != null


## True if a gem is in this tile and its surrounding dirt is gone, so it can be dug.
func gem_exposed(cell: Vector2i) -> bool:
	return cell.y >= 0 and _hp_at(cell) <= 0.0 and _gem_alive(cell)


## Remaining durability of the gem in this tile as a fraction (1 = untouched).
func gem_fraction(cell: Vector2i) -> float:
	var def := gem_at(cell)
	if def == null or def.durability <= 0.0:
		return 0.0
	return _gem_hp.get(cell, def.durability) / def.durability


## Damages a tile. Dirt is damaged first. Once the dirt is gone, a gem in the tile is exposed and
## takes the damage instead, but only from the player's attacks (collect = true); collecting it
## when its durability runs out. Enemies only ever dig dirt. Returns true if something broke.
func damage(cell: Vector2i, amount: float, collect := false) -> bool:
	if is_dirt(cell):
		var hp := maxf(_hp_at(cell) - amount, 0.0)
		_tiles[cell] = hp
		_redraw_chunk(_chunk_of(cell))
		if hp <= 0.0 and collect:
			tile_broken.emit(cell)
		return hp <= 0.0
	if not collect or not gem_exposed(cell):
		return false
	var def := gem_at(cell)
	var left := maxf(_gem_hp.get(cell, def.durability) - amount, 0.0)
	_gem_hp[cell] = left
	_gem_hit_at[cell] = Time.get_ticks_msec()
	_dirty = true
	if left > 0.0:
		return false
	_gems_done[cell] = true
	_gem_hit_at.erase(cell)
	gem_broken.emit(def, (Vector2(cell) + Vector2(0.5, 0.5)) * TILE)
	return true


## How far the gem in this tile is shaken from its spot right now (zero unless it was just hit).
## Whole pixels, so the pixel art stays crisp.
func gem_shake_offset(cell: Vector2i) -> Vector2:
	if not _gem_hit_at.has(cell) or gem_shake_time <= 0.0:
		return Vector2.ZERO
	var t := (Time.get_ticks_msec() - int(_gem_hit_at[cell])) / 1000.0
	if t >= gem_shake_time:
		return Vector2.ZERO
	var fade := 1.0 - t / gem_shake_time
	return (Vector2(sin(t * 90.0), cos(t * 70.0)) * gem_shake_px * fade).round()


## The gem buried in this tile, or null. Deterministic per run from the cell.
func gem_at(cell: Vector2i) -> GemDef:
	if cell.y < 0 or gem_defs.is_empty():
		return null
	var h := _mix(cell.x * 73856093 ^ cell.y * 19349663 ^ _seed)
	if (h % 100000) / 100000.0 >= gem_chance:
		return null
	var layer := profile.layer_of(cell.y)
	var total := 0.0
	for t in gem_defs:
		if t and t.min_layer <= layer:
			total += maxf(t.weight, 0.0)
	if total <= 0.0:
		return null
	var roll := ((_mix(h) % 100000) / 100000.0) * total
	for t in gem_defs:
		if t == null or t.min_layer > layer or t.weight <= 0.0:
			continue
		roll -= t.weight
		if roll <= 0.0:
			return t
	return null


## True if a secondary weapon chest is buried in this tile (#60), opened or not. Deterministic per
## run from the cell, like gems.
func chest_at(cell: Vector2i) -> bool:
	if cell.y < 0 or chest_chance <= 0.0 or profile.layer_of(cell.y) < chest_min_layer:
		return false
	var h := _mix(cell.x * 50331653 ^ cell.y * 12582917 ^ _seed ^ 0x2c1b3c6d)
	if (h % 100000) / 100000.0 >= chest_chance:
		return false
	return gem_at(cell) == null


## True if this tile's chest has been dug out (its dirt is gone) and not opened yet. Only then can
## the drill open it by touching it. A chest never blocks movement.
func chest_exposed(cell: Vector2i) -> bool:
	return chest_at(cell) and _hp_at(cell) <= 0.0 and not _chests_opened.has(cell)


## The exposed, unopened chest cell that `area` (e.g. the drill's rect) touches, or null.
func chest_touching(area: Rect2) -> Variant:
	return _cell_touching(area, chest_exposed)


## The first cell `area` touches for which `test` (a func(Vector2i) -> bool) is true, or null.
func _cell_touching(area: Rect2, test: Callable) -> Variant:
	var a := world_to_cell(area.position)
	var b := world_to_cell(area.end - Vector2(0.01, 0.01))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var cell := Vector2i(x, y)
			if test.call(cell):
				return cell
	return null


## Marks a chest opened so it can't be opened again and stops being drawn.
func open_chest(cell: Vector2i) -> void:
	_chests_opened[cell] = true
	_redraw_chunk(_chunk_of(cell))


## True if a healing pickup is buried in this tile, taken or not. Deterministic per run from the
## cell, like gems and chests, and never in a tile that holds a gem or a chest.
func heal_at(cell: Vector2i) -> bool:
	if cell.y < 0 or heal_chance <= 0.0:
		return false
	var h := _mix(cell.x * 83492791 ^ cell.y * 25165843 ^ _seed ^ 0x5bd1e995)
	if (h % 100000) / 100000.0 >= heal_chance:
		return false
	return gem_at(cell) == null and not chest_at(cell)


## True if this tile's healing pickup has been dug out (its dirt is gone) and not taken yet. It shows
## while still buried, but the drill can only pick it up by touching it once dug out; it never blocks movement.
func heal_exposed(cell: Vector2i) -> bool:
	return heal_at(cell) and _hp_at(cell) <= 0.0 and not _heals_taken.has(cell)


## The exposed, untaken healing pickup cell that `area` (e.g. the drill's rect) touches, or null.
func heal_touching(area: Rect2) -> Variant:
	return _cell_touching(area, heal_exposed)


## Marks a healing pickup taken so it can't be used again and stops being drawn.
func take_heal(cell: Vector2i) -> void:
	_heals_taken[cell] = true
	_redraw_chunk(_chunk_of(cell))


func _mix(x: int) -> int:
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7fffffff
	x = ((x >> 16) ^ x) * 0x45d9f3b & 0x7fffffff
	return (x >> 16) ^ x


func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.y / TILE))


func set_view(rect: Rect2) -> void:
	_view = rect
	_sync_chunks()
	queue_redraw()


## The chunk that holds a tile.
func _chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(cell.x / float(CHUNK)), floori(cell.y / float(CHUNK)))


## The chunks the view touches (end exclusive), cut off at the surface since the sky holds no dirt.
func _view_chunks() -> Rect2i:
	var a := _chunk_of(world_to_cell(_view.position))
	var b := _chunk_of(world_to_cell(_view.end)) + Vector2i.ONE
	a.y = maxi(a.y, 0)
	b.y = maxi(b.y, a.y)
	return Rect2i(a, b - a)


func _redraw_chunk(coord: Vector2i) -> void:
	var chunk: Chunk = _chunks.get(coord)
	if chunk:
		chunk.queue_redraw()


## Adds a chunk for every chunk in view and frees those more than a chunk outside it. Chunks above
## the surface hold no dirt, so they are never made.
func _sync_chunks() -> void:
	var span := _view_chunks()
	var keep := span.grow(1)
	for coord: Vector2i in _chunks.keys():
		if not keep.has_point(coord):
			_chunks[coord].queue_free()
			_chunks.erase(coord)
	for cy in range(span.position.y, span.end.y):
		for cx in range(span.position.x, span.end.x):
			var coord := Vector2i(cx, cy)
			if _chunks.has(coord):
				continue
			var chunk := Chunk.new()
			chunk.terrain = self
			chunk.coord = coord
			chunk.show_behind_parent = true # gems and barriers (drawn by Terrain) stay on top of the dirt
			_chunks[coord] = chunk
			add_child(chunk)


## The gems buried in a chunk ({cell: GemDef}), worked out once per chunk since they never move.
## Collected gems stay in the list; _draw skips them.
func _gems_in_chunk(coord: Vector2i) -> Dictionary:
	if _gems_by_chunk.has(coord):
		return _gems_by_chunk[coord]
	var gems := {}
	for y in range(maxi(coord.y * CHUNK, 0), coord.y * CHUNK + CHUNK):
		for x in range(coord.x * CHUNK, coord.x * CHUNK + CHUNK):
			var def := gem_at(Vector2i(x, y))
			if def:
				gems[Vector2i(x, y)] = def
	_gems_by_chunk[coord] = gems
	return gems


## A CHUNK x CHUNK block of dirt tiles (and dug-out chests), drawn by the Terrain that owns it.
## It only redraws when the Terrain asks (a tile in it changed), not every frame.
class Chunk extends Node2D:
	var terrain: Terrain
	var coord := Vector2i.ZERO

	func _draw() -> void:
		terrain._draw_chunk(self, coord)


## How the dirt in one row is drawn. Worked out once per row, not once per tile.
class RowStyle:
	var tex: Texture2D
	var variants := 1
	var region_size := Vector2.ZERO
	var base := Color.WHITE # the layer colour (the tile tint, or the flat fill without a texture)
	var base_alt := Color.WHITE # the lighter checker colour for the flat fill
	var tinted := true # the profile's texture is tinted with the layer colour; a layer's own is not


func _row_style(y: int) -> RowStyle:
	var style := RowStyle.new()
	var layer := profile.layer_of(y)
	var o: LayerDef = _override_by_layer.get(layer)
	var tint := true
	if o and o.tile_texture:
		style.tex = o.tile_texture
		style.variants = o.tile_variants
		tint = false
	elif profile.tile_texture:
		style.tex = profile.tile_texture
		style.variants = profile.tile_variants
	style.base = layer_color(y)
	if style.tex == null:
		style.base_alt = style.base.lightened(0.05)
	else:
		style.variants = maxi(style.variants, 1)
		style.region_size = Vector2(style.tex.get_width() / float(style.variants), style.tex.get_height())
		style.tinted = tint
		if not tint:
			style.base = Color.WHITE
	return style


## Draws one dirt tile at cell (x, y). `fraction` is remaining HP (1 = untouched); damage darkens it.
func _draw_dirt(x: int, y: int, fraction: float) -> void:
	_draw_dirt_styled(self, x, y, fraction, _row_style(y))


func _draw_dirt_styled(canvas: CanvasItem, x: int, y: int, fraction: float, style: RowStyle) -> void:
	var rect := Rect2(x * TILE, y * TILE, TILE, TILE)
	var shade := 1.0 - fraction
	if style.tex == null:
		var c := style.base_alt if (x + y) % 2 == 0 else style.base
		canvas.draw_rect(rect, c.darkened(shade) if fraction < 1.0 else c)
		return
	var pick := (_mix(x * 73856093 ^ y * 19349663) % style.variants) if style.variants > 1 else 0
	var modulate_color := style.base
	if fraction < 1.0:
		modulate_color = modulate_color.darkened(shade)
	canvas.draw_texture_rect_region(style.tex, rect, Rect2(Vector2(pick * style.region_size.x, 0.0), style.region_size),
		modulate_color)


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _dirty:
		queue_redraw() # the editor preview stays live while art or settings change


func _draw() -> void:
	_dirty = false
	if Engine.is_editor_hint():
		_draw_preview()
		return
	# Sky above the surface, matching the surface scene, with a grass strip on row 0.
	if _view.position.y < 0.0:
		var top := _view.position.y - TILE
		draw_rect(Rect2(_view.position.x - TILE, top, _view.size.x + TILE * 2, -top), SKY_COLOR)
	draw_rect(Rect2(_view.position.x - TILE, -GRASS_HEIGHT, _view.size.x + TILE * 2, GRASS_HEIGHT), GRASS_COLOR)
	# Dirt and chests are drawn by the chunks (_draw_chunk). Gems are drawn here, every frame, since
	# they animate, crack and shake.
	var span := _view_chunks()
	for cy in range(span.position.y, span.end.y):
		for cx in range(span.position.x, span.end.x):
			var gems := _gems_in_chunk(Vector2i(cx, cy))
			for cell: Vector2i in gems:
				if _gems_done.has(cell):
					continue
				# A gem is drawn in its tile, cracking more as it is dug out and shaking briefly on each hit.
				var center := (Vector2(cell) + Vector2(0.5, 0.5)) * TILE + gem_shake_offset(cell)
				gems[cell].draw_breaking_at(self, center, TILE, gem_fraction(cell))
	_draw_barriers()


## Draws one chunk's dirt tiles onto `canvas` (the chunk), plus dug-out chests and every untaken healing pickup.
func _draw_chunk(canvas: CanvasItem, coord: Vector2i) -> void:
	var started := Time.get_ticks_usec()
	for y in range(maxi(coord.y * CHUNK, 0), coord.y * CHUNK + CHUNK):
		var full := max_hp(y)
		var style := _row_style(y)
		for x in range(coord.x * CHUNK, coord.x * CHUNK + CHUNK):
			var cell := Vector2i(x, y)
			var hp: float = _tiles.get(cell, full)
			if hp > 0.0:
				_draw_dirt_styled(canvas, x, y, hp / full, style) # damaged tiles darken so progress is visible
				if reveal_buried_chests and chest_at(cell) and not _chests_opened.has(cell):
					_draw_buried_chest(canvas, Vector2(x + 0.5, y + 0.5) * TILE)
			elif chest_at(cell) and not _chests_opened.has(cell): # chests stay hidden until their dirt is mined
				_draw_chest(canvas, Vector2(x + 0.5, y + 0.5) * TILE)
			if heal_at(cell) and not _heals_taken.has(cell): # healing pickups show through the dirt, like gems
				_draw_heal(canvas, Vector2(x + 0.5, y + 0.5) * TILE)
	chunk_redraws += 1
	chunk_draw_usec += Time.get_ticks_usec() - started


## Placeholder chest: a wooden box with a gold band. Only drawn once its dirt is gone.
func _draw_chest(canvas: CanvasItem, center: Vector2) -> void:
	var body := Rect2(center - Vector2(10, 7), Vector2(20, 14))
	canvas.draw_rect(body, Color(0.55, 0.33, 0.15))
	canvas.draw_rect(Rect2(body.position + Vector2(0, 4), Vector2(20, 2)), Color(0.95, 0.78, 0.25))
	canvas.draw_rect(Rect2(center - Vector2(2, 1), Vector2(4, 4)), Color(0.95, 0.78, 0.25))
	canvas.draw_rect(body, Color(0.25, 0.14, 0.05), false, 1.0)


## Placeholder healing pickup: a green disc with a white cross, drawn whether buried or dug out.
func _draw_heal(canvas: CanvasItem, center: Vector2) -> void:
	canvas.draw_circle(center, 9.0, Color(0.2, 0.75, 0.3))
	canvas.draw_rect(Rect2(center - Vector2(2, 6), Vector2(4, 12)), Color.WHITE)
	canvas.draw_rect(Rect2(center - Vector2(6, 2), Vector2(12, 4)), Color.WHITE)
	canvas.draw_circle(center, 9.0, Color(0.08, 0.35, 0.12), false, 1.0)


## Outline of a chest still under dirt, shown only while reveal_buried_chests is on.
func _draw_buried_chest(canvas: CanvasItem, center: Vector2) -> void:
	var body := Rect2(center - Vector2(10, 7), Vector2(20, 14))
	canvas.draw_rect(body, Color(0.95, 0.78, 0.25, 0.35))
	canvas.draw_rect(body, Color(0.95, 0.78, 0.25), false, 2.0)


## Draws every unbroken barrier in view as a full-width metal plate; damage tints it toward red.
func _draw_barriers() -> void:
	var span := float(profile.rows_per_layer() * TILE)
	var half := barrier_thickness * 0.5
	var first := maxi(floori((_view.position.y - half) / span), 1)
	var last := floori((_view.end.y + half) / span)
	for layer in range(first, last + 1):
		if not barrier_alive(layer):
			continue
		var damaged := 1.0 - barrier_fraction(layer)
		var plate := Color(0.62, 0.64, 0.7).lerp(Color(0.85, 0.2, 0.15), damaged)
		var left := _view.position.x - TILE
		var wall := Rect2(left, barrier_y(layer) - half, _view.size.x + TILE * 2, barrier_thickness)
		draw_rect(wall, plate)
		draw_rect(Rect2(wall.position, Vector2(wall.size.x, 2.0)), plate.lightened(0.45)) # highlight
		draw_rect(Rect2(wall.position + Vector2(0, wall.size.y - 2.0), Vector2(wall.size.x, 2.0)), plate.darkened(0.45))


## Editor-only preview: the real terrain is generated while playing, so show a sample of each of the
## first layers (a patch of tiles, with the layer name above) and a row of the gems.
func _draw_preview() -> void:
	if profile == null:
		return
	_override_by_layer.clear()
	for o in overrides:
		if o:
			_override_by_layer[o.layer_index] = o
	var cols := 14
	var left := -cols / 2
	draw_rect(Rect2(left * TILE, -GRASS_HEIGHT, cols * TILE, GRASS_HEIGHT), GRASS_COLOR)
	var row := 0
	for layer in PREVIEW_LAYERS:
		var first := layer * profile.rows_per_layer()
		draw_string(ThemeDB.fallback_font, Vector2(left * TILE, row * TILE - 4.0),
			"Layer %d: %s (preview)" % [layer + 1, layer_name(first)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		# Reuse the real tile drawing, shifted from the layer's real rows into the preview grid.
		draw_set_transform(Vector2(0.0, (row - first) * TILE))
		for y in PREVIEW_ROWS:
			for x in range(left, left + cols):
				_draw_dirt(x, first + y, 1.0)
		draw_set_transform(Vector2.ZERO)
		row += PREVIEW_ROWS + 1
	draw_string(ThemeDB.fallback_font, Vector2(left * TILE, row * TILE - 4.0), "Gems (preview)",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	for i in gem_defs.size():
		if gem_defs[i]:
			gem_defs[i].draw_at(self, Vector2(left + i + 0.5, row + 0.5) * TILE, TILE)
