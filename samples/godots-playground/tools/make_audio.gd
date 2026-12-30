# SPDX-License-Identifier: MIT
extends SceneTree
## Writes the Playground sounds and music into audio/ as WAV files, all synthesized here (no samples).
##   godot --headless --path samples/godots-playground --script res://tools/make_audio.gd

const RATE := 22050

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 7
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://audio"))
	_save("jump", _sweep(320, 720, 0.16, "square", 0.25))
	_save("double_jump", _sweep(480, 1100, 0.18, "square", 0.22))
	_save("land", _noise_hit(0.10, 900.0, 0.5))
	_save("step_grass", _noise_hit(0.06, 1400.0, 0.25))
	_save("step_sand", _noise_hit(0.09, 2600.0, 0.22))
	_save("step_metal", _clank())
	_save("step_ice", _noise_hit(0.05, 6000.0, 0.15))
	_save("step_wood", _knock(180.0, 0.08))
	_save("punch", _mix([_sweep(300, 90, 0.12, "sine", 0.6), _noise_hit(0.08, 2000.0, 0.4)]))
	_save("crate_break", _mix([_noise_hit(0.35, 1200.0, 0.6), _knock(120.0, 0.2), _knock(210.0, 0.15)]))
	_save("gear", _arp([1046.5, 1318.5, 1568.0, 2093.0], 0.055, "triangle", 0.35))
	_save("spring", _boing())
	_save("splash", _noise_hit(0.6, 1800.0, 0.55))
	_save("ui_open", _arp([523.25, 783.99], 0.06, "triangle", 0.3))
	_save("ui_close", _arp([783.99, 523.25], 0.06, "triangle", 0.3))
	_save("pop", _mix([_noise_hit(0.12, 3500.0, 0.8), _sweep(900, 200, 0.08, "sine", 0.5)]))
	_save("fanfare", _arp([523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5], 0.11, "square", 0.22))
	_save("tick", _knock(1400.0, 0.03))
	for i in 8:
		var f := 261.63 * pow(2.0, [0, 2, 4, 7, 9, 12, 14, 16][i] / 12.0)
		_save("note_%d" % i, _bell(f, 0.7))
	_save("music_main", _song(112.0, 16, [[0, 4, 7], [9, 12, 16], [5, 9, 12], [7, 11, 14]], "pluck", 0))
	_save("radio_0", _song(96.0, 8, [[0, 4, 7], [5, 9, 12], [7, 11, 14], [0, 4, 7]], "steel", 1))
	_save("radio_1", _song(76.0, 8, [[0, 4, 7], [9, 12, 16], [2, 5, 9], [7, 11, 14]], "box", 2))
	_save("radio_2", _song(132.0, 8, [[0, 4, 7], [7, 11, 14], [9, 12, 16], [5, 9, 12]], "chip", 3))
	print("audio written")
	quit()


func _save(name: String, samples: PackedFloat32Array) -> void:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	s.save_to_wav("res://audio/%s.wav" % name)


func _osc(kind: String, phase: float) -> float:
	var p := fposmod(phase, 1.0)
	match kind:
		"square": return 1.0 if p < 0.5 else -1.0
		"triangle": return 1.0 - 4.0 * absf(p - 0.5)
		"saw": return 2.0 * p - 1.0
	return sin(TAU * p)


