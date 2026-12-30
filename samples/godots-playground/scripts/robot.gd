# SPDX-License-Identifier: MIT
class_name Robot
extends CharacterBody3D
## The Godot robot: built from primitives, animated in code (walk, jump, hover, glide, punch, squash
## and stretch, blinking). Each surface under its feet sounds and rumbles differently.

signal stepped(surface: String)
signal landed(speed: float)
signal punched(at: Vector3, dir: Vector3)

const SPEED := 7.0
const GRAVITY := 30.0
const JUMP := 11.5
const HOVER := 9.0
const GLIDE_FALL := 2.2
const COYOTE := 0.12
const BUFFER := 0.12

const BLUE := Color("#478cbf")
const WHITE := Color("#f2f4f7")
const PUPIL := Color("#414042")
const DARK_BLUE := Color("#2c5c84")

## Set by the camera: movement is relative to where it looks.
var cam_yaw := 0.0
## Stations take the controls away while you use them.
var frozen := false
var surface := "grass"
var last_safe := Vector3.ZERO

var _model: Node3D
var _squash: Node3D
var _head: Node3D
var _eyes: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _ray: RayCast3D
var _jets: Array[CPUParticles3D] = []
var _shadow: MeshInstance3D
var _facing := 0.0
var _phase := 0.0
var _last_step := 0
var _coyote := 0.0
var _buffer := 0.0
var _hovered := false
var _gliding := false
var _punch := 0.0
var _squash_v := 0.0     # spring for squash and stretch
var _squash_x := 0.0
var _blink := 2.0
var _air_time := 0.0
var _fall_speed := 0.0
var _lean := 0.0
var _boost := false      # launched by something: no short-hop cut on the way up


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.5
	shape.shape = cap
	shape.position.y = 0.75
	add_child(shape)
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50)
	_build()
	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, -30, 0)
	_ray.position.y = 0.5
	add_child(_ray)
	_shadow = Art.blob(0.55)
	_shadow.top_level = true
	add_child(_shadow)
	last_safe = global_position


func _build() -> void:
	_model = Node3D.new()
	add_child(_model)
	_squash = Node3D.new()
	_model.add_child(_squash)
	var blue := Art.toon(BLUE, true)
	var white := Art.toon(WHITE, true)
	# body
	var torso := Art.mesh(Art.capsule(0.3, 0.72), white, Vector3(0, 0.6, 0))
	torso.scale = Vector3(1.0, 1.0, 0.85)
	_squash.add_child(torso)
	_squash.add_child(Art.mesh(Art.cylinder(0.31, 0.31, 0.1, 20), Art.toon(BLUE), Vector3(0, 0.52, 0)))
	# head: the Godot logo's face (gear teeth on top, wide-set eyes, little nose, zigzag mouth)
	_head = Node3D.new()
	_head.position = Vector3(0, 1.18, 0)
	_squash.add_child(_head)
	_eyes = build_head(_head, 1.0)
	# arms and legs hang from pivots so they can swing
	for s in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(0.38 * s, 0.82, 0)
		_squash.add_child(arm)
		arm.add_child(Art.mesh(Art.capsule(0.09, 0.42), white, Vector3(0, -0.18, 0)))
		arm.add_child(Art.mesh(Art.sphere(0.13, 8), blue, Vector3(0, -0.42, 0)))
		_arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(0.15 * s, 0.34, 0)
		_squash.add_child(leg)
		leg.add_child(Art.mesh(Art.capsule(0.1, 0.32), white, Vector3(0, -0.12, 0)))
		leg.add_child(Art.mesh(Art.box(Vector3(0.2, 0.12, 0.3)), blue, Vector3(0, -0.28, 0.05)))
		_legs.append(leg)
		# a little jet under each foot for the hover jump and the glide
		var jet := CPUParticles3D.new()
		jet.mesh = Art.sphere(0.06, 4)
		jet.material_override = Art.plastic(Color("#7fe8ff"), 0.4, 3.0)
		jet.amount = 18
		jet.lifetime = 0.28
		jet.direction = Vector3.DOWN
		jet.spread = 12.0
		jet.initial_velocity_min = 3.0
		jet.initial_velocity_max = 4.5
		jet.gravity = Vector3.ZERO
		var c := Curve.new()
		c.add_point(Vector2(0, 1))
		c.add_point(Vector2(1, 0))
		jet.scale_amount_curve = c
		jet.local_coords = false
		jet.emitting = false
		jet.position = Vector3(0, -0.36, 0.05)
		leg.add_child(jet)
		_jets.append(jet)


