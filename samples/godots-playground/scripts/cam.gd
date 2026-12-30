# SPDX-License-Identifier: MIT
class_name Cam
extends Camera3D
## Follow camera: right stick orbits, it eases in behind the robot when you run, and stations can
## borrow it for a close view (focus / release). Before play it circles the island (orbit mode).

var target: Node3D
var yaw := 0.0
var pitch := -0.32
var distance := 8.5
var orbit := true

var _focus: Transform3D
var _focused := false
var _blend := 0.0
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _shake := 0.0
var _arm_len := 8.5


func _ready() -> void:
	fov = 60.0
	far = 400.0


func focus(t: Transform3D) -> void:
	_focus = t
	_focused = true


func release() -> void:
	_focused = false


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	if orbit:
		yaw += delta * 0.12
		var c := Vector3(0, 4, 0)
		global_position = c + Vector3(0, 18, 46).rotated(Vector3.UP, yaw)
		look_at(c)
		return
	if not target:
		return
	var look := Pad.look()
	if not _focused:
		yaw -= look.x * 2.6 * delta
		pitch = clampf(pitch - look.y * 1.6 * delta, -1.1, 0.25)
		if Input.is_action_just_pressed("cam_reset") and target is Robot:
			yaw = (target as Robot).facing() + PI
		# ease in behind the robot while it runs and the stick is idle
		if look == Vector2.ZERO and target is CharacterBody3D:
			var v := (target as CharacterBody3D).velocity
			var hv := Vector2(v.x, v.z)
			if hv.length() > 3.0:
				var behind := atan2(-v.x, -v.z)
				yaw = lerp_angle(yaw, behind, delta * 0.35 * clampf(hv.length() / 7.0, 0.0, 1.0))
	if target is Robot:
		(target as Robot).cam_yaw = yaw
	var center := target.global_position + Vector3.UP * 1.4
	_pos = _pos.lerp(center, minf(1.0, delta * 8.0)) if _pos != Vector3.ZERO else center
	var arm := Vector3(0, 0, distance).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	# pull in when something stands between the robot and the camera (snap in, ease back out)
	var want := distance
	var q := PhysicsRayQueryParameters3D.create(_pos, _pos + arm * 1.05)
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		want = maxf(1.5, _pos.distance_to(hit.position) - 0.4)
	_arm_len = want if want < _arm_len else move_toward(_arm_len, want, delta * 6.0)
	arm = arm.normalized() * _arm_len
	var follow := Transform3D(Basis(), _pos + arm).looking_at(_pos, Vector3.UP)
	_blend = move_toward(_blend, 1.0 if _focused else 0.0, delta * 2.2)
	var k := smoothstep(0.0, 1.0, _blend)
	global_transform = follow.interpolate_with(_focus, k) if k > 0.0 else follow
	if _shake > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 2.0)
		h_offset = randf_range(-1, 1) * _shake * 0.15
		v_offset = randf_range(-1, 1) * _shake * 0.15
	else:
		h_offset = 0.0
		v_offset = 0.0