func _sweep(f0: float, f1: float, dur: float, kind: String, vol: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += lerpf(f0, f1, t) / RATE
		out[i] = _osc(kind, ph) * vol * (1.0 - t) * minf(1.0, i / 80.0)
	return out


## Filtered noise burst: `bright` is the one-pole cutoff in Hz.
func _noise_hit(dur: float, bright: float, vol: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := clampf(TAU * bright / RATE, 0.0, 1.0)
	var y := 0.0
	for i in n:
		y += a * (_rng.randf_range(-1, 1) - y)
		var t := float(i) / n
		out[i] = y * vol * pow(1.0 - t, 2.0) * 2.0
	return out


func _knock(f: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = sin(TAU * f * t * (1.0 + 0.5 * exp(-t * 60.0))) * exp(-t * 40.0) * 0.6
	return out


func _clank() -> PackedFloat32Array:
	var n := int(RATE * 0.12)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * 1250.0 * t) * 0.5 + sin(TAU * 1873.0 * t) * 0.35 + sin(TAU * 2710.0 * t) * 0.25
		out[i] = v * exp(-t * 45.0) * 0.4
	return out


func _bell(f: float, dur: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * f * t) + 0.4 * sin(TAU * f * 2.0 * t) * exp(-t * 6.0) + 0.15 * sin(TAU * f * 3.01 * t) * exp(-t * 9.0)
		out[i] = v * exp(-t * 4.0) * 0.35 * minf(1.0, i / 40.0)
	return out


func _boing() -> PackedFloat32Array:
	var n := int(RATE * 0.45)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += (220.0 + 380.0 * t + 60.0 * sin(TAU * 18.0 * t)) / RATE
		out[i] = sin(TAU * ph) * exp(-t * 5.0) * 0.5
	return out


func _arp(freqs: Array, step: float, kind: String, vol: float) -> PackedFloat32Array:
	var parts := PackedFloat32Array()
	var n := int(RATE * (step * freqs.size() + 0.25))
	parts.resize(n)
	for k in freqs.size():
		var start := int(RATE * step * k)
		var len := int(RATE * 0.25)
		for i in len:
			if start + i >= n:
				break
			var t := float(i) / RATE
			parts[start + i] += _osc(kind, freqs[k] * t) * vol * exp(-t * 14.0)
	return parts


func _mix(list: Array) -> PackedFloat32Array:
	var n := 0
	for p in list:
		n = maxi(n, p.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p in list:
		for i in p.size():
			out[i] += p[i]
	return out


## A loop: `bars` bars of 4/4, one chord a bar (semitones over C), bass, chords, a melody and drums.
func _song(bpm: float, bars: int, chords: Array, voice: String, seed: int) -> PackedFloat32Array:
	_rng.seed = 100 + seed
	var beat := 60.0 / bpm
	var n := int(RATE * beat * 4 * bars)
	var out := PackedFloat32Array()
	out.resize(n)
	var root := 48 if voice != "box" else 60
	var scale := [0, 2, 4, 7, 9]
	var note := 2
	for bar in bars:
		var chord: Array = chords[bar % chords.size()]
		var t0 := bar * 4 * beat
		# bass: root on 1 and 3, fifth on 2 and 4
		if voice != "box":
			for b in 4:
				var semis: int = chord[0] + (0 if b % 2 == 0 else 7) - 12
				_note(out, t0 + b * beat, beat * 0.9, _hz(root + semis), "triangle", 0.28, 7.0)
		# chords: off-beat stabs (pluck / chip / steel), whole-bar pads (music box)
		for b in 4:
			for s in chord:
				if voice == "box":
					if b == 0:
						_note(out, t0, beat * 4.0, _hz(root + s - 12), "sine", 0.07, 1.2)
				else:
					var kind := "square" if voice == "chip" else "triangle"
					_note(out, t0 + (b + 0.5) * beat, beat * 0.35, _hz(root + 12 + s), kind, 0.06, 12.0)
		# melody: eighth notes walking on the pentatonic scale, rests now and then
		for e in 8:
			if _rng.randf() < 0.28 and e % 2 == 1:
				continue
			note = clampi(note + _rng.randi_range(-2, 2), 0, 9)
			if e == 0:
				note = clampi(note, 2, 7) # land near the chord on the downbeat
			var semis: int = scale[note % 5] + 12 * (note / 5)
			var kind: String = {"pluck": "triangle", "steel": "sine", "box": "sine", "chip": "square"}[voice]
			var vol := 0.16 if voice != "chip" else 0.09
			var decay: float = {"pluck": 6.0, "steel": 3.0, "box": 4.0, "chip": 8.0}[voice]
			_note(out, t0 + e * beat * 0.5, beat * 0.5, _hz(root + 24 + semis), kind, vol, decay)
			if voice == "steel":
				_note(out, t0 + e * beat * 0.5, beat * 0.5, _hz(root + 36 + semis), "sine", 0.05, 5.0)
		# drums
		if voice != "box":
			for b in 4:
				_kick(out, t0 + b * beat if b % 2 == 0 else t0 + b * beat, b % 2 == 0)
				_hat(out, t0 + (b + 0.5) * beat)
	# soft clip
	for i in n:
		out[i] = tanh(out[i] * 1.2) * 0.8
	return out


func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


func _note(out: PackedFloat32Array, start: float, dur: float, f: float, kind: String, vol: float, decay: float) -> void:
	var i0 := int(start * RATE)
	var len := int(dur * RATE)
	for i in len:
		var k := i0 + i
		if k >= out.size():
			return
		var t := float(i) / RATE
		var rel := minf(1.0, (len - i) / 200.0)
		out[k] += _osc(kind, f * t) * vol * exp(-t * decay) * minf(1.0, i / 30.0) * rel


func _kick(out: PackedFloat32Array, start: float, kick: bool) -> void:
	var i0 := int(start * RATE)
	var len := int(0.18 * RATE)
	var y := 0.0
	for i in len:
		var k := i0 + i
		if k >= out.size():
			return
		var t := float(i) / RATE
		if kick:
			out[k] += sin(TAU * (60.0 * t + 90.0 * (1.0 - exp(-t * 30.0)) / 30.0)) * exp(-t * 18.0) * 0.5
		else:
			y += 0.5 * (_rng.randf_range(-1, 1) - y)
			out[k] += y * exp(-t * 22.0) * 0.3
	return


func _hat(out: PackedFloat32Array, start: float) -> void:
	var i0 := int(start * RATE)
	var len := int(0.04 * RATE)
	var prev := 0.0
	for i in len:
		var k := i0 + i
		if k >= out.size():
			return
		var r := _rng.randf_range(-1, 1)
		out[k] += (r - prev) * exp(-float(i) / RATE * 90.0) * 0.08
		prev = r
