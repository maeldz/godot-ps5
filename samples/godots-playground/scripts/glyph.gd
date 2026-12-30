# SPDX-License-Identifier: MIT
class_name Glyph
extends Control
## A controller button drawn with shapes: cross, circle, square, triangle, r2, l2, touch, mic, stick,
## options, gear (the collectible).

var kind := "cross"
var tint := Color.WHITE


static func make(k: String, size := 44.0) -> Glyph:
	var g := Glyph.new()
	g.kind = k
	g.custom_minimum_size = Vector2(size, size)
	return g


func _draw() -> void:
	var s := size.y
	var c := Vector2(s, s) * 0.5
	var r := s * 0.5
	var ink := Color("#1d2433")
	var w := maxf(2.0, s * 0.08)
	match kind:
		"cross", "circle", "square", "triangle":
			draw_circle(c, r, ink)
			draw_circle(c, r - 2, Color("#2a3346"))
			var col: Color = {"cross": Color("#8fb4ff"), "circle": Color("#ff7a7a"),
					"square": Color("#f59adf"), "triangle": Color("#5fe0c0")}[kind]
			var k := r * 0.42
			match kind:
				"cross":
					draw_line(c - Vector2(k, k), c + Vector2(k, k), col, w, true)
					draw_line(c + Vector2(-k, k), c + Vector2(k, -k), col, w, true)
				"circle":
					draw_arc(c, k, 0, TAU, 24, col, w, true)
				"square":
					draw_rect(Rect2(c - Vector2(k, k) * 0.9, Vector2(k, k) * 1.8), col, false, w)
				"triangle":
					var pts := PackedVector2Array([c + Vector2(0, -k), c + Vector2(k * 0.95, k * 0.7), c + Vector2(-k * 0.95, k * 0.7), c + Vector2(0, -k)])
					draw_polyline(pts, col, w, true)
		"r2", "l2", "options":
			var rect := Rect2(Vector2(0, s * 0.12), Vector2(s * 1.0, s * 0.76))
			draw_style_box(_pill(ink), rect)
			if kind == "options":
				for i in 3:
					var y := s * (0.36 + 0.14 * i)
					draw_line(Vector2(s * 0.3, y), Vector2(s * 0.7, y), Color.WHITE, w * 0.6)
				return
			var txt: String = {"r2": "R2", "l2": "L2"}[kind]
			var f := get_theme_default_font()
			var fs := int(s * 0.42)
			var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
			draw_string(f, Vector2((s - ts.x) * 0.5, s * 0.5 + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		"touch":
			var rect := Rect2(Vector2(0, s * 0.2), Vector2(s * 1.0, s * 0.6))
			draw_style_box(_pill(ink, 6), rect)
			draw_circle(c + Vector2(s * 0.12, 0), s * 0.1, Color("#8fb4ff"))
		"mic":
			draw_circle(c, r, ink)
			draw_style_box(_pill(Color("#ffd166"), int(s * 0.12)), Rect2(c + Vector2(-s * 0.1, -s * 0.28), Vector2(s * 0.2, s * 0.36)))
			draw_arc(c + Vector2(0, -s * 0.02), s * 0.2, 0.2, PI - 0.2, 12, Color("#ffd166"), w * 0.7, true)
			draw_line(c + Vector2(0, s * 0.18), c + Vector2(0, s * 0.3), Color("#ffd166"), w * 0.7)
		"stick":
			draw_circle(c, r, ink)
			draw_circle(c, r * 0.55, Color("#3b4560"))
			draw_arc(c, r * 0.8, 0, TAU, 24, Color("#8a94ad"), 2.0, true)
		"tilt":
			draw_circle(c, r, ink)
			draw_set_transform(c, -0.35)
			draw_style_box(_pill(Color("#5fe0c0"), 4), Rect2(Vector2(-r * 0.7, -r * 0.22), Vector2(r * 1.4, r * 0.44)))
			draw_set_transform(Vector2.ZERO)
		"gear":
			var gold := tint if tint != Color.WHITE else Color("#ffc94a")
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2.from_angle(a)
				var p := d.orthogonal() * r * 0.18
				var pts := PackedVector2Array([c + d * r * 0.6 - p, c + d * r * 0.98 - p * 0.8, c + d * r * 0.98 + p * 0.8, c + d * r * 0.6 + p])
				draw_colored_polygon(pts, gold)
			draw_circle(c, r * 0.7, gold)
			draw_circle(c, r * 0.28, gold.darkened(0.45))
			draw_arc(c, r * 0.7, 0, TAU, 24, gold.darkened(0.3), 2.0, true)


func _pill(c: Color, radius := -1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	var rr := radius if radius >= 0 else int(size.y * 0.38)
	sb.set_corner_radius_all(rr)
	sb.anti_aliasing = true
	return sb
