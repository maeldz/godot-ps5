# SPDX-License-Identifier: MIT
extends Node
## The DualSense in one place: input actions, rumble, light bar, adaptive triggers, touchpad and
## microphone. On the PS5 build it talks to the engine's "PS5" singleton; elsewhere it falls back to
## the keyboard and mouse (the mouse stands in for the touchpad) so the game runs on a desktop too.

signal touchpad_clicked

const DEVICE := 0
const DEADZONE := 0.18

var ps5: Object = Engine.get_singleton("PS5") if Engine.has_singleton("PS5") else null

var mic_level := 0.0             # 0..1, smoothed peak while the microphone is on
var _mic: AudioStreamPlayer
var _mic_capture: AudioEffectCapture
var _light := Color("#478cbf")
var _light_target := Color("#478cbf")
var _triggers := {}              # trigger -> [kind, args]: applied again when the pad reconnects
var _applied := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_actions()
	Input.joy_connection_changed.connect(func(_d: int, connected: bool):
		if connected:
			_applied.clear())
	# Sounds on this bus come out of the controller's speaker on the PS5 (the engine plays it there).
	if AudioServer.get_bus_index("PadSpeaker") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "PadSpeaker")


## Bus for sounds meant for the controller's speaker (Master on a desktop).
func speaker_bus() -> String:
	return "PadSpeaker" if ps5 else "Master"


func _actions() -> void:
	var map := {
		"jump": [JOY_BUTTON_A, KEY_SPACE],
		"punch": [JOY_BUTTON_X, KEY_J],
		"use": [JOY_BUTTON_Y, KEY_E],
		"back": [JOY_BUTTON_B, KEY_Q],
		"pause": [JOY_BUTTON_START, KEY_P],
		"touch_click": [JOY_BUTTON_TOUCHPAD, KEY_T],
		"cam_reset": [JOY_BUTTON_RIGHT_STICK, KEY_R],
		"quality": [JOY_BUTTON_LEFT_STICK, KEY_F3],
	}
	for action in map:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var jb := InputEventJoypadButton.new()
		jb.button_index = map[action][0]
		InputMap.action_add_event(action, jb)
		var k := InputEventKey.new()
		k.physical_keycode = map[action][1]
		InputMap.action_add_event(action, k)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("touch_click"):
		touchpad_clicked.emit()


## Left stick (or WASD), y down.
func move() -> Vector2:
	var v := Vector2(Input.get_joy_axis(DEVICE, JOY_AXIS_LEFT_X), Input.get_joy_axis(DEVICE, JOY_AXIS_LEFT_Y))
	if v.length() < DEADZONE:
		v = Vector2.ZERO
	var k := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	return (v + k).limit_length(1.0)


## Right stick (or the arrow keys).
func look() -> Vector2:
	var v := Vector2(Input.get_joy_axis(DEVICE, JOY_AXIS_RIGHT_X), Input.get_joy_axis(DEVICE, JOY_AXIS_RIGHT_Y))
	if v.length() < DEADZONE:
		v = Vector2.ZERO
	var k := Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP)))
	return (v + k).limit_length(1.0)


## R2 pull, 0..1 (or the K key).
func r2() -> float:
	return maxf(Input.get_joy_axis(DEVICE, JOY_AXIS_TRIGGER_RIGHT), float(Input.is_physical_key_pressed(KEY_K)))


func rumble(weak: float, strong: float, seconds: float) -> void:
	Input.start_joy_vibration(DEVICE, clampf(weak, 0, 1), clampf(strong, 0, 1), seconds)


## The light bar eases toward `c` (flash() jumps there).
func light(c: Color) -> void:
	_light_target = c


func flash(c: Color) -> void:
	_light = c
	Input.set_joy_light(DEVICE, c)


## Adaptive trigger effects (PS5 only; quietly nothing elsewhere). trigger: 0 = L2, 1 = R2.
func trigger_off(trigger: int) -> void:
	_set_trigger(trigger, "off", [])


