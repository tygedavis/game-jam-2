class_name ChestMenu
extends CanvasLayer
## The pick-one menu shown when the drill opens a secondary weapon chest (#60). Pauses the game
## while open; number keys 1-4 or a click choose. The owner applies the pick from the `picked`
## signal and unpauses (like the return prompt). There is no way to close it without picking; a
## replace offer includes a "Keep" option.

signal picked(index: int)

## Clicks are ignored for this long after it opens: the drill is often shooting when it reaches a
## chest, and that click must not pick an option unseen (same idea as ReturnPrompt, #52).
const MOUSE_DELAY_MSEC := 750

var buttons: Array[Button] = []
var _title: Label
var _col: VBoxContainer
var _opened_at_msec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 14)
	center.add_child(_col)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_col.add_child(_title)


func is_open() -> bool:
	return visible


func title_text() -> String:
	return _title.text


## Shows the menu with one button per label and pauses the game.
func open(title: String, labels: Array[String]) -> void:
	for b in buttons:
		b.queue_free()
	buttons.clear()
	_title.text = title
	for i in labels.size():
		var b := Button.new()
		b.text = "%d. %s" % [i + 1, labels[i]]
		b.custom_minimum_size = Vector2(360, 0)
		b.pressed.connect(_pick.bind(i))
		_col.add_child(b)
		buttons.append(b)
	visible = true
	if not buttons.is_empty():
		buttons[0].grab_focus()
	_opened_at_msec = Time.get_ticks_msec()
	get_tree().paused = true


func _pick(index: int) -> void:
	if not visible:
		return
	visible = false
	picked.emit(index)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and Time.get_ticks_msec() - _opened_at_msec < MOUSE_DELAY_MSEC:
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var index: int = event.physical_keycode - KEY_1
	if index >= 0 and index < buttons.size():
		get_viewport().set_input_as_handled()
		_pick(index)
	elif event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled() # no closing without a pick; keeps the pause menu shut too
