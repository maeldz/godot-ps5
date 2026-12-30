# SPDX-License-Identifier: MIT
extends Node
## Headless checks of the playable bits:
##   godot --headless --path samples/godots-playground res://tools/test_play.tscn

var _world: Node
var _fails := 0


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://playground.cfg"))
	_world = load("res://main.tscn").instantiate()
	add_child(_world)
	_run()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _place(p: Vector3) -> void:
	var r: Robot = _world.robot
	r.global_position = p
	r.velocity = Vector3.ZERO
	await _frames(20)


func _run() -> void:
	await _frames(10)
	_world._start()
	await _frames(60)
	var r: Robot = _world.robot
	_check(not r.frozen, "play starts")
	# spring: wind with K (R2 stand-in), let go, see how high it goes
	await _place(Vector3(0, 1.5, -16.5))
	await _frames(20)
	_check(r.is_on_floor() and r.global_position.y > 0.6, "standing on the spring (y %.2f)" % r.global_position.y)
	_key(KEY_K, true)
	await _frames(30)
	_key(KEY_K, false)
	var top := 0.0
	for i in 120:
		await get_tree().physics_frame
		top = maxf(top, r.global_position.y)
	_check(top > 10.0, "spring launch reaches the plateau height (top %.1f)" % top)
	# surfaces
	for s in [[Vector3(15.7, 0.5, -1.5), "sand"], [Vector3(22.5, 0.5, -1.5), "metal"], [Vector3(25.9, 0.5, -1.5), "ice"], [Vector3(-22, 0.5, 3), "wood"], [Vector3(-3, 0.5, 14), "grass"]]:
		await _place(s[0])
		_check(r.surface == s[1], "surface %s (got %s)" % [s[1], r.surface])
		print("  paused ", get_tree().paused, " phys ", r.is_physics_processing(), " vel ", r.velocity, " floor ", r.is_on_floor(), " frozen ", r.frozen, " ray ", r._ray.get_collider(), " pos ", r.global_position, " sq ", r._squash.scale)
	# crate with a gear: two punches
	var n0: int = _world._collected.size()
	await _place(Vector3(7, 0.3, -1.6))
	r.set("_facing", PI)
	for i in 2:
		_key(KEY_J, true)
		await _frames(3)
		_key(KEY_J, false)
		await _frames(30)
		print("  punch: robot ", r.global_position, " facing ", r.facing(), " crates ", _world._crates.size())
	var has := false
	for g in _world.get_children():
		if g is Gear and (g as Gear).id == "crate_plaza":
			has = true
	_check(has, "the plaza crate breaks and drops its gear")
	await _frames(60)
	await _place(Vector3(7, 0.3, -3))
	await _frames(30)
	_check(_world._collected.size() == n0 + 1, "picking up the gear counts it (%d)" % _world._collected.size())
	# station use and leave
	await _place(Vector3(-22, 0.3, -4.5))
	_check(_world._active != null and _world._active.title.begins_with("Draw"), "near the drawing board")
	_key(KEY_E, true)
	await _frames(3)
	_key(KEY_E, false)
	await _frames(10)
	_check(_world._active.in_use and r.frozen, "triangle steps into the station")
	_key(KEY_Q, true)
	await _frames(3)
	_key(KEY_Q, false)
	await _frames(10)
	_check(not _world._active.in_use and not r.frozen, "circle steps out")
	# light steps: walk the lighthouse's colours in order
	var steps: Station = null
	for st in _world._stations:
		if st.title == "Light steps":
			steps = st
	var seq: Array = steps.get("_sequence")
	for i in seq:
		var col: int = i % 4
		var row: int = i / 4
		var at := steps.to_global(Vector3((col - 1.5) * 1.85, 0.5, (row - 0.5) * 1.85))
		await _place(at)
		print("  tile ", i, " cur ", steps.get("_current"), " input ", steps.get("_input"), " active ", _world._active.title if _world._active else "-", " floor ", r.is_on_floor(), " pos ", r.global_position)
		await _place(steps.to_global(Vector3(0, 0.5, 3.0)) if i == seq[-1] else at)
	var reward := false
	for g in _world.get_children():
		if g is Gear and (g as Gear).id == "steps":
			reward = true
	_check(steps.get("_done") and reward, "light steps sequence %s gives its gear" % [seq])
	# falling into the sea puts you back
	await _place(Vector3(0, 1, 48))
	await _frames(90)
	_check(r.global_position.length() < 45.0 and r.global_position.y > -1.0, "sea respawn (%s)" % r.global_position)
	print("FAILS ", _fails)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://playground.cfg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://drawing.png"))
	get_tree().quit(1 if _fails else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
