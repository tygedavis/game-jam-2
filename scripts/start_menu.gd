class_name StartMenu
extends CanvasLayer
## Title screen shown when the game launches, in front of the surface hub (issue #129). Continue
## (only with a save to continue) and New Game load the hub; New Game over an existing save asks
## first, then wipes it. Fullscreen toggles the window mode. Quit closes the game. Plain title text
## for now (art comes later) and no music.

const SURFACE_SCENE := "res://scenes/surface.tscn"
const TITLE := "Dover"

var _continue_button: Button
var _new_game_button: Button
var _fullscreen_button: CheckButton
var _quit_button: Button
var _main: VBoxContainer
## Asks before New Game wipes an existing save.
var _confirm: VBoxContainer
var _confirm_yes: Button
var _confirm_no: Button


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.08, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 40)
	center.add_child(stack)
	var title := Label.new()
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	stack.add_child(title)

	_main = _column(stack)
	_continue_button = _button(_main, "Continue", _start)
	_new_game_button = _button(_main, "New Game", _on_new_game)
	_fullscreen_button = CheckButton.new()
	_fullscreen_button.text = "Fullscreen"
	_fullscreen_button.button_pressed = is_fullscreen()
	_fullscreen_button.toggled.connect(set_fullscreen)
	_main.add_child(_fullscreen_button)
	_quit_button = _button(_main, "Quit", func() -> void: get_tree().quit())

	_confirm = _column(stack)
	var warn := Label.new()
	warn.text = "Start a new game?\nYour money and everything bought at the shop will be erased."
	warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm.add_child(warn)
	_confirm_yes = _button(_confirm, "Erase save and start", _new_game)
	_confirm_no = _button(_confirm, "Cancel (Esc)", _cancel_confirm)
	_confirm.visible = false

	# Nothing to continue on a fresh save: hide Continue so New Game is the first button.
	_continue_button.visible = has_save()
	_first_button().grab_focus()


## True if there is progress that New Game would erase.
func has_save() -> bool:
	return Save.money > 0 or not Save.unlocked.is_empty()


func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func set_fullscreen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	_fullscreen_button.set_pressed_no_signal(on)


func _first_button() -> Button:
	return _continue_button if _continue_button.visible else _new_game_button


func _on_new_game() -> void:
	if not has_save():
		_new_game()
		return
	_main.visible = false
	_confirm.visible = true
	# Focus the safe choice, so a stray Enter doesn't erase the save.
	_confirm_no.grab_focus()


func _cancel_confirm() -> void:
	_confirm.visible = false
	_main.visible = true
	_new_game_button.grab_focus()


func _new_game() -> void:
	Save.reset()
	_start()


func _start() -> void:
	get_tree().change_scene_to_file(SURFACE_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if _confirm.visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel_confirm()


func _column(parent: Node) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 20)
	col.custom_minimum_size.x = 280
	parent.add_child(col)
	return col


func _button(parent: Node, text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	return b
