# SPDX-License-Identifier: MIT
extends Station
## A beach radio. Walk up and its tune plays from the controller's own speaker while the island
## music fades down; click the touchpad for the next tune.

const TUNES := ["radio_0", "radio_1", "radio_2"]
const NAMES := ["Steel drums", "Music box", "Chip march"]

var _player: AudioStreamPlayer
var _tune := 0
var _cones: Array[Node3D] = []
var _dial: Node3D
var _on := false
var _t := 0.0


func _ready() -> void:
	title = "Radio"
	radius = 4.5
	var body := Color("#ff7a59")
	var root := Node3D.new()
	root.position.y = 0.0
	add_child(root)
	# towel
	root.add_child(Art.mesh(Art.box(Vector3(2.6, 0.04, 1.6)), Art.toon(Color("#4ecdc4")), Vector3(0, 0.02, 0)))
	for i in 3:
		root.add_child(Art.mesh(Art.box(Vector3(2.62, 0.045, 0.18)), Art.toon(Color("#f3f0e6")), Vector3(0, 0.02, -0.5 + i * 0.5)))
	root.add_child(Art.mesh(Art.box(Vector3(1.4, 0.8, 0.5)), Art.toon(body, true), Vector3(0, 0.45, 0)))
	var handle := TorusMesh.new()
	handle.inner_radius = 0.45
	handle.outer_radius = 0.53
	var h := Art.mesh(handle, Art.pbr("painted_gun_metal", Color("#5a6a80"), 2.0, 0.7), Vector3(0, 0.85, 0))
	h.rotation.x = PI / 2
	h.scale = Vector3(1.2, 1, 0.6)
	root.add_child(h)
	for s in [-1, 1]:
		var cone := Node3D.new()
		cone.position = Vector3(0.38 * s, 0.42, 0.26)
		root.add_child(cone)
		var ring := Art.mesh(Art.cylinder(0.27, 0.27, 0.04, 20), Art.toon(Color("#3d4a5c")))
		ring.rotation.x = PI / 2
		cone.add_child(ring)
		var mid := Art.mesh(Art.sphere(0.14, 8), Art.toon(Color("#c7d0db")), Vector3(0, 0, 0.0))
		mid.scale.z = 0.4
		cone.add_child(mid)
		_cones.append(cone)
	_dial = Art.mesh(Art.box(Vector3(0.3, 0.12, 0.04)), Art.toon(Color("#ffd166"), false, 0.4), Vector3(0, 0.72, 0.26))
	root.add_child(_dial)
	solid(Vector3(1.4, 0.8, 0.5), Vector3(0, 0.45, 0), "metal")
	_player = AudioStreamPlayer.new()
	add_child(_player)
	Pad.touchpad_clicked.connect(_next)


func prompt() -> Array:
	if not _on:
		return []
	return [["touch", "Click: next tune  (%s, from your controller)" % NAMES[_tune]]]


func enter() -> void:
	_on = true
	_play()
	Sfx.duck(true)


func exit() -> void:
	_on = false
	_player.stop()
	Sfx.duck(false)


func _play() -> void:
	_player.stream = Sfx.looped(TUNES[_tune])
	_player.bus = Pad.speaker_bus()
	_player.volume_db = -2.0
	_player.play()


func _next() -> void:
	if not _on:
		return
	_tune = (_tune + 1) % TUNES.size()
	Sfx.play("tick", -4.0)
	Pad.rumble(0.3, 0.0, 0.05)
	_play()
	world.refresh_prompt()


func tick(delta: float) -> void:
	_t += delta
	var beat := absf(sin(_t * PI * [96.0, 76.0, 132.0][_tune] / 60.0))
	for c in _cones:
		c.scale = Vector3.ONE * (1.0 + beat * 0.12)
	_dial.position.x = -0.25 + _tune * 0.25
