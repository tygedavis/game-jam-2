class_name SfxDef
extends Resource
## One named sound effect, played with Sfx.play(name). Lives in data/sfx_library.tres.
## Several clips are picked at random each play, so two or three takes of a sound keep it from repeating.
## With no clips the sound is silent: code can call it before the audio exists.

## What code passes to Sfx.play(), e.g. &"dirt_break".
@export var name: StringName
## Clips to pick from at random. Put the files in assets/audio/sfx/. Empty means silent.
@export var streams: Array[AudioStream] = []
## Audio bus from default_bus_layout.tres. Falls back to Master if the bus doesn't exist.
@export var bus: StringName = &"SFX"
@export_range(-40.0, 12.0, 0.1, "suffix:dB") var volume_db := 0.0
## Random pitch range per play: 1.0 is none, 1.1 is about +/-10%.
@export_range(1.0, 2.0, 0.01) var random_pitch := 1.1
## Random volume change per play, in dB.
@export_range(0.0, 12.0, 0.1, "suffix:dB") var random_volume_db := 1.0
## How many copies of this sound can overlap. The oldest is cut off past this.
@export_range(1, 32) var max_voices := 4
## Calls closer together than this are ignored, so things that fire every frame don't stack up.
@export_range(0.0, 2.0, 0.01, "suffix:s") var min_interval := 0.0


## The clips that actually loaded (missing or empty slots are skipped).
func valid_streams() -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for s in streams:
		if s != null:
			out.append(s)
	return out
