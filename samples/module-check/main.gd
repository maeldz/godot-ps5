# SPDX-License-Identifier: MIT
extends Node3D
## Runs one check per engine module the PS5 build includes and shows the results; each also goes to the log as
## "[ModuleCheck] PASS|FAIL <module>: <detail>". The scene shows the 3D ones at work: a CSG shape with a
## VisualShader material, a glTF box loaded at run time, a Jolt body falling, the Theora video on a panel.

var _results: Array = [] # [ok, name, detail]
var _list: RichTextLabel
var _video: VideoStreamPlayer
var _log: FileAccess # user://module_check.log, flushed per line: survives a crash


func _ready() -> void:
	_scene()
	_ui()
	await get_tree().process_frame
	await _run()


func _scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1d2433")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.65)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(2.2, 2.4, 6.5)
	add_child(cam)
	cam.look_at(Vector3(2.2, 0.6, 0))


func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "Module check · Godot %s on %s" % [Engine.get_version_info().string, OS.get_name()]
	title.add_theme_font_size_override("font_size", 34)
	title.position = Vector2(60, 40)
	layer.add_child(title)
	_list = RichTextLabel.new()
	_list.bbcode_enabled = true
	_list.position = Vector2(60, 100)
	_list.size = Vector2(1000, 940)
	_list.add_theme_font_size_override("normal_font_size", 22)
	_list.scroll_following = true # keeps the newest result in view; the left stick or the d-pad scroll back
	layer.add_child(_list)
	_video = VideoStreamPlayer.new()
	_video.position = Vector2(1180, 640)
	_video.size = Vector2(640, 360)
	_video.expand = true
	_video.loop = true
	layer.add_child(_video)


func _line(t: String) -> void:
	printerr("[ModuleCheck] " + t)
	if not _log:
		_log = FileAccess.open("user://module_check.log", FileAccess.WRITE)
	if _log:
		_log.store_line(t)
		_log.flush()


# System events: the PS button menu over the game is a focus change, a resume from the home screen
# an application resume. Shown as they come, after the checks.
func _notification(what: int) -> void:
	var names := {
		NOTIFICATION_APPLICATION_FOCUS_OUT: "focus out (system UI over the game)",
		NOTIFICATION_APPLICATION_FOCUS_IN: "focus in (system UI closed)",
		NOTIFICATION_APPLICATION_PAUSED: "paused",
		NOTIFICATION_APPLICATION_RESUMED: "resumed",
	}
	if what in names and _list:
		_line("EVENT " + names[what])
		_list.append_text("[color=#8ab4f8]EVENT[/color]  %s\n" % names[what])


func _step(name: String) -> void:
	_line("START " + name)


func _process(delta: float) -> void:
	var v := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_DOWN):
		v = 1.0
	elif Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP):
		v = -1.0
	if absf(v) > 0.2:
		var bar := _list.get_v_scroll_bar()
		bar.value += v * 900.0 * delta


func _report(ok: bool, name: String, detail := "") -> void:
	_results.append([ok, name, detail])
	_line("%s %s: %s" % ["PASS" if ok else "FAIL", name, detail])
	var c := "#7bd389" if ok else "#ff5d5d"
	_list.append_text("[color=%s]%s[/color]  %s  [color=#9aa6b5]%s[/color]\n" % [c, "PASS" if ok else "FAIL", name, detail])


func _has(cls: String) -> bool:
	return ClassDB.class_exists(cls)


