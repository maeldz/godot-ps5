# SPDX-License-Identifier: MIT
extends Node
## Screenshot tour for checking the look on a desktop:
##   godot --path samples/godots-playground res://tools/shots.tscn -- <output folder>

const SPOTS := [
	["title", Vector3.INF, 0.0],
	["spawn", Vector3(0, 0.2, 4), 0.0],
	["statue", Vector3(0, 0.2, 2), 0.0],
	["hill", Vector3(0, 0.2, -11), 0.0],
	["road", Vector3(12, 0.2, 0), -PI / 2],
	["beach", Vector3(0, 0.2, 24), PI],
	["workshop", Vector3(-13, 0.2, 0), PI / 2],
	["board", Vector3(-22, 0.3, -4.5), 0.0, "use"],
	["maze", Vector3(-23.2, 0.3, 1.5), 0.0, "use"],
	["balloon", Vector3(-19, 0.3, 7.5), 0.0, "use"],
	["sign", Vector3(5.5, 0.3, 5), 0.0, "use"],
	["metal", Vector3(21.5, 0.2, -1.2), -PI / 2],
	["pillars", Vector3(5.5, 0.2, -14.5), 0.0],
	["spring", Vector3(0, 0.2, -13.5), 0.0],
]

var _world: Node
var _out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(_out)
	_world = load("res://main.tscn").instantiate()
	add_child(_world)
	if args.has("--clean"): # README pictures: no FPS line
		_world.hud._stats.visible = false
	_tour()


func _tour() -> void:
	await _frames(60)
	for s in SPOTS:
		if s[1] != Vector3.INF:
			if not _world.playing:
				_world._start()
				await _frames(80)
			if _world._active and _world._active.in_use:
				_world._active.leave()
				await _frames(10)
			_world.robot.global_position = s[1]
			_world.robot.velocity = Vector3.ZERO
			_world.cam.yaw = s[2]
			await _frames(40)
			if s.size() > 3 and _world._active:
				_world._active.use()
				await _frames(70)
		var img := get_viewport().get_texture().get_image()
		img.save_png(_out.path_join("%s.png" % s[0]))
		print("shot ", s[0], " cam ", _world.cam.global_position, " active ", _world._active.title if _world._active else "-", " focus ", _world.cam._focused, " ", _world.cam._blend, " ", _world.cam._focus.origin, " fade ", _world.hud._fade.color.a, " paused ", get_tree().paused)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
