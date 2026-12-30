# SPDX-License-Identifier: MIT
extends Station
## A chalkboard you paint on with the touchpad: each finger is a brush (a second finger paints in the
## next colour), square changes colour (the light bar shows it), cross wipes the board. The drawing is
## kept in user://drawing.png.

signal first_drawing

const W := 384
const H := 216
const BOARD := Vector2(4.0, 2.25)
const PALETTE := [Color("#ffffff"), Color("#ffd166"), Color("#ff5d5d"), Color("#7bd389"), Color("#4ecdc4"), Color("#f59adf")]
const BG := Color("#25423a")
const SAVE := "user://drawing.png"

var _img: Image
var _tex: ImageTexture
var _color := 0
var _last := {}           # finger id -> last pixel
var _dirty := false
var _painted := 0
var _rewarded := false


func _ready() -> void:
	title = "Draw with the touchpad"
	usable = true
	radius = 3.0
	var wood := Art.toon(Color("#a0673a"), true)
	for s in [-1, 1]:
		add_child(Art.mesh(Art.box(Vector3(0.18, 3.4, 0.18)), wood, Vector3(s * 2.2, 1.7, 0)))
	add_child(Art.mesh(Art.box(Vector3(4.5, 2.6, 0.12)), wood, Vector3(0, 2.15, -0.02)))
	add_child(Art.mesh(Art.box(Vector3(4.4, 0.12, 0.4)), wood, Vector3(0, 0.85, 0.15)))
	_img = Image.load_from_file(ProjectSettings.globalize_path(SAVE)) if FileAccess.file_exists(SAVE) else null
	if _img == null or _img.get_size() != Vector2i(W, H):
		_img = Image.create(W, H, false, Image.FORMAT_RGBA8)
		_img.fill(BG)
	else:
		_img.convert(Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	var q := QuadMesh.new()
	q.size = BOARD
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _tex
	var board := Art.mesh(q, m, Vector3(0, 2.15, 0.05))
	add_child(board)
	for i in PALETTE.size():
		add_child(Art.mesh(Art.box(Vector3(0.3, 0.12, 0.12)), Art.toon(PALETTE[i]), Vector3(-1.5 + i * 0.6, 0.97, 0.2)))
	solid(Vector3(4.6, 3.4, 0.5), Vector3(0, 1.7, -0.05))


func mark_done() -> void:
	_rewarded = true


func view() -> Transform3D:
	return Transform3D(Basis(), to_global(Vector3(0, 2.15, 4.2))).looking_at(to_global(Vector3(0, 2.15, 0)), Vector3.UP)


func prompt() -> Array:
	if not in_use:
		return super.prompt()
	return [["touch", "Draw"], ["square", "Colour"], ["cross", "Wipe"], ["circle", "Done"]]


func use() -> void:
	super.use()
	Pad.light(PALETTE[_color])


func leave() -> void:
	super.leave()
	_img.save_png(SAVE)
	world.zone_light()
	if _painted > 200 and not _rewarded:
		_rewarded = true
		first_drawing.emit()


func tick(_delta: float) -> void:
	if not in_use:
		return
	if Input.is_action_just_pressed("punch"):
		_color = (_color + 1) % PALETTE.size()
		Pad.light(PALETTE[_color])
		Sfx.play("tick", -4.0)
	if Input.is_action_just_pressed("jump"):
		_img.fill(BG)
		_dirty = true
		Sfx.play("splash", -10.0, 1.6)
		Pad.rumble(0.3, 0.2, 0.15)
	var seen := {}
	var fingers: Array = Pad.touches()
	for k in fingers.size():
		var f: Dictionary = fingers[k]
		var id: int = f.id
		var p: Vector2 = f.position
		var px := Vector2i(int(p.x * (W - 1)), int(p.y * (H - 1)))
		var col: Color = PALETTE[(_color + k) % PALETTE.size()]
		var from: Vector2i = _last.get(id, px)
		_line(from, px, col)
		_last[id] = px
		seen[id] = true
	for id in _last.keys():
		if not seen.has(id):
			_last.erase(id)
	if not fingers.is_empty() and Engine.get_process_frames() % 5 == 0:
		Pad.rumble(0.06, 0.0, 0.06) # chalk on the board
	if _dirty:
		_tex.update(_img)
		_dirty = false


func _line(a: Vector2i, b: Vector2i, c: Color) -> void:
	var n := maxi(1, int(Vector2(b - a).length() / 1.5))
	for i in n + 1:
		var p := Vector2(a).lerp(Vector2(b), float(i) / n)
		_dot(Vector2i(p.round()), c)


func _dot(p: Vector2i, c: Color) -> void:
	const R := 3
	for y in range(-R, R + 1):
		for x in range(-R, R + 1):
			if x * x + y * y > R * R:
				continue
			var q := p + Vector2i(x, y)
			if q.x >= 0 and q.y >= 0 and q.x < W and q.y < H:
				_img.set_pixelv(q, c)
	_painted += 1
	_dirty = true
