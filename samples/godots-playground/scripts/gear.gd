# SPDX-License-Identifier: MIT
class_name Gear
extends Area3D
## A golden gear to collect: spins, bobs, and pops into the counter when the robot touches it.

signal collected(gear: Gear)

const GOLD := Color("#ffc63a")

var id := ""
var _t := randf() * TAU
var _mesh: MeshInstance3D
var _base_y := 0.0
var _taken := false


func _ready() -> void:
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.8
	c.shape = s
	add_child(c)
	_mesh = Art.mesh(Art.gear_mesh(), Art.metal(GOLD))
	add_child(_mesh)
	var sh := Art.blob(0.4)
	sh.position.y = -0.95
	add_child(sh)
	_base_y = position.y
	body_entered.connect(_on_body)


## Pops out of something (a crate, a station) with a little hop before it can be picked up.
func pop_out() -> void:
	monitoring = false
	scale = Vector3.ONE * 0.1
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "position:y", _base_y + 1.2, 0.3).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:y", _base_y, 0.3).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): monitoring = true)


func _process(delta: float) -> void:
	_t += delta
	_mesh.rotation.y = _t * 2.2
	_mesh.position.y = sin(_t * 2.5) * 0.15


func _on_body(b: Node3D) -> void:
	if _taken or not (b is Robot):
		return
	_taken = true
	Sfx.play("gear", -4.0)
	Pad.rumble(0.5, 0.1, 0.12)
	Pad.flash(GOLD)
	Art.burst(get_parent(), global_position, GOLD, 14, 4.0, 0.1)
	Fx.flare(get_parent(), global_position, GOLD, 2.2, 0.35)
	collected.emit(self)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 1.6, 0.12)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.15)
	tw.tween_callback(queue_free)