## The head of the Godot logo at scale k under `parent`; returns the two eye pivots (they blink and
## look around).
static func build_head(parent: Node3D, k: float) -> Array[Node3D]:
	var blue := Art.toon(BLUE, true)
	var white := Art.toon(WHITE, true)
	var flat_white := Art.toon(WHITE)
	var skull := Art.mesh(Art.sphere(0.5 * k, 18), blue)
	skull.scale = Vector3(1.28, 0.9, 1.0)
	parent.add_child(skull)
	# the gear teeth: two on top, one leaning out on each side
	for t in [[0.17, 0.42, 0.18], [-0.17, 0.42, -0.18], [0.5, 0.24, 0.95], [-0.5, 0.24, -0.95]]:
		var tooth := Art.mesh(Art.box(Vector3(0.2, 0.24, 0.34) * k), blue, Vector3(t[0], t[1], -0.02) * k)
		tooth.rotation.z = -t[2]
		parent.add_child(tooth)
	var eyes: Array[Node3D] = []
	for s in [-1, 1]:
		var eye := Node3D.new()
		eye.position = Vector3(0.3 * s, 0.06, 0.37) * k
		parent.add_child(eye)
		eye.add_child(Art.mesh(Art.sphere(0.17 * k, 12), white))
		eye.add_child(Art.mesh(Art.sphere(0.1 * k, 10), Art.toon(PUPIL), Vector3(0, 0, 0.11 * k)))
		eyes.append(eye)
	var nose := Art.mesh(Art.capsule(0.035 * k, 0.17 * k), flat_white, Vector3(0, 0.03, 0.47) * k)
	parent.add_child(nose)
	# the mouth: a white line that steps down and up across the lower face
	var hi := -0.15
	var lo := -0.23
	var xs := [-0.47, -0.31, -0.13, 0.13, 0.31, 0.47]
	var ys := [hi, lo, hi + 0.015, lo, hi]
	for i in 5:
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		var y: float = ys[i]
		_mouth_bar(parent, Vector3((x0 + x1) * 0.5, y, 0), Vector3(x1 - x0 + 0.04, 0.045, 0.06), k, flat_white)
		if i < 4:
			var ya: float = ys[i]
			var yb: float = ys[i + 1]
			_mouth_bar(parent, Vector3(x1, (ya + yb) * 0.5, 0), Vector3(0.045, absf(yb - ya) + 0.045, 0.06), k, flat_white)
	return eyes


## A piece of the mouth line, pushed out to sit on the curved face.
static func _mouth_bar(parent: Node3D, at: Vector3, size: Vector3, k: float, mat: Material) -> void:
	var nx := at.x / 0.64
	var ny := at.y / 0.45
	var z := 0.5 * sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
	var bar := Art.mesh(Art.box(size * k), mat, Vector3(at.x, at.y, z - 0.012) * k)
	bar.rotation.y = asin(clampf(nx * 0.9, -0.9, 0.9)) * 0.9
	parent.add_child(bar)


func facing() -> float:
	return _facing


func launch(v: float) -> void:
	velocity.y = v
	_boost = true
	_hovered = false
	_coyote = 0.0
	_kick_squash(-0.35)


