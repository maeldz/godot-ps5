# SPDX-License-Identifier: MIT
extends Node
## Renders the home-screen picture (no HUD): the robot on the plaza with the island behind it.
##   godot --path samples/godots-playground --resolution 1920x1080 res://tools/keyart.tscn -- <out.png>

func _ready() -> void:
	var w: Node = load("res://main.tscn").instantiate()
	add_child(w)
	for i in 30:
		await get_tree().process_frame
	w._start()
	for i in 90:
		await get_tree().physics_frame
	w.hud.visible = false
	var r: Robot = w.robot
	r.global_position = Vector3(-1.2, 0.0, 5.0)
	r.frozen = true
	r.set("_facing", 0.35)
	w.cam.target = null
	w.cam.global_position = Vector3(1.4, 2.0, 10.5) if not OS.get_cmdline_user_args().has("--face") else Vector3(-0.6, 1.3, 7.6)
	w.cam.look_at(Vector3(-0.6, 3.2, -6) if not OS.get_cmdline_user_args().has("--face") else Vector3(-1.1, 1.0, 5.0))
	w.cam.fov = 55
	for i in 40:
		await get_tree().physics_frame
	var args := OS.get_cmdline_user_args()
	get_viewport().get_texture().get_image().save_png(args[0] if args.size() > 0 else "user://keyart.png")
	get_tree().quit()