func _bytes(name: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes("res://media/%s.bin" % name)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run() -> void:
	_line("BEGIN %s, %s" % [Engine.get_version_info().string, RenderingServer.get_video_adapter_name()])
	_step("text")
	_check_text()
	_step("images")
	_check_images()
	_step("visual_shader/csg")
	await _check_visual_shader_and_csg()
	_step("gltf")
	_check_gltf()
	_step("audio")
	_check_audio()
	_step("video")
	await _check_video()
	_step("zip")
	_check_zip()
	_step("jsonrpc")
	_check_jsonrpc()
	_step("classes")
	_check_classes()
	_step("navigation")
	await _check_navigation()
	_step("enet")
	await _check_enet()
	_step("https")
	await _check_https()
	_step("jolt")
	await _check_jolt()
	if Engine.has_singleton("PS5"):
		_step("triggers")
		_check_trigger_modes()
	var bad := _results.filter(func(r): return not r[0]).size()
	_line("DONE %d passed, %d failed" % [_results.size() - bad, bad])
	_list.append_text("\n[b]%d passed, %d failed[/b]\n" % [_results.size() - bad, bad])
	_start_haptics()


func _check_text() -> void:
	var ts := TextServerManager.get_primary_interface()
	var adv := ts.has_feature(TextServer.FEATURE_SHAPING) and ts.has_feature(TextServer.FEATURE_BIDI_LAYOUT)
	_report(adv, "text_server_adv", ts.get_name())
	# ICU data: word breaks and locale direction come from it
	var breaks := ts.has_feature(TextServer.FEATURE_BREAK_ITERATORS) and ts.is_locale_right_to_left("ar")
	_report(breaks, "icu data", "Arabic is right-to-left, upper('straße') = %s" % ts.string_to_upper("straße", "de"))
	var msdf := FontFile.new()
	msdf.multichannel_signed_distance_field = true
	_report(_has("FontFile") and msdf.multichannel_signed_distance_field, "msdfgen", "MSDF fonts")


func _check_images() -> void:
	for kind in ["jpg", "bmp", "tga"]:
		var img := Image.new()
		var err: int
		match kind:
			"jpg": err = img.load_jpg_from_buffer(_bytes("test.jpg"))
			"bmp": err = img.load_bmp_from_buffer(_bytes("test.bmp"))
			"tga": err = img.load_tga_from_buffer(_bytes("test.tga"))
		_report(err == OK and img.get_width() == 64, kind, "%dx%d" % [img.get_width(), img.get_height()] if err == OK else "error %d" % err)
	var svg := Image.new()
	var err := svg.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><circle cx="16" cy="16" r="12" fill="#478cbf"/></svg>')
	_report(err == OK and svg.get_width() == 32, "svg", "%dx%d" % [svg.get_width(), svg.get_height()])
	# DDS: write one and read it back
	var src := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	src.fill(Color.ORANGE)
	var dds := src.save_dds_to_buffer()
	var back := Image.new()
	var derr0 := back.load_dds_from_buffer(dds)
	_report(dds.size() > 0 and derr0 == OK and back.get_width() == 16, "dds", "%d bytes, read back %d" % [dds.size(), derr0])
	# S3TC to RGBA on the CPU (bcdec), used when the GPU lacks a format. An export build can't compress, so
	# this is a ready DXT1 block: both endpoints pure red (RGB565 0xF800), every pixel on endpoint 0.
	var dxt := Image.create_from_data(4, 4, false, Image.FORMAT_DXT1, PackedByteArray([0x00, 0xF8, 0x00, 0xF8, 0, 0, 0, 0]))
	var derr := dxt.decompress()
	var px := dxt.get_pixel(1, 1) if not dxt.is_compressed() else Color.BLACK
	_report(derr == OK and px.r > 0.9 and px.g < 0.1, "bcdec", "DXT1 to RGBA: pixel %s" % px)


func _check_visual_shader_and_csg() -> void:
	var vs := VisualShader.new()
	var col := VisualShaderNodeColorConstant.new()
	col.constant = Color("#9b7bff")
	vs.add_node(VisualShader.TYPE_FRAGMENT, col, Vector2.ZERO, 2)
	vs.connect_nodes(VisualShader.TYPE_FRAGMENT, 2, 0, 0, 0)
	var mat := ShaderMaterial.new()
	mat.shader = vs
	_report(vs.get_code().contains("ALBEDO"), "visual_shader", "%d chars of shader code" % vs.get_code().length())
	var box := CSGBox3D.new()
	box.size = Vector3(1.4, 1.4, 1.4)
	box.material = mat
	var hole := CSGSphere3D.new()
	hole.radius = 0.9
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	box.add_child(hole)
	box.position = Vector3(0, 0.8, 0)
	add_child(box)
	await get_tree().process_frame
	var meshes := box.get_meshes()
	var tris := 0
	if meshes.size() > 1:
		tris = (meshes[1] as Mesh).get_faces().size() / 3
	_report(tris > 12, "csg", "%d triangles" % tris)
	var lib := MeshLibrary.new()
	lib.create_item(0)
	lib.set_item_mesh(0, BoxMesh.new())
	var gm := GridMap.new()
	gm.mesh_library = lib
	gm.set_cell_item(Vector3i(0, 0, 0), 0)
	_report(gm.get_used_cells().size() == 1, "gridmap", "1 cell")
	gm.free()


func _check_gltf() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_buffer(_bytes("box.glb"), "", state)
	var node: Node3D = doc.generate_scene(state) if err == OK else null
	if node:
		node.position = Vector3(2.2, 0.5, 0)
		node.rotation_degrees.y = 30
		add_child(node)
	_report(node != null, "gltf", "%d nodes, %d meshes" % [state.nodes.size(), state.meshes.size()] if err == OK else "error %d" % err)
	_report(_has("FBXDocument"), "fbx", "FBXDocument")


func _check_audio() -> void:
	var mp3 := AudioStreamMP3.load_from_buffer(_bytes("tone.mp3"))
	var ok := mp3 != null and mp3.get_length() > 1.0
	_report(ok, "mp3", "%.2f s" % mp3.get_length() if mp3 else "no stream")
	if ok:
		var p := AudioStreamPlayer.new()
		p.stream = mp3
		p.volume_db = -10
		add_child(p)
		p.play()
	var pl := AudioStreamPlaylist.new()
	pl.stream_count = 1
	pl.set_list_stream(0, mp3)
	_report(_has("AudioStreamInteractive") and pl.stream_count == 1, "interactive_music", "playlist, interactive")


func _check_video() -> void:
	var v := VideoStreamTheora.new()
	v.file = "res://media/clip.ogv"
	_video.stream = v
	_video.play()
	await _frames(20)
	var tex := _video.get_video_texture()
	var size := tex.get_size() if tex else Vector2.ZERO
	_report(_video.is_playing() and size.x > 0, "theora", "%dx%d, playing %s" % [size.x, size.y, _video.is_playing()])


func _check_zip() -> void:
	var path := "user://module_check.zip"
	var w := ZIPPacker.new()
	var err := w.open(path)
	if err == OK:
		w.start_file("hello.txt")
		w.write_file("hello from the PS5".to_utf8_buffer())
		w.close_file()
		w.close()
	var r := ZIPReader.new()
	var text := ""
	if r.open(path) == OK:
		text = r.read_file("hello.txt").get_string_from_utf8()
		r.close()
	_report(text == "hello from the PS5", "zip", "write and read back")


func _check_jsonrpc() -> void:
	var rpc := JSONRPC.new()
	var req := rpc.make_request("ping", [], 1)
	_report(req.get("method") == "ping", "jsonrpc", JSON.stringify(req))


func _check_classes() -> void:
	_report(_has("SceneMultiplayer") and _has("MultiplayerSynchronizer"), "multiplayer", "SceneMultiplayer")
	_report(_has("UPNP"), "upnp", "UPNP")
	_report(_has("WebRTCPeerConnection"), "webrtc", "API (needs a GDExtension for a real connection)")
	_report(_has("FastNoiseLite"), "noise", "FastNoiseLite")
	_report(_has("RegEx") and RegEx.create_from_string("p(s)5").search("ps5") != null, "regex", "RegEx")


func _check_navigation() -> void:
	# 3D: one square region, path across it
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	var nm := NavigationMesh.new()
	nm.vertices = PackedVector3Array([Vector3(-5, 0, -5), Vector3(5, 0, -5), Vector3(5, 0, 5), Vector3(-5, 0, 5)])
	nm.add_polygon(PackedInt32Array([3, 2, 1, 0]))
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	# 2D
	var map2 := NavigationServer2D.map_create()
	NavigationServer2D.map_set_active(map2, true)
	var region2 := NavigationServer2D.region_create()
	NavigationServer2D.region_set_map(region2, map2)
	var np := NavigationPolygon.new()
	np.vertices = PackedVector2Array([Vector2(-50, -50), Vector2(50, -50), Vector2(50, 50), Vector2(-50, 50)])
	np.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	NavigationServer2D.region_set_navigation_polygon(region2, np)
	for i in 10: # the maps sync on physics frames
		await get_tree().physics_frame
	var path := NavigationServer3D.map_get_path(map, Vector3(-4, 0, -4), Vector3(4, 0, 4), true)
	_report(path.size() >= 2, "navigation_3d", "path of %d points" % path.size())
	var path2 := NavigationServer2D.map_get_path(map2, Vector2(-40, -40), Vector2(40, 40), true)
	_report(path2.size() >= 2, "navigation_2d", "path of %d points" % path2.size())


func _check_jolt() -> void:
	var engine: String = ProjectSettings.get_setting("physics/3d/physics_engine")
	var floor := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var plane := BoxShape3D.new()
	plane.size = Vector3(20, 0.2, 20)
	fs.shape = plane
	floor.add_child(fs)
	floor.position = Vector3(0, -0.1, 0)
	add_child(floor)
	_line("jolt: floor added")
	await get_tree().physics_frame
	_line("jolt: stepped with the floor")
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 5, 0), Vector3(0, -5, 0)))
	_line("jolt: ray hits %s" % (hit.get("position", "nothing")))
	# first a ball that may not sleep, then one that may: the crash so far came when a ball came to rest
	var awake := _ball(Vector3(4.2, 4, 0), false)
	_line("jolt: ball without sleep added")
	for i in 150:
		await get_tree().physics_frame
		if i % 15 == 0:
			_line("jolt: awake ball frame %d y %.2f" % [i, awake.position.y])
	var y := awake.position.y
	_report(engine == "Jolt Physics" and absf(y - 0.3) < 0.05, "jolt_physics", "%s, ball rests at y %.2f" % [engine, y])
	var sleepy := _ball(Vector3(5.2, 2, 0), true)
	sleepy.sleeping_state_changed.connect(func(): _line("jolt: sleeping_state_changed -> %s" % sleepy.sleeping))
	_line("jolt: ball that may sleep added")
	for i in 150:
		await get_tree().physics_frame
		if i >= 30 or i % 10 == 0:
			_line("jolt: sleepy ball frame %d y %.2f sleeping %s" % [i, sleepy.position.y, sleepy.sleeping])
	_report(sleepy.sleeping, "jolt sleep", "the resting ball sleeps")