func trigger_feedback(trigger: int, position: int, strength: int) -> void:
	_set_trigger(trigger, "feedback", [position, strength])


func trigger_weapon(trigger: int, start: int, end: int, strength: int) -> void:
	_set_trigger(trigger, "weapon", [start, end, strength])


func trigger_vibration(trigger: int, position: int, amplitude: int, frequency: int) -> void:
	_set_trigger(trigger, "vibration", [position, amplitude, frequency])


func _set_trigger(trigger: int, kind: String, args: Array) -> void:
	_triggers[trigger] = [kind, args]


func _apply_triggers() -> void:
	if not ps5 or Input.get_connected_joypads().is_empty():
		return
	for t in _triggers:
		if _applied.get(t) == _triggers[t]:
			continue
		var kind: String = _triggers[t][0]
		var a: Array = _triggers[t][1]
		match kind:
			"off": ps5.trigger_off(t)
			"feedback": ps5.trigger_feedback(t, a[0], a[1])
			"weapon": ps5.trigger_weapon(t, a[0], a[1], a[2])
			"vibration": ps5.trigger_vibration(t, a[0], a[1], a[2])
		_applied[t] = _triggers[t].duplicate(true)


## Fingers on the touchpad: [{id, position (0..1)}]. On a desktop the left mouse button is a finger.
func touches() -> Array:
	if ps5:
		return ps5.get_touchpad()
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var vp := get_viewport()
		var p := vp.get_mouse_position() / vp.get_visible_rect().size
		return [{"id": 0, "position": p.clamp(Vector2.ZERO, Vector2.ONE)}]
	return []


func gyro() -> Vector3:
	return Input.get_joy_gyroscope(DEVICE)


func accelerometer() -> Vector3:
	return Input.get_joy_accelerometer(DEVICE)


func motion(on: bool) -> void:
	Input.set_joy_motion_sensors_enabled(DEVICE, on)


func user_name() -> String:
	if ps5:
		return ps5.get_user_name()
	return OS.get_environment("USER").capitalize()


func notify(text: String) -> void:
	if ps5:
		ps5.notify(text)
	else:
		print("[notify] ", text)


## The microphone plays into a muted bus; a capture effect there gives the level.
func mic_on() -> void:
	if _mic:
		return
	var bus := AudioServer.get_bus_index("Mic")
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, "Mic")
		AudioServer.set_bus_mute(bus, true)
		_mic_capture = AudioEffectCapture.new()
		_mic_capture.buffer_length = 0.1
		AudioServer.add_bus_effect(bus, _mic_capture)
	_mic = AudioStreamPlayer.new()
	_mic.stream = AudioStreamMicrophone.new()
	_mic.bus = "Mic"
	add_child(_mic)
	_mic.play()


func mic_off() -> void:
	if _mic:
		_mic.queue_free()
		_mic = null
	mic_level = 0.0


func _process(delta: float) -> void:
	_apply_triggers()
	if not _light.is_equal_approx(_light_target):
		_light = _light.lerp(_light_target, minf(1.0, delta * 4.0))
		if _light.is_equal_approx(_light_target) or Engine.get_process_frames() % 3 == 0:
			Input.set_joy_light(DEVICE, _light)
	if _mic and _mic_capture:
		var peak := 0.0
		var n := _mic_capture.get_frames_available()
		if n > 0:
			for f in _mic_capture.get_buffer(n):
				peak = maxf(peak, absf(f.x))
		var lvl := clampf((peak - 0.02) * 2.5, 0.0, 1.0)
		mic_level = lvl if lvl > mic_level else lerpf(mic_level, lvl, minf(1.0, delta * 6.0))
		if not Pad.ps5 and Input.is_physical_key_pressed(KEY_B):
			mic_level = 1.0 # desktop: hold B to "blow"
