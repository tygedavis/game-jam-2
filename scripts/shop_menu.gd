class_name ShopMenu
extends CanvasLayer
## The owner's shop (#61). Call open(); keys 1-9 or a click buy, Space/Esc close. It sells primary
## weapons, which are owned and equipped from here (#58), and unlocks: each secondary weapon and
## drill upgrade bought here can then turn up in chests (ShopCatalog).

signal closed

var _title: Label
var _box: VBoxContainer
## The things listed, in row order.
var _items: Array[Resource] = []


func _ready() -> void:
	layer = 10
	visible = false
	# The dev mode money toggle changes the wallet under an open shop (looked up by path, as the
	# shop must not depend on dev code).
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		dev.changed.connect(func() -> void:
			if visible:
				_refresh())
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	col.add_child(_box)
	var hint := Label.new()
	hint.text = "1-9 or click to buy or equip    Space / Esc to leave"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)


func open() -> void:
	visible = true
	_refresh()


func close() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	for child in _box.get_children():
		child.queue_free()
	_title.text = "THE OWNER'S SHOP    Money: %d" % Save.money
	_items = ShopCatalog.all()
	if _items.is_empty():
		var empty := Label.new()
		empty.text = "Nothing for sale yet"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_box.add_child(empty)
		return
	for i in _items.size():
		var b := Button.new()
		var item := _items[i]
		var equipped := item == Save.equipped_primary()
		b.text = "%d. %s" % [i + 1, row_text(item, Save.is_unlocked(item), equipped)]
		b.custom_minimum_size = Vector2(560, 40)
		var can_equip := ShopCatalog.is_primary(item) and Save.is_unlocked(item) and not equipped
		b.disabled = not (Save.can_unlock(item) or can_equip)
		b.pressed.connect(_buy.bind(i))
		_box.add_child(b)


## The text of one shop row: kind, name and description, then the price, or "Owned" once bought.
## A primary says what a click does: buy and equip, equip, or that it is already equipped.
static func row_text(r: Resource, owned: bool, equipped := false) -> String:
	var kind := "Drill"
	if r is WeaponDef:
		kind = "Primary" if ShopCatalog.is_primary(r) else "Weapon"
	var text := "%s: %s" % [kind, r.get("display_name")]
	var description: String = r.get("description")
	if description != "":
		text += " (%s)" % description.split("\n")[0]
	if not ShopCatalog.is_primary(r):
		return text + ("   Owned" if owned else "   Unlock for chests   Cost %d" % ShopCatalog.cost(r))
	if equipped:
		return text + "   Equipped"
	return text + ("   Owned   Equip" if owned else "   Buy and equip   Cost %d" % ShopCatalog.cost(r))


func _buy(i: int) -> void:
	if i < 0 or i >= _items.size():
		return
	var item := _items[i]
	# An owned primary is equipped; a primary bought here is equipped straight away.
	if ShopCatalog.is_primary(item) and Save.is_unlocked(item):
		if Save.equip_primary(item):
			_refresh()
	elif Save.unlock(item):
		if ShopCatalog.is_primary(item):
			Save.equip_primary(item)
		_refresh()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	# Only swallow the keys the shop uses, so other handlers (the dev panel) still see the rest.
	if key == KEY_ESCAPE or key == KEY_SPACE:
		get_viewport().set_input_as_handled()
		close()
	elif key >= KEY_1 and key <= KEY_9:
		get_viewport().set_input_as_handled()
		_buy(key - KEY_1)
