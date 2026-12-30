# SPDX-License-Identifier: MIT
extends Station
## A marble maze on a table. Tilt the controller (motion sensors) to tilt the board and roll the ball
## into the hole; every knock on a wall is felt in the hands, and the rolling hums. The left stick tilts
## it too.

signal solved

const HALF := 2.4           # board half-size
const BALL := 0.2
const PIVOT := 1.35         # height of the board's tilt centre; at full tilt its corners stay off the floor
const GOAL := Vector2(1.8, -1.8)
const START := Vector2(-1.8, 1.8)
# walls: [center x, center z, half x, half z] in board space
const WALLS := [
	[-0.6, 1.2, 0.12, 1.2], [0.6, -0.2, 0.12, 1.4], [1.2, 1.2, 1.2, 0.12],
	[-1.6, -0.6, 0.8, 0.12], [-0.6, -1.6, 0.12, 0.8], [1.6, -1.0, 0.8, 0.12],
]

var _board: Node3D
var _ball: MeshInstance3D
var _pos := START
var _vel := Vector2.ZERO
var _tilt := Vector2.ZERO
var _rest := Vector3.ZERO       # gravity as you held the controller when you started (sum, then unit)
var _calib := 0
var _side := Vector3.RIGHT       # controller axes for "tilt left/right" and "tilt away/toward you",
var _away := Vector3.FORWARD     # both at right angles to that gravity
var _grav := Vector3.ZERO        # smoothed gravity now
var _done := false
var _won_t := 0.0


func _ready() -> void:
	title = "Tilt maze"
	usable = true
	radius = 4.0
	var wood := Art.toon(Color("#a0673a"), true)
	# one post in the middle with a ball joint on top, so the tilting board clears everything under it
	add_child(Art.mesh(Art.cylinder(0.9, 1.1, 0.16, 24), wood, Vector3(0, 0.08, 0)))
	add_child(Art.mesh(Art.cylinder(0.16, 0.24, 1.0, 16), wood, Vector3(0, 0.66, 0)))
	add_child(Art.mesh(Art.sphere(0.14, 10), Art.pbr("steel", Color("#dde3ea"), 2.0, 0.9), Vector3(0, PIVOT - 0.2, 0)))
	_board = Node3D.new()
	_board.position.y = PIVOT
	add_child(_board)
	_board.add_child(Art.mesh(Art.box(Vector3(HALF * 2 + 0.3, 0.12, HALF * 2 + 0.3)), Art.toon(Color("#e9d8b4"), true)))
	var frame := Art.toon(Color("#5fe0c0"))
	for s in [-1, 1]:
		_board.add_child(Art.mesh(Art.box(Vector3(HALF * 2 + 0.3, 0.3, 0.15)), frame, Vector3(0, 0.15, s * (HALF + 0.08))))
		_board.add_child(Art.mesh(Art.box(Vector3(0.15, 0.3, HALF * 2 + 0.3)), frame, Vector3(s * (HALF + 0.08), 0.15, 0)))
	for w in WALLS:
		_board.add_child(Art.mesh(Art.box(Vector3(w[2] * 2, 0.28, w[3] * 2)), frame, Vector3(w[0], 0.15, w[1])))
	var hole := Art.mesh(Art.cylinder(0.3, 0.3, 0.02, 20), Art.unshaded(Color("#1d2433")), Vector3(GOAL.x, 0.065, GOAL.y))
	_board.add_child(hole)
	var flag := Art.mesh(Art.box(Vector3(0.02, 0.6, 0.02)), Art.toon(Color.WHITE), Vector3(GOAL.x + 0.25, 0.36, GOAL.y))
	_board.add_child(flag)
	_board.add_child(Art.mesh(Art.box(Vector3(0.25, 0.16, 0.02)), Art.toon(Color("#ff5d5d")), Vector3(GOAL.x + 0.38, 0.58, GOAL.y)))
	_ball = Art.mesh(Art.sphere(BALL, 10), Art.toon(Color("#478cbf"), true))
	_board.add_child(_ball)
	solid(Vector3(4.9, 1.5, 4.9), Vector3(0, 0.75, 0))
	_place_ball()


func mark_done() -> void:
	_done = true


func view() -> Transform3D:
	return Transform3D(Basis(), to_global(Vector3(0, 6.3, 4.2))).looking_at(to_global(Vector3(0, 1.3, 0.3)), Vector3.UP)


func prompt() -> Array:
	if not in_use:
		return super.prompt()
	return [["tilt", "Tilt the controller to roll the ball"], ["square", "Re-centre"], ["circle", "Done"]]


