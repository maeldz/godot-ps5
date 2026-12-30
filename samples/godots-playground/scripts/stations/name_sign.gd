# SPDX-License-Identifier: MIT
extends Station
## The welcome sign. Step in and the PS5 system keyboard opens; the name you type is painted on the
## sign, kept in the save, and the console greets you with a notification.

signal named(text: String)

var _label: Label3D
var _panel: PanelContainer
var _field: LineEdit
var player_name := ""


func _ready() -> void:
	title = "Sign your name"
	usable = true
	radius = 2.6
	var wood := Art.toon(Color("#a0673a"), true)
	for s in [-1, 1]:
		add_child(Art.mesh(Art.box(Vector3(0.2, 2.6, 0.2)), wood, Vector3(s * 1.6, 1.3, 0)))
	add_child(Art.mesh(Art.box(Vector3(3.8, 1.3, 0.16)), Art.toon(Color("#f3e2c0"), true), Vector3(0, 2.0, 0)))
	var top := Art.label("WELCOME TO GODOT'S PLAYGROUND", 34, Color("#478cbf"))
	top.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	top.position = Vector3(0, 2.38, 0.09)
	add_child(top)
	_label = Art.label("", 64, Color("#ff7a59"))
	_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	_label.position = Vector3(0, 1.85, 0.09)
	add_child(_label)
	solid(Vector3(3.8, 2.6, 0.3), Vector3(0, 1.3, 0))


func set_player_name(t: String) -> void:
	player_name = t
	_label.text = t if t != "" else "(your name here)"


func view() -> Transform3D:
	return Transform3D(Basis(), to_global(Vector3(0, 2.0, 4.5))).looking_at(to_global(Vector3(0, 1.9, 0)), Vector3.UP)


func prompt() -> Array:
	if not in_use:
		return super.prompt()
	return [["cross", "Type"], ["circle", "Cancel"]]


func use() -> void:
	super.use()
	if not _panel:
		_build_panel()
	_panel.visible = true
	_field.text = player_name if player_name != "" else Pad.user_name()
	_field.editable = true
	_field.caret_column = _field.text.length()
	var kb := get_node_or_null("/root/Ps5Keyboard")
	if not kb:
		_field.grab_focus() # desktop: type on the keyboard
		return
	# open the keyboard once the camera is there (cross on the field opens it again)
	get_tree().create_timer(0.35).timeout.connect(func():
		printerr("[Playground] sign: open keyboard in_use=", in_use)
		if in_use and not kb.is_open():
			kb.open(_field))


func leave() -> void:
	printerr("[Playground] sign: leave")
	if _panel:
		_panel.visible = false
		var kb := get_node_or_null("/root/Ps5Keyboard")
		if kb and kb.is_open():
			kb.close()
	get_viewport().gui_release_focus()
	super.leave()


func _build_panel() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1d2433e6")
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.position = Vector2(560, 700)
	_panel.custom_minimum_size = Vector2(800, 0)
	world.hud.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	var l := Label.new()
	l.text = "What should the sign say?"
	l.add_theme_font_size_override("font_size", 30)
	box.add_child(l)
	_field = LineEdit.new()
	_field.max_length = 20
	_field.add_theme_font_size_override("font_size", 34)
	_field.text_submitted.connect(_submit)
	box.add_child(_field)


func _submit(t: String) -> void:
	printerr("[Playground] sign: submitted '", t, "' in_use=", in_use)
	if not in_use:
		return
	_field.editable = false # no more Enter / cross on it until the next visit
	t = t.strip_edges()
	if t == "":
		leave()
		return
	set_player_name(t)
	Pad.notify("Welcome to Godot's Playground, %s!" % t)
	Sfx.play("fanfare", -4.0)
	Pad.rumble(0.3, 0.3, 0.2)
	Art.burst(get_parent(), global_position + Vector3.UP * 2.6, Color("#ffd166"), 20, 5.0, 0.1)
	named.emit(t)
	leave()

