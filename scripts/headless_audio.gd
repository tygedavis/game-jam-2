extends Node
## Keeps audio from breaking headless runs (CI's export smoke test).
##
## With no audio device, Godot frees a played stream's playback only on a later
## audio tick, so any player that started before quit is reported as
## "resources still in use at exit". In headless mode this clears the stream of
## every audio player as it enters the tree, so play() does nothing there.
## New music and sound effects need no extra code.


func _enter_tree() -> void:
	if DisplayServer.get_name() != "headless":
		return
	get_tree().node_added.connect(_silence)


static func _silence(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		node.autoplay = false
		node.stream = null
