# SPDX-License-Identifier: MIT
extends Node3D
## Godot PS5 sample: a lit floor, a robot you drive with the left stick, crates with real physics,
## a sound made in code, the DualSense (rumble, light bar, gyro), the system keyboard and a toast.
##   left stick move   right stick turn the camera   cross drop a crate (rumble, light bar)
##   square beep from the pad's speaker   triangle steer the camera with the gyro   L1 save data probe
##   D-pad down microphone on / off (level on the HUD)   touchpad fingers on the HUD
##   R2 a gun trigger (adaptive): pull it through to drop a crate   L2 resistance from a quarter in
##   OPTIONS name panel (D-pad to the field, cross opens the keyboard; Done sends a system toast)

const SPEED := 6.0
const MAX_CRATES := 120

var _player: CharacterBody3D
var _pivot: Node3D
var _hud: Label
var _panel: PanelContainer
var _name: LineEdit
var _crates: Array[RigidBody3D] = []
var _beep: AudioStreamPlayer
var _yaw := 0.0
var _gyro := false
var _probe := ""
var _triggers_set := false
var _r2_down := false
var _mic: AudioStreamPlayer
var _mic_capture: AudioEffectCapture
var _mic_level := 0.0
var _ps5: Object = Engine.get_singleton("PS5") if Engine.has_singleton("PS5") else null


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#10161c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#5a6a7a")
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = false   # shadows cost a lot of frame time on the PS5 GL stack
	add_child(sun)

	var floor := StaticBody3D.new()
	floor.add_child(_mesh(BoxMesh.new(), Vector3(40, 1, 40), Color("#2c3a33")))
	floor.add_child(_shape(Vector3(40, 1, 40)))
	floor.position.y = -0.5
	add_child(floor)
	for i in 8:
		var post := StaticBody3D.new()
		post.add_child(_mesh(BoxMesh.new(), Vector3(1, 3, 1), Color("#c0f641")))
		post.add_child(_shape(Vector3(1, 3, 1)))
		post.position = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * 14.0 + Vector3(0, 1.5, 0)
		add_child(post)

	_player = CharacterBody3D.new()
	_player.add_child(_mesh(BoxMesh.new(), Vector3(1.4, 0.8, 2.0), Color("#ffb640")))
	var turret := _mesh(CylinderMesh.new(), Vector3(0.8, 0.5, 0.8), Color("#d9dde0"))
	turret.position.y = 0.6
	_player.add_child(turret)
	_player.add_child(_shape(Vector3(1.4, 0.8, 2.0)))
	_player.position.y = 0.5
	add_child(_player)

	_pivot = Node3D.new()
	add_child(_pivot)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 7, 11)
	cam.rotation_degrees.x = -28
	_pivot.add_child(cam)

	_beep = AudioStreamPlayer.new()
	_beep.stream = _tone(660.0, 0.18)
	# The PS5 build plays the "PadSpeaker" bus from the DualSense (and not on the TV).
	if AudioServer.get_bus_index("PadSpeaker") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "PadSpeaker")
	_beep.bus = "PadSpeaker" if _ps5 else "Master"
	add_child(_beep)
	_build_ui()


func _mesh(m: PrimitiveMesh, size: Vector3, color: Color) -> MeshInstance3D:
	if m is BoxMesh:
		(m as BoxMesh).size = size
	elif m is CylinderMesh:
		(m as CylinderMesh).top_radius = size.x * 0.5
		(m as CylinderMesh).bottom_radius = size.x * 0.5
		(m as CylinderMesh).height = size.y
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	return mi


func _shape(size: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	c.shape = box
	return c


## A short sine beep built in memory (no audio files needed).
func _tone(freq: float, seconds: float) -> AudioStreamWAV:
	var rate := 44100
	var n := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var env := minf(1.0, (n - i) / (rate * 0.05))
		var v := int(sin(TAU * freq * i / rate) * 0.4 * env * 32767.0)
		data.encode_s16(i * 2, v)
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	return s


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_hud = Label.new()
	_hud.position = Vector2(40, 30)
	_hud.add_theme_font_size_override("font_size", 28)
	ui.add_child(_hud)
	_panel = PanelContainer.new()
	_panel.position = Vector2(660, 380)
	_panel.custom_minimum_size = Vector2(600, 0)
	_panel.visible = false
	ui.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Your name (cross on the field opens the keyboard)"
	box.add_child(title)
	_name = LineEdit.new()
	_name.placeholder_text = "Name"
	_name.text_submitted.connect(func(t: String):
		if _ps5 and t != "":
			_ps5.notify("Hello, %s!" % t)
		_close_panel())
	box.add_child(_name)
	var ok := Button.new()
	ok.text = "Done"
	ok.pressed.connect(_close_panel)
	box.add_child(ok)


func _close_panel() -> void:
	_panel.visible = false
	get_viewport().gui_release_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton) or not event.pressed:
		return
	if event.button_index == JOY_BUTTON_START:
		_panel.visible = not _panel.visible
		if _panel.visible:
			_name.grab_focus()
		else:
			_close_panel()
	elif _panel.visible:
		if event.button_index == JOY_BUTTON_B:
			_close_panel()
	elif event.button_index == JOY_BUTTON_A:
		_drop_crate()
	elif event.button_index == JOY_BUTTON_X:
		_beep.play()
	elif event.button_index == JOY_BUTTON_LEFT_SHOULDER and _ps5:
		_probe = _ps5.savedata_probe() # experimental: system save data
	elif event.button_index == JOY_BUTTON_DPAD_DOWN:
		_toggle_mic()
	elif event.button_index == JOY_BUTTON_Y:
		_gyro = not _gyro
		Input.set_joy_motion_sensors_enabled(0, _gyro)


