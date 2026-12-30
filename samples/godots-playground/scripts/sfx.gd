# SPDX-License-Identifier: MIT
extends Node
## Sound effects and music (synthesized by tools/make_audio.gd, plus a few from the TPS demo in tps/audio).

const VOICES := 12

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _music_db := -8.0
var _music_target := -8.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = _music_db
	add_child(_music)


func stream(name: String) -> AudioStreamWAV:
	if not _streams.has(name):
		# "tps/<name>" are the TPS demo's sounds (tps/audio), the rest are synthesized
		var path := "res://tps/audio/%s.wav" % name.trim_prefix("tps/") if name.begins_with("tps/") else "res://audio/%s.wav" % name
		var s: AudioStreamWAV = load(path)
		_streams[name] = s
	return _streams[name]


## A looping copy of a sound.
func looped(name: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = stream(name).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = s.data.size() / 2
	return s


func play(name: String, volume_db := 0.0, pitch := 1.0, bus := "Master") -> void:
	var p := _pool[_next]
	_next = (_next + 1) % VOICES
	p.stream = stream(name)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.bus = bus
	p.play()


## The same sound with a little pitch wobble, so repeats don't sound mechanical.
func play_var(name: String, volume_db := 0.0, spread := 0.08) -> void:
	play(name, volume_db, randf_range(1.0 - spread, 1.0 + spread))


func music(name: String) -> void:
	_music.stream = looped(name)
	_music.play()


## Lowers the music while something else (the radio) has the stage.
func duck(on: bool) -> void:
	_music_target = -26.0 if on else -8.0


func _process(delta: float) -> void:
	if not is_equal_approx(_music_db, _music_target):
		_music_db = move_toward(_music_db, _music_target, delta * 30.0)
		_music.volume_db = _music_db
