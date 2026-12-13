extends PanelContainer
## Developer performance overlay: FPS, frame times, physics steps per frame, render times, terrain
## chunk redraws, draw calls, memory, node counts and enemies alive, read a few times a second. The dev panel adds it and
## shows it while DevMode.perf_overlay is on. Sits in the top-right corner, clear of the HUD and the
## dev status line. Keeps updating while the game is paused (the panel pauses it).
## Lives in scripts/dev/, which production builds leave out.

## Seconds between refreshes, so the numbers stay readable.
const INTERVAL := 0.25

var _label: Label
var _since_update := 0.0
# Counters at the last refresh, so each refresh shows averages per frame since the one before.
var _last_frames := 0
var _last_physics := 0
var _last_redraws := 0
var _last_redraw_usec := 0
var _measuring := false
var _worst_frame := 0.0 # longest frame (seconds) since the last refresh, so short dips show up


func _init() -> void:
	name = "PerfOverlay"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.set_content_margin_all(6)
	add_theme_stylebox_override("panel", bg)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 14)
	add_child(_label)
	# Top-right corner, growing leftwards as the text widens.
	anchor_left = 1.0
	anchor_right = 1.0
	offset_right = -12
	offset_top = 8
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_set_measuring(visible and is_inside_tree())
		if visible:
			refresh()
	elif what == NOTIFICATION_EXIT_TREE:
		_set_measuring(false)


## Render timing costs a little (GPU timer queries), so it is only on while the overlay shows.
func _set_measuring(on: bool) -> void:
	if on == _measuring or not is_inside_tree():
		return
	_measuring = on
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)


func _process(delta: float) -> void:
	if not visible:
		return
	_since_update += delta
	_worst_frame = maxf(_worst_frame, delta)
	if _since_update >= INTERVAL:
		refresh()


## Rereads the stats now.
func refresh() -> void:
	_since_update = 0.0
	_label.text = stats_text()


func text() -> String:
	return _label.text


func stats_text() -> String:
	var enemies := 0
	var terrain: Node = null
	if is_inside_tree():
		enemies = get_tree().get_nodes_in_group("enemies").size()
		var run := get_tree().current_scene
		if run and "terrain" in run:
			terrain = run.terrain
	var frames := maxi(Engine.get_process_frames() - _last_frames, 1)
	var physics_steps := Engine.get_physics_frames() - _last_physics
	_last_frames = Engine.get_process_frames()
	_last_physics = Engine.get_physics_frames()
	var vp := get_viewport().get_viewport_rid() if is_inside_tree() else RID()
	var terrain_line := "Terrain redraws -"
	if terrain:
		var redraws: int = terrain.chunk_redraws - _last_redraws
		var usec: int = terrain.chunk_draw_usec - _last_redraw_usec
		_last_redraws = terrain.chunk_redraws
		_last_redraw_usec = terrain.chunk_draw_usec
		terrain_line = "Terrain redraws %.1f/frame  %.2f ms" % [float(redraws) / frames, usec / 1000.0 / frames]
	var worst := _worst_frame
	_worst_frame = 0.0
	var lines := PackedStringArray([
		"FPS %d  Worst frame %.1f ms" % [Performance.get_monitor(Performance.TIME_FPS), worst * 1000.0],
		"Frame %.2f ms  Physics %.2f ms" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0],
		"Physics steps %.2f/frame" % (float(physics_steps) / frames),
		"Render CPU %.2f ms  GPU %.2f ms" % [
			RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
			RenderingServer.viewport_get_measured_render_time_gpu(vp)] if vp.is_valid() else "Render -",
		terrain_line,
		"Draw calls %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"Static mem %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		"Nodes %d  Orphans %d" % [
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
		"Enemies %d" % enemies,
	])
	return "\n".join(lines)