func _ball(at: Vector3, can_sleep: bool) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.can_sleep = can_sleep
	var bs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.3
	bs.shape = sph
	body.add_child(bs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	mi.mesh = sm
	body.add_child(mi)
	body.position = at
	add_child(body)
	return body


func _check_enet() -> void:
	var server := ENetMultiplayerPeer.new()
	var err := server.create_server(24555, 2)
	var client := ENetMultiplayerPeer.new()
	var cerr := client.create_client("127.0.0.1", 24555)
	var connected := false
	if err == OK and cerr == OK:
		for i in 120:
			server.poll()
			client.poll()
			if client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				connected = true
				break
			await get_tree().process_frame
	_report(connected, "enet", "local server %d, client %d, connected %s" % [err, cerr, connected])
	client.close()
	server.close()


func _check_https() -> void:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	var err := http.request("https://godotengine.org/")
	if err != OK:
		_report(false, "mbedtls https", "request error %d" % err)
		return
	var res: Array = await http.request_completed
	_report(res[0] == HTTPRequest.RESULT_SUCCESS and res[1] == 200, "mbedtls https",
			"godotengine.org: result %d, HTTP %d, %d bytes" % [res[0], res[1], (res[3] as PackedByteArray).size()])


# The adaptive trigger modes, each set on R2 with parameters in range (the system answers 0 when it takes one).
func _check_trigger_modes() -> void:
	var ps5 = Engine.get_singleton("PS5")
	var modes := [
		[1, "feedback", [3, 6]],
		[2, "weapon", [3, 6, 8]],
		[3, "vibration", [3, 6, 40]],
		[4, "multi-position feedback", [0, 1, 2, 3, 4, 5, 6, 7, 8, 8]],
		[5, "slope feedback", [1, 8, 1, 8]],
		[6, "multi-position vibration", [40, 0, 1, 2, 3, 4, 5, 6, 7, 8, 8]],
	]
	for m in modes:
		var rc: int = ps5.trigger_effect(ps5.TRIGGER_R2, m[0], PackedByteArray(m[2]))
		if m[0] >= 4 and rc == 0x80920001 - 0x100000000:
			# Known: the system refuses the multi-position and slope modes to homebrew (README).
			_line("NOTE trigger mode %d: %s refused by the system (0x80920001)" % [m[0], m[1]])
			_list.append_text("[color=#e8c46a]NOTE[/color]  trigger mode %d  [color=#9aa6b5]%s: refused by the system[/color]\n" % [m[0], m[1]])
			continue
		_report(rc == 0, "trigger mode %d" % m[0], "%s: 0x%08x" % [m[1], rc & 0xffffffff])
	ps5.trigger_off(ps5.TRIGGER_R2)


# Haptics, by hand: on the PS5 the "Haptics" bus drives the DualSense's two actuators (left channel the left
# one, right channel the right one); elsewhere it is a muted bus.
var _haptics: AudioStreamGeneratorPlayback
var _tone := 0 # 0 none, 1 low left, 2 high right, 3 texture
var _phase := 0.0
var _tone_left := 0.0


func _start_haptics() -> void:
	if AudioServer.get_bus_index("Haptics") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Haptics")
		AudioServer.set_bus_mute(AudioServer.bus_count - 1, true)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 48000
	gen.buffer_length = 0.1
	var player := AudioStreamPlayer.new()
	player.stream = gen
	player.bus = "Haptics"
	add_child(player)
	player.play()
	_haptics = player.get_stream_playback()
	_list.append_text("\n[b]Haptics[/b]: ✕ low left · □ high right · ○ texture · △ classic rumble\n")


func _input(event: InputEvent) -> void:
	if not _haptics or not event is InputEventJoypadButton or not event.pressed:
		return
	match event.button_index:
		JOY_BUTTON_A: _tone = 1
		JOY_BUTTON_X: _tone = 2
		JOY_BUTTON_B: _tone = 3
		JOY_BUTTON_Y:
			Input.start_joy_vibration(0, 0.6, 0.6, 0.4)
			_line("HAPTICS classic rumble")
			return
		_: return
	_tone_left = 0.4
	_line("HAPTICS tone %d" % _tone)


func _physics_process(delta: float) -> void:
	if not _haptics:
		return
	_tone_left -= delta
	for i in _haptics.get_frames_available():
		var l := 0.0
		var r := 0.0
		if _tone_left > 0.0:
			match _tone:
				1:
					_phase += 80.0 / 48000.0
					l = sin(_phase * TAU) * 0.9
				2:
					_phase += 200.0 / 48000.0
					r = sin(_phase * TAU) * 0.9
				3:
					_phase += 1.0 / 48000.0
					var pulse := 1.0 if fmod(_phase * 25.0, 1.0) < 0.3 else 0.0
					l = sin(_phase * TAU * 150.0) * pulse * 0.8
					r = l
		_haptics.push_frame(Vector2(l, r))

