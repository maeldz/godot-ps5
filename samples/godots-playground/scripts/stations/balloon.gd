# SPDX-License-Identifier: MIT
extends Station
## Blow into the controller's microphone: the pinwheel spins with your breath and the balloon fills
## up until it pops (and drops a gear the first time). It slowly lets air out if you stop.

signal popped

var _balloon: Node3D
var _skin: MeshInstance3D
var _wheel: Node3D
var _size := 0.0
var _spin := 0.0
var _done := false
var _wobble := 0.0
var _colors := [Color("#ff5d5d"), Color("#ffd166"), Color("#9b7bff"), Color("#4ecdc4")]
var _ci := 0


func _ready() -> void:
	title = "Blow up the balloon"
	usable = true
	radius = 2.6
	var metal := Art.pbr("steel", Color("#dde3ea"), 2.0, 0.9)
	add_child(Art.mesh(Art.cylinder(0.6, 0.7, 0.3, 20), Art.pbr("anti_slip", Color("#5a6a80"), 1.5, 0.7), Vector3(0, 0.15, 0)))
	add_child(Art.mesh(Art.cylinder(0.08, 0.08, 1.4, 10), metal, Vector3(0, 1.0, 0)))
	_balloon = Node3D.new()
	_balloon.position.y = 1.75
	add_child(_balloon)
	_skin = Art.mesh(Art.sphere(0.6, 14), Art.toon(_colors[0], true))
	_skin.position.y = 0.6
	_balloon.add_child(_skin)
	_balloon.add_child(Art.mesh(Art.cylinder(0.05, 0.1, 0.12, 8), Art.toon(_colors[0])))
	# pinwheel on its own stick
	add_child(Art.mesh(Art.cylinder(0.04, 0.04, 1.6, 8), metal, Vector3(1.1, 0.8, 0.2)))
	_wheel = Node3D.new()
	_wheel.position = Vector3(1.1, 1.6, 0.3)
	add_child(_wheel)
	for i in 4:
		var blade := Art.mesh(Art.box(Vector3(0.3, 0.45, 0.02)), Art.toon(_colors[i]), Vector3(0, 0.22, 0))
		var arm := Node3D.new()
		arm.rotation.z = TAU * i / 4.0
		arm.add_child(blade)
		blade.rotation.y = 0.5
		_wheel.add_child(arm)
	solid(Vector3(1.4, 0.4, 1.4), Vector3(0, 0.2, 0), "metal")
	_set_size(0.0)


func mark_done() -> void:
	_done = true


func view() -> Transform3D:
	return Transform3D(Basis(), to_global(Vector3(0.5, 2.3, 3.6))).looking_at(to_global(Vector3(0.5, 2.1, 0)), Vector3.UP)


func prompt() -> Array:
	if not in_use:
		return super.prompt()
	return [["mic", "Blow into the microphone" + ("" if Pad.ps5 else " (hold B)")], ["circle", "Done"]]


func use() -> void:
	super.use()
	Pad.mic_on()


func leave() -> void:
	super.leave()
	Pad.mic_off()
	world.hud.meter(-1.0)


func _set_size(s: float) -> void:
	_size = s
	var k := 0.45 + s * 1.0
	_skin.scale = Vector3(k, k * 1.12, k)
	_skin.position.y = 0.6 * k * 1.12


func tick(delta: float) -> void:
	var level := Pad.mic_level if in_use else 0.0
	_spin = lerpf(_spin, level * 30.0, minf(1.0, delta * 3.0))
	_wheel.rotation.z += _spin * delta
	_wobble += delta
	_balloon.rotation.z = sin(_wobble * 2.0) * 0.05
	if not in_use:
		if _size > 0.0:
			_set_size(maxf(0.0, _size - delta * 0.05))
		return
	world.hud.meter(level)
	if level > 0.15:
		_set_size(_size + level * delta * 0.22)
		if Engine.get_process_frames() % 4 == 0:
			Pad.rumble(0.05 + level * 0.25, 0.0, 0.08)
	else:
		_set_size(maxf(0.0, _size - delta * 0.04))
	if _size >= 1.0:
		_pop()


func _pop() -> void:
	var at := _skin.global_position
	Sfx.play("pop", 0.0)
	Pad.rumble(1.0, 1.0, 0.2)
	world.cam.shake(0.5)
	Art.burst(get_parent(), at, _colors[_ci], 24, 6.0, 0.12)
	Art.burst(get_parent(), at, Color.WHITE, 10, 4.0, 0.08)
	Fx.flare(get_parent(), at, _colors[_ci], 3.0, 0.3)
	_ci = (_ci + 1) % _colors.size()
	_skin.material_override = Art.toon(_colors[_ci], true)
	_set_size(0.0)
	if not _done:
		_done = true
		popped.emit()