func use() -> void:
	super.use()
	Pad.motion(true)
	_recentre()


func leave() -> void:
	super.leave()
	Pad.motion(false)
	_tilt = Vector2.ZERO
	world.zone_light()


func _recentre() -> void:
	_calib = 10
	_rest = Vector3.ZERO
	_grav = Vector3.ZERO


func _place_ball() -> void:
	_pos = START
	_vel = Vector2.ZERO
	_ball.position = Vector3(_pos.x, 0.06 + BALL, _pos.y)
	_ball.scale = Vector3.ONE


func tick(delta: float) -> void:
	if not in_use:
		_tilt = _tilt.lerp(Vector2.ZERO, minf(1.0, delta * 4.0))
		_board.rotation = Vector3(_tilt.y, 0, -_tilt.x)
		return
	# tilt from the accelerometer, relative to how the controller was held when you started
	# The way you hold it is level: tilting is how far gravity moves away from that, measured across the
	# controller (left/right) and along the direction that tips it away from you, whatever its angle.
	var want := Vector2.ZERO
	var a := Pad.accelerometer()
	if Input.is_action_just_pressed("punch"):
		_recentre()
		Sfx.play("tick", -4.0)
	if a.length() > 0.5:
		var g := a.normalized()
		if _calib > 0:
			_rest += g
			_calib -= 1
			if _calib == 0:
				_rest = _rest.normalized()
				var up := _rest * (signf(_rest.y) if absf(_rest.y) > 0.05 else 1.0)
				_side = (Vector3.RIGHT - up * Vector3.RIGHT.dot(up)).normalized()
				_away = up.cross(_side).normalized()
				_grav = _rest
		else:
			_grav = _grav.lerp(g, minf(1.0, delta * 20.0))
			var d := _grav - _rest
			want = Vector2(d.dot(_side), d.dot(_away)) * 1.15
			if want.length() < 0.03:
				want = Vector2.ZERO
	var stick := Pad.move()
	if stick != Vector2.ZERO:
		want = stick * 0.3
	want = want.limit_length(0.32)
	_tilt = _tilt.lerp(want, minf(1.0, delta * 12.0))
	_board.rotation = Vector3(_tilt.y, 0, -_tilt.x)

	if _won_t > 0.0:
		_won_t -= delta
		_ball.scale = Vector3.ONE * maxf(0.0, _won_t)
		if _won_t <= 0.0:
			_place_ball()
		return

	_vel += _tilt * 26.0 * delta
	_vel *= 1.0 - 0.6 * delta
	var next := _pos + _vel * delta
	var knock := 0.0
	# the frame
	for axis in 2:
		var lim := HALF - BALL
		if absf(next[axis]) > lim:
			next[axis] = signf(next[axis]) * lim
			knock = maxf(knock, absf(_vel[axis]))
			_vel[axis] *= -0.35
	# the inner walls (circle against box)
	for w in WALLS:
		var c := Vector2(w[0], w[1])
		var h := Vector2(w[2], w[3])
		var q := (next - c).clamp(-h, h) + c
		var off := next - q
		if off.length() < BALL:
			var n := off.normalized() if off.length() > 0.0001 else Vector2.UP
			next = q + n * BALL
			var vn := _vel.dot(n)
			if vn < 0.0:
				knock = maxf(knock, -vn)
				_vel -= n * vn * 1.35
	_pos = next
	_ball.position = Vector3(_pos.x, 0.06 + BALL, _pos.y)
	_ball.rotate(Vector3(_vel.y, 0, -_vel.x).normalized() if _vel.length() > 0.01 else Vector3.UP, _vel.length() * delta / BALL)
	if knock > 0.4:
		Pad.rumble(clampf(knock * 0.25, 0.1, 0.8), clampf(knock * 0.1, 0.0, 0.4), 0.05)
		Sfx.play("step_wood", clampf(-20.0 + knock * 5.0, -20.0, -4.0), 1.4)
	elif _vel.length() > 0.3 and Engine.get_process_frames() % 3 == 0:
		Pad.rumble(clampf(_vel.length() * 0.05, 0.0, 0.2), 0.0, 0.06)
	if _pos.distance_to(GOAL) < 0.22:
		_won_t = 1.0
		Sfx.play("fanfare", -4.0)
		Pad.rumble(0.5, 0.6, 0.3)
		Pad.flash(Color("#5fe0c0"))
		if not _done:
			_done = true
			solved.emit()
