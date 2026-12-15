@tool
class_name TerrainProfile
extends Resource
## Formula for the endless ground. Any layer without a LayerDef override uses this,
## so deeper layers need no data files.

## Rows per depth layer (at least 1).
@export_range(1, 1000, 1, "or_greater") var layer_height := 40
## Tile HP in layer 0.
@export var base_hp := 10.0
## HP multiplier for each deeper layer (tile_hp = base_hp * hp_growth ^ layer).
@export var hp_growth := 1.8
## Colour of layer 0; deeper layers shift hue and darken.
@export var base_color := Color(0.55, 0.36, 0.2)
@export var hue_step := 0.07
@export var darken_per_layer := 0.04
## Art for the dirt tiles of every layer that has no tile texture of its own. Tiles are 32x32 px.
## It is multiplied by each layer's colour, so draw it light/grey to let the layer colours show through.
## If empty, flat colours are drawn.
@export var tile_texture: Texture2D
## Several tile pictures side by side in one image (for variety). Number of columns; 1 = a single tile.
@export var tile_variants := 1


## `layer_height`, never below 1 (a 0 typed into the inspector would divide by zero, #32).
func rows_per_layer() -> int:
	return maxi(layer_height, 1)


func layer_of(row: int) -> int:
	return maxi(row, 0) / rows_per_layer()


func hp_for_layer(layer: int) -> float:
	return base_hp * pow(hp_growth, layer)


func color_for_layer(layer: int) -> Color:
	var h := fposmod(base_color.h + layer * hue_step, 1.0)
	var c := Color.from_hsv(h, base_color.s, base_color.v)
	return c.darkened(clampf(layer * darken_per_layer, 0.0, 0.6))
