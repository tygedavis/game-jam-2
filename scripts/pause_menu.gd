class_name PauseMenu
extends CanvasLayer
## Pause menu for dig runs (issue #100). The run opens it on Esc; Esc or Resume closes it. Back to
## Surface and Quit both abandon the run (Quit goes to the start menu, #129). The menu only pauses
## and unpauses; the owner decides what leaving does from the signals, like the return prompt.
## The surface hub uses it too, without the run-only parts (in_run = false): Resume and Quit only.

signal resumed
signal back_to_surface
signal quit

## Mouse clicks are ignored for this long after the menu opens, so a shot fired just as Esc is
## pressed can't press a button (same idea as ReturnPrompt, #52). Much shorter than the prompt's
## delay: the player opened this menu on purpose, and with the prompt's 750 ms a quick click on
## Resume was swallowed, so Resume seemed to need two clicks.
const MOUSE_DELAY_MSEC := 250

## False on the surface: there is no run to lose, so no Back to Surface button and no warning.
## Set before adding the menu to the tree.
var in_run := true

var _resume_button: Button
var _surface_button: Button
var _quit_button: Button
var _opened_at_msec := 0
## True if opening the menu is what paused the game. Closing then unpauses it; if something else
## had paused it, that thing owns the unpausing (same as the dev panel).
var _paused_by_us := false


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
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	center.add_child(col)
	var label := Label.new()
	label.text = "Paused"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(label)
	_resume_button = Button.new()
	_resume_button.text = "Resume (Esc)"
	_resume_button.pressed.connect(close)
	col.add_child(_resume_button)
	var lost := Label.new()
	lost.text = "Leaving loses the gems from this run."
	lost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(lost)
	_surface_button = Button.new()
	_surface_button.text = "Back to Surface"
	_surface_button.pressed.connect(_leave.bind(back_to_surface))
	col.add_child(_surface_button)
	lost.visible = in_run
	_surface_button.visible = in_run
	_quit_button = Button.new()
	_quit_button.text = "Quit to Title"
	_quit_button.pressed.connect(_leave.bind(quit))
	col.add_child(_quit_button)


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	visible = true
	# Focus only once shown: a hidden control can't hold focus (#42).
	_resume_button.grab_focus()
	_opened_at_msec = Time.get_ticks_msec()
	_paused_by_us = not get_tree().paused
	get_tree().paused = true


## Hides the menu and resumes the run (unpausing only if the menu paused it).
func close() -> void:
	if not visible:
		return
	_hide()
	resumed.emit()


func _leave(sig: Signal) -> void:
	_hide()
	sig.emit()


func _hide() -> void:
	visible = false
	if _paused_by_us and get_tree() != null:
		get_tree().paused = false
	_paused_by_us = false


func _exit_tree() -> void:
	if visible:
		_hide()


func _input(event: InputEvent) -> void:
	# _input runs before the buttons see the click, so swallowing the press here means a click
	# that started during the delay can't press a button when it is released either.
	if visible and event is InputEventMouseButton and Time.get_ticks_msec() - _opened_at_msec < MOUSE_DELAY_MSEC:
		get_viewport().set_input_as_handled()


## Esc closes the menu. Unhandled input, so the dev panel (which takes Esc in _input) closes first
## when it is open on top of the menu, and the menu stays open.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