func _kick_squash(amount: float) -> void:
	_squash_v += amount * 18.0


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO if frozen else Pad.move()
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, cam_yaw)
	var on_floor := is_on_floor()
	var ice := surface == "ice" and on_floor
	var accel := (5.0 if ice else 45.0) if on_floor else 16.0
	var target := dir * SPEED
	var hv := Vector3(velocity.x, 0, velocity.z)
	var rate := accel if target.length() > 0.1 else (1.5 if ice else (40.0 if on_floor else 6.0))
	hv = hv.move_toward(target, rate * delta)
	velocity.x = hv.x
	velocity.z = hv.z

	# jumping: coyote time, a jump buffer, a second hover jump, and glide while held on the way down
	_coyote = COYOTE if on_floor else _coyote - delta
	_buffer -= delta
	if not frozen and Input.is_action_just_pressed("jump"):
		_buffer = BUFFER
	if _buffer > 0.0:
		if _coyote > 0.0:
			velocity.y = JUMP
			_coyote = 0.0
			_buffer = 0.0
			_kick_squash(-0.3)
			Sfx.play_var("tps/jump", -4.0)
			Pad.rumble(0.25, 0.0, 0.06)
		elif not _hovered:
			velocity.y = HOVER
			_hovered = true
			_buffer = 0.0
			_kick_squash(-0.25)
			Sfx.play_var("double_jump", -6.0)
			Pad.rumble(0.3, 0.1, 0.08)
			Art.burst(get_parent(), global_position, Color(1, 1, 1), 8, 2.0, 0.1)
			Fx.ring(get_parent(), global_position - Vector3.UP * 0.05, Color("#9fe8ff"), 1.4, 0.3)
	if velocity.y <= 0.0:
		_boost = false
	if not on_floor and velocity.y > 0.0 and not _boost and not Input.is_action_pressed("jump"):
		velocity.y -= GRAVITY * delta # short hop when released early
	velocity.y -= GRAVITY * delta
	_gliding = not on_floor and _hovered and velocity.y < 0.0 and Input.is_action_pressed("jump") and not frozen
	if _gliding:
		velocity.y = maxf(velocity.y, -GLIDE_FALL)
		if Engine.get_physics_frames() % 6 == 0:
			Pad.rumble(0.05, 0.0, 0.1)
	if not on_floor:
		_fall_speed = -velocity.y

	# punch
	if not frozen and Input.is_action_just_pressed("punch") and _punch <= 0.0:
		_punch = 0.32
		var fwd := Vector3(sin(_facing), 0, cos(_facing))
		velocity += fwd * 3.0
		Sfx.play_var("punch", -5.0)
		punched.emit(global_position + fwd * 1.0 + Vector3.UP * 0.7, fwd)
	_punch -= delta

	move_and_slide()
	_after_move(delta, on_floor)


func _after_move(delta: float, was_on_floor: bool) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_ray.force_raycast_update()
		var col := _ray.get_collider()
		if col:
			surface = col.get_meta("surface", "grass")
		_hovered = false
		_air_time = 0.0
		if surface != "water":
			last_safe = global_position
	else:
		_air_time += delta
	if on_floor and not was_on_floor and _fall_speed > 4.0:
		var k := clampf(_fall_speed / 25.0, 0.0, 1.0)
		_kick_squash(0.25 + k * 0.3)
		Sfx.play_var("tps/land", lerpf(-14.0, -3.0, k))
		Pad.rumble(0.2 * k, 0.25 + 0.6 * k, 0.08 + 0.1 * k)
		Fx.dust(get_parent(), global_position + Vector3.UP * 0.15, DUST.get(surface, Color("#e8dcc0")), 5 + int(k * 8), 0.6 + k * 0.5, 1.0 + k * 1.5)
		if k > 0.45:
			Fx.ring(get_parent(), global_position, Color.WHITE, 1.5 + k * 1.5)
		landed.emit(_fall_speed)
		_fall_speed = 0.0
	if global_position.y < -4.0:
		Sfx.play("splash", -4.0)
		Pad.rumble(0.4, 0.4, 0.3)
		global_position = last_safe + Vector3.UP * 2.0
		velocity = Vector3.ZERO
	_animate(delta, on_floor)


