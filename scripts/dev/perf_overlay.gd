extends PanelContainer
## Developer performance overlay: FPS, frame times, draw calls, memory, node counts and enemies
## alive, read from the Performance singleton a few times a second. The dev panel adds it and
## shows it while DevMode.perf_overlay is on. Sits in the top-right corner, clear of the HUD and the
## dev status line. Keeps updating while the game is paused (the panel pauses it).
## Lives in scripts/dev/, which production builds leave out.

## Seconds between refreshes, so the numbers stay readable.
const INTERVAL := 0.25

var _label: Label
var _since_update := 0.0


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
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_since_update += delta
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
	if is_inside_tree():
		enemies = get_tree().get_nodes_in_group("enemies").size()
	var lines := PackedStringArray([
		"FPS %d" % Performance.get_monitor(Performance.TIME_FPS),
		"Frame %.2f ms  Physics %.2f ms" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0],
		"Draw calls %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"Static mem %.1f MB" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		"Nodes %d  Orphans %d" % [
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
		"Enemies %d" % enemies,
	])
	return "\n".join(lines)
