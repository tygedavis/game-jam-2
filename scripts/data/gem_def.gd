@tool
class_name GemDef
extends Resource
## A buried gem: its tile's dirt must be dug away, then the gem itself dug out. Add one by creating a GemDef .tres and listing it on the Terrain node.

@export var display_name := "Gem"
## What it's worth (to the owner, later). Shown on the results screen.
@export var value := 1
## How much digging it takes to break the gem out once the dirt around it is gone (above 0).
@export_range(0.01, 1000, 0.01, "or_greater") var durability := 20.0
## Relative chance among the gems available at a depth (0 = never; negative counts as 0).
@export_range(0, 100, 0.01, "or_greater") var weight := 1.0
## Shallowest layer (0 = topsoil) where it can appear.
@export var min_layer := 0
## Art, drawn centred in the tile it is buried in (tiles are 32x32 px; art is drawn at its own
## size). Drag a PNG here: a static image or a sprite sheet. If empty, a coloured dot is drawn.
@export var sprite: Texture2D
## Sprite sheet layout: columns and rows (1 and 1 for a single static image).
@export_range(1, 64, 1, "or_greater") var sprite_hframes := 1
@export_range(1, 64, 1, "or_greater") var sprite_vframes := 1
## Sprite sheet animation speed, frames per second.
@export var sprite_fps := 8.0
## Placeholder dot colour, used only when no sprite is set.
@export var color := Color(0.9, 0.9, 0.9)

@export_group("Breaking")
## Crack stages, one row of same-sized frames from whole (left) to most cracked (right).
## Shown while the gem is being dug out. If empty, `sprite` is shown instead.
@export var fracture_sheet: Texture2D
## Number of frames in `fracture_sheet`.
@export_range(1, 64, 1, "or_greater") var fracture_frames := 3
## Shard pieces that fly out and are absorbed when the gem breaks (any number, usually 3).
@export var shards: Array[Texture2D] = []


## Draws this gem centred on `center` (placeholder dot if there is no sprite).
func draw_at(canvas: CanvasItem, center: Vector2, tile_size: float) -> void:
	if sprite == null:
		canvas.draw_circle(center, tile_size * 0.22, color)
		return
	# Guard against 0 typed into the inspector (#32): treat it as 1 instead of dividing by zero.
	var cols := maxi(sprite_hframes, 1)
	var rows := maxi(sprite_vframes, 1)
	var frames := cols * rows
	var frame := 0
	if frames > 1 and sprite_fps > 0.0:
		frame = int(Time.get_ticks_msec() / 1000.0 * sprite_fps) % frames
	var cell := Vector2(sprite.get_width() / float(cols), sprite.get_height() / float(rows))
	var src := Rect2(Vector2(frame % cols, frame / cols) * cell, cell)
	canvas.draw_texture_rect_region(sprite, Rect2(center - cell * 0.5, cell), src)


## Which crack stage (`fracture_sheet` frame) to show for this much durability left (1 = untouched).
## The stages split durability evenly: with 3 frames, whole above 2/3, cracked above 1/3, then badly cracked.
static func crack_stage(fraction: float, frames: int) -> int:
	if frames <= 1:
		return 0
	return clampi(int((1.0 - fraction) * frames), 0, frames - 1)


## Draws this gem centred on `center` as it is being dug out: the crack stage for `fraction`
## (durability left, 1 = untouched). Untouched gems, and gems without a fracture sheet, use `draw_at`.
func draw_breaking_at(canvas: CanvasItem, center: Vector2, tile_size: float, fraction: float) -> void:
	if fracture_sheet == null or fraction >= 1.0:
		draw_at(canvas, center, tile_size)
		return
	var frames := maxi(fracture_frames, 1)
	var cell := Vector2(fracture_sheet.get_width() / float(frames), fracture_sheet.get_height())
	var src := Rect2(Vector2(crack_stage(fraction, frames) * cell.x, 0.0), cell)
	canvas.draw_texture_rect_region(fracture_sheet, Rect2(center - cell * 0.5, cell), src)