func _animate(delta: float, on_floor: bool) -> void:
	var hv := Vector2(velocity.x, velocity.z)
	var speed := hv.length()
	if speed > 0.5 and not frozen:
		var want := atan2(velocity.x, velocity.z)
		var turn := wrapf(want - _facing, -PI, PI)
		_facing += turn * minf(1.0, delta * 14.0)
		_lean = lerpf(_lean, clampf(turn * 0.6, -0.4, 0.4), delta * 8.0)
	else:
		_lean = lerpf(_lean, 0.0, delta * 8.0)
	_model.rotation = Vector3(0, _facing, 0)

	# squash & stretch: a damped spring around 0 (positive = squashed)
	_squash_v += (-_squash_x * 220.0 - _squash_v * 14.0) * delta
	_squash_x += _squash_v * delta
	if not on_floor:
		_squash_x = lerpf(_squash_x, clampf(-velocity.y * 0.012, -0.15, 0.1), delta * 6.0)
	var sq := clampf(_squash_x, -0.4, 0.5)
	_squash.scale = Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
	_squash.rotation.z = -_lean * 0.5

	var t := Time.get_ticks_msec() / 1000.0
	var run := clampf(speed / SPEED, 0.0, 1.0)
	if on_floor:
		_phase += delta * (4.0 + speed * 1.6)
		var swing := sin(_phase) * 0.9 * run
		_legs[0].rotation.x = swing
		_legs[1].rotation.x = -swing
		_arms[0].rotation = Vector3(-swing * 0.8, 0, 0.1)
		_arms[1].rotation = Vector3(swing * 0.8, 0, -0.1)
		_squash.position.y = absf(sin(_phase)) * 0.08 * run + sin(t * 2.0) * 0.01 * (1.0 - run)
		_head.rotation.x = 0.08 * run
		var step := int(_phase / PI)
		if run > 0.25 and step != _last_step:
			_last_step = step
			stepped.emit(surface)
			_footstep()
	else:
		var spread := 1.25 if _gliding else 0.5
		_arms[0].rotation = Vector3(0, 0, lerp_angle(_arms[0].rotation.z, spread, delta * 10.0))
		_arms[1].rotation = Vector3(0, 0, lerp_angle(_arms[1].rotation.z, -spread, delta * 10.0))
		_legs[0].rotation.x = lerpf(_legs[0].rotation.x, -0.5, delta * 8.0)
		_legs[1].rotation.x = lerpf(_legs[1].rotation.x, 0.3, delta * 8.0)
		_squash.position.y = 0.0
		if _gliding:
			_head.rotation.y = sin(t * 9.0) * 0.08
	if _punch > 0.0:
		var k := sin(clampf(1.0 - _punch / 0.32, 0.0, 1.0) * PI)
		_arms[1].rotation = Vector3(-1.6 * k, 0, -0.1)
		_squash.rotation.y = -0.4 * k
	else:
		_squash.rotation.y = 0.0
	if not _gliding:
		_head.rotation.y = lerpf(_head.rotation.y, 0.0, delta * 8.0)

	var jets := not on_floor and (_gliding or (_hovered and velocity.y > 0.0))
	for j in _jets:
		j.emitting = jets
	# blink
	_blink -= delta
	var lid := 1.0
	if _blink < 0.12:
		lid = 0.1
		if _blink < 0.0:
			_blink = randf_range(2.0, 5.0)
	for e in _eyes:
		e.scale.y = lerpf(e.scale.y, lid, delta * 30.0)

	# blob shadow on whatever is below
	if _ray.is_colliding():
		var p := _ray.get_collision_point()
		_shadow.global_position = p + Vector3.UP * 0.03
		var h := global_position.y - p.y
		_shadow.scale = Vector3.ONE * clampf(1.0 - h * 0.06, 0.35, 1.0)
		_shadow.visible = Art.blobs_on
	else:
		_shadow.visible = false


## Dust colour kicked up by a landing, by surface.
const DUST := {"sand": Color("#e6cf9c"), "grass": Color("#d8e8c8"), "wood": Color("#d9c2a0"), "metal": Color("#d8dde4"), "ice": Color("#f0fbff")}


func _footstep() -> void:
	match surface:
		"sand":
			Sfx.play_var("step_sand", -8.0)
			Pad.rumble(0.0, 0.22, 0.09)
		"metal":
			Sfx.play_var("tps/step", -8.0, 0.06)
			Pad.rumble(0.55, 0.0, 0.035)
		"wood":
			Sfx.play_var("step_wood", -6.0)
			Pad.rumble(0.18, 0.2, 0.05)
		"ice":
			Sfx.play_var("step_ice", -10.0)
			Pad.rumble(0.08, 0.0, 0.03)
		_:
			Sfx.play_var("step_grass", -10.0)
			Pad.rumble(0.12, 0.0, 0.04)


func _process(_delta: float) -> void:
	# sliding on ice hisses in the hands
	if surface == "ice" and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 2.0:
		if Engine.get_process_frames() % 4 == 0:
			Pad.rumble(0.12, 0.0, 0.08)
