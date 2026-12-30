# SPDX-License-Identifier: MIT
extends Station
## Eight glowing tiles on the sand, each a colour and a note. Stepping on one plays its note and turns
## the controller's light bar to its colour. The lighthouse flashes a sequence of colours: step on them
## in order and it gives you a gear.

signal solved

const COLORS := [Color("#ff5d5d"), Color("#ff9f43"), Color("#ffd166"), Color("#7bd389"),
		Color("#4ecdc4"), Color("#478cbf"), Color("#9b7bff"), Color("#f59adf")]
const TILE := 1.7
const LENGTH := 4

var lighthouse: Node3D     # set by the world: the lamp shows the sequence
var lamp: MeshInstance3D
var _tiles: Array[MeshInstance3D] = []
var _glow: Array[float] = []
var _current := -1
var _sequence: Array[int] = []
var _input: Array[int] = []
var _show_t := 0.0
var _show_i := -1
var _done := false


func _ready() -> void:
	title = "Light steps"
	radius = 6.0
	for i in 8:
		var x := (i % 4 - 1.5) * (TILE + 0.15)
		var z := (i / 4 - 0.5) * (TILE + 0.15)
		var base := Art.mesh(Art.box(Vector3(TILE + 0.1, 0.12, TILE + 0.1)), Art.toon(Color("#f3f0e6")), Vector3(x, 0.04, z))
		add_child(base)
		var m := StandardMaterial3D.new()
		m.albedo_color = COLORS[i].darkened(0.25)
		m.emission_enabled = true
		m.emission = COLORS[i]
		m.emission_energy_multiplier = 0.15
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		var t := Art.mesh(Art.box(Vector3(TILE - 0.1, 0.1, TILE - 0.1)), m, Vector3(x, 0.08, z))
		add_child(t)
		_tiles.append(t)
		_glow.append(0.0)
	solid(Vector3(4 * (TILE + 0.15), 0.14, 2 * (TILE + 0.15)), Vector3(0, 0.06, 0), "wood")
	_new_sequence()


## Already solved in an earlier session: the tiles stay as a free-play keyboard.
func mark_done() -> void:
	_done = true
	if lamp:
		lamp.material_override = Art.toon(Color("#fff6d8"), false, 1.2)


func _new_sequence() -> void:
	_sequence.clear()
	for i in LENGTH:
		var c := randi() % 8
		while not _sequence.is_empty() and c == _sequence[-1]:
			c = randi() % 8
		_sequence.append(c)
	_input.clear()


func prompt() -> Array:
	if _done:
		return []
	return [["stick", "Step on the colours the lighthouse shows"]]


func enter() -> void:
	_show_i = -1
	_show_t = 1.0


func exit() -> void:
	_current = -1
	world.zone_light()


func _tile_at(p: Vector3) -> int:
	var l := to_local(p)
	var col := int(floor(l.x / (TILE + 0.15) + 2.0))
	var row := int(floor(l.z / (TILE + 0.15) + 1.0))
	if col < 0 or col > 3 or row < 0 or row > 1:
		return -1
	return row * 4 + col


func tick(delta: float) -> void:
	var r := robot()
	var t := _tile_at(r.global_position) if r.is_on_floor() else -1
	if t != _current:
		_current = t
		if t >= 0:
			_step(t)
	# the lighthouse replays the sequence every few seconds until it is solved
	if not _done and lamp:
		_show_t -= delta
		if _show_t <= 0.0:
			_show_i += 1
			if _show_i >= _sequence.size():
				_show_i = -1
				_show_t = 3.5
				lamp.material_override = Art.toon(Color("#fff6d8"), false, 0.6)
			else:
				_show_t = 0.7
				lamp.material_override = Art.toon(COLORS[_sequence[_show_i]], false, 2.0)
	for i in 8:
		_glow[i] = move_toward(_glow[i], 0.0, delta * 1.5)
		var m: StandardMaterial3D = _tiles[i].material_override
		m.emission_energy_multiplier = 0.15 + _glow[i] * 2.5
		_tiles[i].position.y = 0.08 - _glow[i] * 0.05


func _step(i: int) -> void:
	_glow[i] = 1.0
	Sfx.play("note_%d" % i, -3.0)
	Pad.flash(COLORS[i])
	Pad.light(COLORS[i])
	Pad.rumble(0.25, 0.05, 0.05)
	if _done or (not _input.is_empty() and _input[-1] == i):
		return # hopping on the same tile again doesn't count (the sequence never repeats a tile)
	_input.append(i)
	var k := _input.size() - 1
	if _input[k] != _sequence[k]:
		_input.clear()
		if i == _sequence[0]:
			_input.append(i)
		return
	if _input.size() == _sequence.size():
		_done = true
		lamp.material_override = Art.toon(Color("#fff6d8"), false, 1.2)
		Sfx.play("fanfare", -4.0)
		Pad.rumble(0.4, 0.6, 0.3)
		solved.emit()