func _drop_crate() -> void:
	var c := RigidBody3D.new()
	var color := Color.from_hsv(randf(), 0.55, 0.9)
	c.add_child(_mesh(BoxMesh.new(), Vector3.ONE * 0.9, color))
	Input.start_joy_vibration(0, 0.4, 0.7, 0.12)
	Input.set_joy_light(0, color)
	c.add_child(_shape(Vector3.ONE * 0.9))
	c.position = _player.position + Vector3(randf_range(-1, 1), 6, randf_range(-1, 1))
	c.angular_velocity = Vector3(randf(), randf(), randf()) * 3.0
	add_child(c)
	_crates.append(c)
	if _crates.size() > MAX_CRATES:
		_crates.pop_front().queue_free()


## The microphone plays into a muted bus; a capture effect there gives the level.
func _toggle_mic() -> void:
	if _mic:
		_mic.queue_free()
		_mic = null
		_mic_level = 0.0
		return
	var bus := AudioServer.get_bus_index("Mic")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Mic")
		AudioServer.set_bus_mute(bus, true)
		_mic_capture = AudioEffectCapture.new()
		AudioServer.add_bus_effect(bus, _mic_capture)
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = "Mic"
	add_child(_mic)
	_mic.play()


func _set_triggers() -> void:
	# Once the pad is up: the system resets the effects when the pad reconnects.
	if _triggers_set or not _ps5 or Input.get_connected_joypads().is_empty():
		return
	_triggers_set = _ps5.trigger_weapon(_ps5.TRIGGER_R2, 4, 6, 8)
	_ps5.trigger_feedback(_ps5.TRIGGER_L2, 2, 6)


func _physics_process(delta: float) -> void:
	_set_triggers()
	var r2 := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.9
	if r2 and not _r2_down and not _panel.visible:
		_drop_crate()
	_r2_down = r2
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	var look := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if _panel.visible:
		stick = Vector2.ZERO
		look = 0.0
	if stick.length() < 0.15:
		stick = Vector2.ZERO
	if absf(look) > 0.15:
		_yaw -= look * 2.2 * delta
	if _gyro:
		_yaw += Input.get_joy_gyroscope(0).y * delta
	var dir := Vector3(stick.x, 0, stick.y).rotated(Vector3.UP, _yaw)
	_player.velocity = Vector3(dir.x * SPEED, _player.velocity.y - 20.0 * delta, dir.z * SPEED)
	if _player.is_on_floor():
		_player.velocity.y = 0.0
	_player.move_and_slide()
	if dir.length() > 0.1:
		_player.rotation.y = lerp_angle(_player.rotation.y, atan2(-dir.x, -dir.z), 10.0 * delta)
	_pivot.position = _player.position
	_pivot.rotation.y = _yaw


func _process(_delta: float) -> void:
	if _mic and _mic_capture:
		var frames := _mic_capture.get_buffer(_mic_capture.get_frames_available())
		var peak := 0.0
		for f in frames:
			peak = maxf(peak, absf(f.x))
		_mic_level = lerpf(_mic_level, peak, 0.5) if not frames.is_empty() else _mic_level
	var touch := ""
	if _ps5:
		for t in _ps5.get_touchpad():
			touch += "  finger %d (%.2f, %.2f)" % [t.id, t.position.x, t.position.y]
	_hud.text = "Godot %s on PS5  /  %d fps  /  %d crates%s\nleft stick move   right stick camera   cross crate   square beep   triangle gyro %s   OPTIONS name%s" % [
		Engine.get_version_info().string, Engine.get_frames_per_second(), _crates.size(),
		("  /  signed in: %s" % _ps5.get_user_name()) if _ps5 else "",
		"on" if _gyro else "off",
		("\nHello, %s!" % _name.text) if _name.text != "" else ""] \
		+ ("\nmic " + "|".repeat(int(_mic_level * 60.0)) if _mic else "") \
		+ ("\ntouchpad" + touch if touch != "" else "") \
		+ ("\n" + _probe if _probe != "" else "")
