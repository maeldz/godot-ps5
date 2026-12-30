# SPDX-License-Identifier: MIT
extends Station
## R2 winds the spring: the trigger stiffens as you pull (adaptive trigger feedback), buzzes when it is
## fully wound, and letting go launches the robot; the harder the pull, the higher it goes.

const MIN_LAUNCH := 13.0
const MAX_LAUNCH := 26.0

var _plate: Node3D
var _coil: Node3D
var _pull := 0.0
var _max_pull := 0.0
var _bucket := -1
var _on := false


func _ready() -> void:
	title = "Spring"
	radius = 1.6
	add_child(Art.mesh(Art.cylinder(1.5, 1.7, 0.3, 28), Art.pbr("anti_slip", Color("#5a6a80"), 1.0, 0.7), Vector3(0, 0.15, 0)))
	_coil = Node3D.new()
	_coil.position.y = 0.3
	add_child(_coil)
	for i in 4:
		var t := TorusMesh.new()
		t.inner_radius = 0.8
		t.outer_radius = 0.95
		_coil.add_child(Art.mesh(t, Art.pbr("steel", Color("#dde3ea"), 2.0, 0.9), Vector3(0, 0.12 + i * 0.13, 0)))
	_plate = Node3D.new()
	_plate.position.y = 0.75
	add_child(_plate)
	_plate.add_child(Art.mesh(Art.cylinder(1.25, 1.25, 0.2, 28), Art.toon(Color("#ff5d5d"), true)))
	_plate.add_child(Art.mesh(Art.cylinder(0.7, 0.7, 0.21, 20), Art.toon(Color("#ffd166"))))
	solid(Vector3(2.4, 0.85, 2.4), Vector3(0, 0.425, 0), "metal")


func prompt() -> Array:
	return [["r2", "Pull to wind the spring, let go to launch"]] if _on else []


func enter() -> void:
	_on = true
	_bucket = -1


func exit() -> void:
	_on = false
	_pull = 0.0
	_max_pull = 0.0
	Pad.trigger_off(1)


func tick(delta: float) -> void:
	var r := robot()
	var standing := r.is_on_floor() and r.global_position.y > global_position.y + 0.6
	var p := Pad.r2() if standing else 0.0
	_pull = lerpf(_pull, p, minf(1.0, delta * 18.0))
	_max_pull = maxf(_max_pull, p)
	# the trigger gets stiffer in steps as the spring winds; a buzz when it is all the way in
	var bucket := -1 if not standing else (4 if p > 0.95 else int(p * 4.0))
	if bucket != _bucket:
		if bucket < 0:
			Pad.trigger_off(1)
		elif bucket == 4:
			Pad.trigger_vibration(1, 7, 6, 40)
		else:
			Pad.trigger_feedback(1, 1 + bucket * 2, 2 + bucket * 2)
		if bucket > _bucket and bucket > 0:
			Sfx.play("tick", -8.0, 0.8 + bucket * 0.15)
			Pad.rumble(0.15 * bucket, 0.0, 0.04)
		_bucket = bucket
	_plate.position.y = 0.75 - _pull * 0.38
	_coil.scale.y = 1.0 - _pull * 0.6
	if standing and p < 0.08 and _max_pull > 0.3:
		var v := lerpf(MIN_LAUNCH, MAX_LAUNCH, clampf((_max_pull - 0.3) / 0.65, 0.0, 1.0))
		r.launch(v)
		Sfx.play("spring", -2.0)
		Pad.rumble(0.3, 1.0, 0.25)
		world.cam.shake(0.6)
		Art.burst(get_parent(), global_position + Vector3.UP * 0.8, Color("#ffd166"), 12, 5.0, 0.12)
		Fx.ring(get_parent(), global_position + Vector3.UP * 0.3, Color("#ffd166"), 4.0, 0.45)
		Fx.dust(get_parent(), global_position + Vector3.UP * 0.4, Color("#d8e8c8"), 12, 1.0, 3.0)
		var tw := create_tween()
		tw.tween_property(_plate, "position:y", 1.1, 0.06)
		tw.tween_property(_plate, "position:y", 0.75, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_max_pull = 0.0
		_pull = 0.0
	elif not standing:
		_max_pull = 0.0
