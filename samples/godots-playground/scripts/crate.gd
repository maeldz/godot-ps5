# SPDX-License-Identifier: MIT
class_name Crate
extends StaticBody3D
## A wooden crate. Punch it (square) and it bursts; some hide a gear.

signal broken(crate: Crate)

const WOOD := Color("#c98a4b")
const FRAME := Color("#8a5a2e")

var gear_id := ""
var _hits := 0
var _mesh: MeshInstance3D

static var _box_mesh: ArrayMesh
static var _frame_mesh: ArrayMesh


func _ready() -> void:
	set_meta("surface", "wood")
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3.ONE * 1.1
	c.shape = s
	c.position.y = 0.55
	add_child(c)
	if not _box_mesh:
		_box_mesh = Art.merge([[Art.box(Vector3.ONE * 1.0), Transform3D(Basis(), Vector3(0, 0.55, 0))]])
		var bars := []
		for x in [-1, 1]:
			for z in [-1, 1]:
				bars.append([Art.box(Vector3(0.14, 1.12, 0.14)), Transform3D(Basis(), Vector3(x * 0.5, 0.55, z * 0.5))])
				bars.append([Art.box(Vector3(1.12, 0.14, 0.14)), Transform3D(Basis(), Vector3(0, 0.55 + x * 0.5, z * 0.5))])
				bars.append([Art.box(Vector3(0.14, 0.14, 1.12)), Transform3D(Basis(), Vector3(x * 0.5, 0.55 + z * 0.5, 0))])
		_frame_mesh = Art.merge(bars)
	_mesh = Art.mesh(_box_mesh, Art.toon(WOOD))
	add_child(_mesh)
	add_child(Art.mesh(_frame_mesh, Art.toon(FRAME)))
	var sh := Art.blob(0.9)
	sh.position.y = 0.02
	add_child(sh)


func hit(dir: Vector3) -> void:
	_hits += 1
	if _hits < 2:
		Sfx.play_var("step_wood", -2.0)
		Pad.rumble(0.3, 0.3, 0.08)
		var tw := create_tween()
		tw.tween_property(self, "rotation:y", rotation.y + 0.15 * signf(dir.x + 0.01), 0.06)
		tw.tween_property(self, "rotation:y", rotation.y, 0.12)
		return
	Sfx.play_var("crate_break", -2.0)
	Pad.rumble(0.6, 0.8, 0.18)
	Art.burst(get_parent(), global_position + Vector3.UP * 0.6, WOOD, 18, 5.0, 0.2)
	Art.burst(get_parent(), global_position + Vector3.UP * 0.6, FRAME, 10, 4.0, 0.16)
	broken.emit(self)
	queue_free()
