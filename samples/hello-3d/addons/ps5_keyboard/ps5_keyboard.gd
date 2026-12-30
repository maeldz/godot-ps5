# SPDX-License-Identifier: MIT
extends Node
## Text entry with the pad for the PS5 build.
##
## Add as an autoload. It is active on the export feature "ps5" (custom feature of the export preset), or
## anywhere with --ps5-keyboard after "--" on the command line. Cross (ui_accept on the pad) on a focused
## LineEdit opens the PS5 system keyboard through the engine (DisplayServer.virtual_keyboard_show); Done
## submits the field (text_submitted), cancel leaves it unchanged.
##
## When the system keyboard is not available (another platform, or the system refused the dialog), the
## addon's own on-screen keyboard opens instead: the D-pad picks a key, cross types it, square erases,
## triangle is shift, R1 is OK (emits text_submitted), circle closes. Godot's own focus navigation
## (ui_up / ui_down ... on the D-pad) moves between the fields and buttons as usual.

const KEY := Vector2(56, 52)
const KEY_GAP := 6.0
const ROWS := ["1234567890", "qwertyuiop", "asdfghjkl@", "zxcvbnm._-"]
const ACCENT := Color("#B4FF35")
const INK := Color("#0C110D")
const EDGE := Color("#5E7A52")

## Font of the keys (null: the theme default).
@export var font: Font
@export var font_size := 24

var _layer: CanvasLayer
var _kb: PanelContainer
var _keys: Array[Button] = []     # row-major, specials last
var _cols: Array[int] = []        # keys per row
var _sel := 0
var _shift := false
var _field: LineEdit


static func enabled() -> bool:
	return OS.has_feature("ps5") or "--ps5-keyboard" in OS.get_cmdline_user_args()


func _ready() -> void:
	if not enabled():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 128
	add_child(_layer)
	_build()
	# Focus moves with the D-pad here: the keyboard opens on cross, not whenever a field gets focus.
	get_tree().node_added.connect(_no_keyboard_on_focus)
	for n in get_tree().root.find_children("*", "LineEdit", true, false):
		_no_keyboard_on_focus(n)
	get_viewport().gui_focus_changed.connect(func(c: Control):
		if c != _field and is_open():
			close())


func _no_keyboard_on_focus(n: Node) -> void:
	if n is LineEdit:
		(n as LineEdit).virtual_keyboard_show_on_focus = false


func is_open() -> bool:
	return _kb != null and _kb.visible


static func has_system_keyboard() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)


## Opens the keyboard on `field` (also what cross does on a focused LineEdit).
func open(field: LineEdit) -> void:
	field.grab_focus()
	if has_system_keyboard():
		# Focus alone already puts the field in editing mode (without the keyboard: show-on-focus is off),
		# and edit() does nothing on a field that is editing: stop and start again, which shows it.
		if field.is_editing():
			field.unedit()
		field.edit() # the engine opens the system keyboard
		if has_system_keyboard():
			return
		field.unedit() # refused: use ours
	_field = field
	_kb.visible = true
	_place()


func close() -> void:
	_kb.visible = false
	_field = null


func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton):
		return
	var b: int = event.button_index
	if not is_open():
		var focus := get_viewport().gui_get_focus_owner()
		if b == JOY_BUTTON_A and focus is LineEdit and (focus as LineEdit).editable:
			if event.pressed:
				open(focus)
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if not event.pressed:
		return
	match b:
		JOY_BUTTON_A:
			_keys[_sel].pressed.emit()
		JOY_BUTTON_X:
			_type("\b")
		JOY_BUTTON_Y:
			_set_shift(not _shift)
		JOY_BUTTON_RIGHT_SHOULDER:
			_type("\n")
		JOY_BUTTON_B:
			close()
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			_move(b)


func _build() -> void:
	_kb = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.05, 0.03, 0.94)
	box.border_color = EDGE
	box.set_border_width_all(2)
	box.set_content_margin_all(10)
	_kb.add_theme_stylebox_override("panel", box)
	_kb.visible = false
	_layer.add_child(_kb)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", KEY_GAP)
	_kb.add_child(rows)
	for r in ROWS:
		var row := _row(rows)
		for ch in r:
			_key(row, ch, KEY)
		_cols.append(r.length())
	var last := _row(rows)
	for spec in [["SHIFT", 2.0], ["SPACE", 4.6], ["DEL", 2.0], ["OK", 1.5]]:
		_key(last, spec[0], Vector2(KEY.x * spec[1] + KEY_GAP * (spec[1] - 1.0), KEY.y))
	_cols.append(4)
	_select(0)


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", KEY_GAP)
	parent.add_child(row)
	return row


func _key(row: HBoxContainer, label: String, size: Vector2) -> void:
	var k := Button.new()
	k.text = label
	k.custom_minimum_size = size
	k.focus_mode = Control.FOCUS_NONE
	if font:
		k.add_theme_font_override("font", font)
	k.add_theme_font_size_override("font_size", font_size)
	k.pressed.connect(_press.bind(label))
	row.add_child(k)
	_keys.append(k)


func _select(i: int) -> void:
	_sel = i
	for j in _keys.size():
		var on := j == i
		var s := StyleBoxFlat.new()
		s.bg_color = ACCENT if on else INK
		s.border_color = ACCENT if on else EDGE
		s.set_border_width_all(2 if on else 1)
		for state in ["normal", "hover", "pressed"]:
			_keys[j].add_theme_stylebox_override(state, s)
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			_keys[j].add_theme_color_override(c, INK if on else Color.WHITE)


func _move(b: int) -> void:
	var row := 0
	var start := 0
	while start + _cols[row] <= _sel:
		start += _cols[row]
		row += 1
	var col := _sel - start
	match b:
		JOY_BUTTON_DPAD_LEFT:
			col = posmod(col - 1, _cols[row])
		JOY_BUTTON_DPAD_RIGHT:
			col = posmod(col + 1, _cols[row])
		_:
			var frac := (col + 0.5) / _cols[row]
			row = posmod(row + (-1 if b == JOY_BUTTON_DPAD_UP else 1), _cols.size())
			col = clampi(int(frac * _cols[row]), 0, _cols[row] - 1)
	var idx := col
	for r in row:
		idx += _cols[r]
	_select(idx)


func _press(label: String) -> void:
	match label:
		"SHIFT":
			_set_shift(not _shift)
		"SPACE":
			_type(" ")
		"DEL":
			_type("\b")
		"OK":
			_type("\n")
		_:
			_type(label.to_upper() if _shift else label)


func _set_shift(on: bool) -> void:
	_shift = on
	for k in _keys:
		if k.text.length() == 1:
			k.text = k.text.to_upper() if on else k.text.to_lower()


func _type(s: String) -> void:
	if not is_instance_valid(_field):
		close()
		return
	_field.grab_focus()
	var col := _field.caret_column
	match s:
		"\b":
			if col > 0:
				_field.delete_text(col - 1, col)
		"\n":
			var f := _field
			close()
			f.text_submitted.emit(f.text)
			return
		_:
			_field.insert_text_at_caret(s)
	_field.text_changed.emit(_field.text)


func _place() -> void:
	_kb.reset_size()
	var view := get_viewport().get_visible_rect().size
	var top := view.y - _kb.size.y - 16.0
	# Keep the field in sight: if the keyboard would cover it, it goes to the top.
	if is_instance_valid(_field) and _field.get_global_rect().end.y > top:
		top = 16.0
	_kb.position = Vector2((view.x - _kb.size.x) * 0.5, top)
