# SPDX-License-Identifier: MIT
class_name Hud
extends CanvasLayer
## On-screen bits: gear counter, zone name, button hints, a level meter, banners, the title card and
## the pause card (controls).

signal pause_toggled

const INK := Color("#1d2433")
const PANEL := Color("#1d2433d0")

var _gears: Label
var _gear_box: Control
var _zone: Label
var _prompt: HBoxContainer
var _prompt_panel: PanelContainer
var _meter: ProgressBar
var _banner: Label
var _title: Control
var _pause: Control
var _fade: ColorRect
var _stats: Label
var _stats_t := 0.0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var gp := _panel_box()
	gp.position = Vector2(40, 34)
	root.add_child(gp)
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 12)
	gp.add_child(gh)
	gh.add_child(Glyph.make("gear", 52))
	_gears = _text("0 / 0", 40)
	gh.add_child(_gears)
	_gear_box = gp

	_zone = _text("", 64)
	_zone.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_zone.position.y = 60
	_zone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_zone.modulate.a = 0.0
	root.add_child(_zone)

	_banner = _text("", 56)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.position.y -= 330
	_banner.modulate.a = 0.0
	root.add_child(_banner)

	_prompt_panel = _panel_box()
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_panel.position.y -= 50
	_prompt_panel.visible = false
	root.add_child(_prompt_panel)
	_prompt = HBoxContainer.new()
	_prompt.add_theme_constant_override("separation", 26)
	_prompt_panel.add_child(_prompt)

	_meter = ProgressBar.new()
	_meter.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	_meter.show_percentage = false
	_meter.max_value = 1.0
	_meter.custom_minimum_size = Vector2(36, 320)
	_meter.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_meter.position.x -= 90
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#ffd166")
	fill.set_corner_radius_all(14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = PANEL
	bg.set_corner_radius_all(14)
	_meter.add_theme_stylebox_override("fill", fill)
	_meter.add_theme_stylebox_override("background", bg)
	_meter.visible = false
	root.add_child(_meter)

	_title = _build_title()
	root.add_child(_title)
	_pause = _build_pause()
	_pause.visible = false
	root.add_child(_pause)

	_stats = _text("", 22, Color("#ffffffb0"))
	_stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_stats.position += Vector2(30, -50)
	root.add_child(_stats)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)


func _text(t: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(6, size / 6))
	return l


func _panel_box() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.set_corner_radius_all(30)
	sb.content_margin_left = 26
	sb.content_margin_right = 30
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


## Frame rate and graphics setting in a corner (L3 changes the setting).
func stats(fps: float, quality: String) -> void:
	_stats_t -= get_process_delta_time()
	if _stats_t > 0.0:
		return
	_stats_t = 0.5
	_stats.text = "%d FPS  ·  %s  (L3)" % [fps, quality]


func gears(n: int, total: int, bump := false) -> void:
	_gears.text = "%d / %d" % [n, total]
	if bump:
		_gear_box.pivot_offset = _gear_box.size * 0.5
		var tw := create_tween()
		tw.tween_property(_gear_box, "scale", Vector2.ONE * 1.25, 0.08)
		tw.tween_property(_gear_box, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)


func zone(name: String) -> void:
	_zone.text = name
	var tw := create_tween()
	tw.tween_property(_zone, "modulate:a", 1.0, 0.3)
	tw.tween_interval(1.8)
	tw.tween_property(_zone, "modulate:a", 0.0, 0.6)


func banner(text: String, color := Color("#ffd166")) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2.ONE * 0.6
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(_banner, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.6)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.5)


## Button hints: [[glyph, text], ...]; empty hides the bar.
func prompt(items: Array) -> void:
	for c in _prompt.get_children():
		c.queue_free()
	_prompt_panel.visible = not items.is_empty()
	for it in items:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.add_child(Glyph.make(it[0], 46))
		var l := _text(it[1], 30)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		_prompt.add_child(h)
	_prompt_panel.reset_size()


## A vertical level bar (microphone); below 0 hides it.
func meter(v: float) -> void:
	_meter.visible = v >= 0.0
	_meter.value = maxf(v, 0.0)


func _build_title() -> Control:
	var c := VBoxContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_theme_constant_override("separation", 8)
	var t := _text("GODOT'S PLAYGROUND", 132, Color("#ffffff"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("outline_size", 34)
	t.add_theme_color_override("font_outline_color", Color("#478cbf"))
	c.add_child(t)
	var s := _text("A DualSense playground for the Godot PS5 port", 36, Color("#e8f1ff"))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size.y = 140
	c.add_child(gap)
	var press := HBoxContainer.new()
	press.alignment = BoxContainer.ALIGNMENT_CENTER
	press.add_theme_constant_override("separation", 14)
	press.add_child(Glyph.make("cross", 56))
	press.add_child(_text("Play", 44))
	c.add_child(press)
	var tw := create_tween().set_loops()
	tw.tween_property(press, "modulate:a", 0.35, 0.8)
	tw.tween_property(press, "modulate:a", 1.0, 0.8)
	return c


func hide_title() -> void:
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _title.visible = false)


func _build_pause() -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var p := _panel_box()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(_text("PAUSED", 56))
	for row in [["stick", "Move  (right stick: camera, R3: behind you)"], ["cross", "Jump, again to hover, hold to glide"],
			["square", "Punch crates"], ["triangle", "Use a station"], ["circle", "Leave a station"],
			["r2", "Wind the spring (Spring Hill)"], ["touch", "Draw, click for the next tune"],
			["tilt", "Tilt maze (Workshop)"], ["mic", "Blow up the balloon (Workshop)"], ["stick", "L3: graphics (fast / shadows / sharp shadows)"], ["options", "Resume"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.add_child(Glyph.make(row[0], 44))
		var l := _text(row[1], 28)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		v.add_child(h)
	return dim


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not _title.visible:
		pause_toggled.emit()
		get_viewport().set_input_as_handled()


func paused(on: bool) -> void:
	_pause.visible = on


func fade(to: float, seconds := 0.4) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", to, seconds)
	return tw
