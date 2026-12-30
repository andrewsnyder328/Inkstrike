extends Node
## Short, dry sounds built once from swept noise and damped impacts.
## The audio RNG is deliberately separate from the match simulation.

const RATE := 24000
const VOICES := 8

var muted := false:
	set(value):
		muted = value
		if value:
			for voice in _voices:
				voice.stop()

var _clips: Dictionary[String, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _last_played: Dictionary[String, int] = {}
var _rng := RandomNumberGenerator.new()
var _next_voice := 0


func _ready() -> void:
	_rng.seed = 3537
	_build_clips()
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func _exit_tree() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null
	_voices.clear()
	_clips.clear()


func play(key: String) -> void:
	if muted or not _clips.has(key):
		return
	# Two fighters producing the same transient on a trade need only one voice.
	var now := Time.get_ticks_msec()
	if now - _last_played.get(key, -100) < 18:
		return
	_last_played[key] = now
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = _clips[key]
	voice.pitch_scale = _rng.randf_range(0.955, 1.045)
	voice.play()


func _build_clips() -> void:
	# Menu keys have the dry snap of a mechanical switch.
	var s := _blank(0.045)
	_air(s, 0, 0.023, 2900, 1150, 0.05, 0.75)
	_ring(s, 0, 1120, 685, 0.007, 0.70)
	_store("move", s, 0.18)

	s = _blank(0.13)
	_air(s, 0, 0.039, 3600, 1300, 0.04, 0.64)
	_ring(s, 0, 640, 378, 0.011, 0.85)
	_ring(s, 0.045, 1330, 1090, 0.014, 0.43)
	_air(s, 0.044, 0.034, 2100, 760, 0.08, 0.35)
	_store("select", s, 0.26)

	# Peak timing follows the wind-up of each attack. Leave space for contact.
	s = _blank(0.097)
	_air(s, 0, 0.090, 2650, 580, 0.34, 1.0)
	_air(s, 0.017, 0.080, 970, 185, 0.29, 0.78)
	_store("jab", s, 0.16)

	s = _blank(0.19)
	_air(s, 0, 0.17, 2050, 370, 0.50, 0.88)
	_air(s, 0.045, 0.14, 760, 185, 0.38, 1.0)
	_air(s, 0.068, 0.058, 3700, 1280, 0.26, 0.42)
	_store("kick", s, 0.21)

	s = _blank(0.235)
	_air(s, 0, 0.225, 245, 1070, 0.56, 1.0)
	_air(s, 0.05, 0.17, 800, 3300, 0.57, 0.66)
	_air(s, 0.105, 0.118, 790, 152, 0.33, 0.98)
	_store("heavy", s, 0.22)

	s = _blank(0.18)
	_air(s, 0, 0.09, 2930, 430, 0.10, 0.36)
	_air(s, 0, 0.172, 1120, 210, 0.32, 1.0)
	_ring(s, 0, 173, 65, 0.022, 0.54)
	_store("dash", s, 0.17)

	s = _blank(0.16)
	_air(s, 0, 0.142, 270, 1820, 0.30, 0.84)
	_ring(s, 0, 250, 110, 0.018, 0.76)
	_store("jump", s, 0.143)

	s = _blank(0.15)
	_ring(s, 0, 188, 76, 0.029, 0.96)
	_air(s, 0, 0.083, 1290, 178, 0.05, 0.60)
	_air(s, 0.026, 0.055, 2850, 780, 0.12, 0.22)
	_store("land", s, 0.19)

	# Impact has a short skin crack followed by a deeper, pitched body.
	s = _blank(0.176)
	_air(s, 0, 0.046, 3650, 1020, 0.035, 0.88)
	_air(s, 0.005, 0.093, 1050, 183, 0.09, 0.66)
	_ring(s, 0.001, 321, 87, 0.033, 1.14)
	_ring(s, 0.007, 612, 203, 0.019, 0.49)
	_store("hit", s, 0.35)
	var hit := s

	s = _blank(0.31)
	_air(s, 0, 0.057, 3280, 1100, 0.034, 0.83)
	_air(s, 0.016, 0.062, 2780, 360, 0.05, 0.70)
	_air(s, 0.004, 0.197, 685, 105, 0.08, 0.78)
	_ring(s, 0, 292, 64, 0.063, 1.22)
	_ring(s, 0.005, 530, 154, 0.033, 0.64)
	_store("smash", s, 0.425)
	var smash := s

	# A blocked blow is a noticeably higher double clack.
	s = _blank(0.145)
	_air(s, 0, 0.069, 3900, 1770, 0.04, 0.67)
	_ring(s, 0, 1080, 838, 0.015, 0.56)
	_ring(s, 0, 454, 356, 0.025, 0.96)
	_ring(s, 0.022, 676, 482, 0.017, 0.48)
	_store("block", s, 0.28)

	# Offset the KO tail so it does not mask the finishing contact.
	s = _blank(0.59)
	_air(s, 0.038, 0.39, 1100, 130, 0.12, 0.54)
	_ring(s, 0.066, 149, 46, 0.10, 1.18)
	_ring(s, 0.081, 281, 100, 0.063, 0.37)
	_store("ko", s, 0.31)

	s = _blank(0.31)
	_air(s, 0, 0.202, 285, 2430, 0.73, 0.52)
	_air(s, 0.147, 0.080, 3900, 755, 0.038, 0.80)
	_ring(s, 0.147, 521, 119, 0.030, 1.0)
	_ring(s, 0.148, 1204, 873, 0.020, 0.38)
	_store("start", s, 0.32)

	# Add a breaking snap to the original body impacts after the other clips
	# have been generated. A counter still uses just one voice, even on KO.
	_counter("counter", hit, 0.37)
	_counter("counter_smash", smash, 0.43)

	# A tuned, bright guard ring with the quick clack underneath it.
	s = _blank(0.275)
	_air(s, 0, 0.043, 3850, 1700, 0.045, 0.72)
	_ring(s, 0, 765, 462, 0.016, 0.86)
	_ring(s, 0.003, 1720, 1480, 0.062, 0.65)
	_ring(s, 0.003, 2720, 2650, 0.038, 0.32)
	_store("perfect", s, 0.26)

	# Sleeve, closing grip, then a rising rush into the flip.
	s = _blank(0.078)
	_air(s, 0, 0.075, 1900, 615, 0.32, 0.94)
	_store("grab", s, 0.12)

	s = _blank(0.324)
	_air(s, 0, 0.045, 3350, 890, 0.042, 0.82)
	_ring(s, 0, 390, 162, 0.021, 1.12)
	_air(s, 0.038, 0.262, 258, 1610, 0.61, 0.48)
	_store("catch", s, 0.24)

	# Escape has two short, answering taps. A successful slam hits low and wide.
	s = _blank(0.163)
	_ring(s, 0, 765, 436, 0.019, 0.83)
	_air(s, 0, 0.062, 2840, 1090, 0.04, 0.88)
	_ring(s, 0.037, 565, 283, 0.022, 0.83)
	_air(s, 0.037, 0.112, 1950, 470, 0.11, 0.63)
	_store("tech", s, 0.245)

	s = _blank(0.36)
	_air(s, 0, 0.104, 2140, 193, 0.041, 0.88)
	_ring(s, 0, 223, 65, 0.077, 1.15)
	_ring(s, 0.009, 362, 114, 0.042, 0.58)
	_air(s, 0.032, 0.26, 540, 102, 0.16, 0.76)
	_air(s, 0.049, 0.066, 2710, 860, 0.043, 0.36)
	_store("toss", s, 0.39)

	# Low shoe slide and a higher fabric flick on the crossing frame.
	s = _blank(0.165)
	_ring(s, 0, 156, 91, 0.024, 0.74)
	_air(s, 0.005, 0.15, 455, 1630, 0.56, 1.0)
	_store("slip", s, 0.15)

	s = _blank(0.14)
	_air(s, 0, 0.097, 3440, 760, 0.19, 0.74)
	_air(s, 0.012, 0.12, 1170, 215, 0.29, 0.83)
	_store("switch", s, 0.155)

	s = _blank(0.145)
	_ring(s, 0, 266, 133, 0.021, 0.73)
	_air(s, 0.004, 0.127, 530, 2180, 0.39, 0.81)
	_store("air_up", s, 0.135)

	s = _blank(0.169)
	_ring(s, 0, 233, 93, 0.021, 0.76)
	_air(s, 0, 0.066, 2930, 650, 0.15, 0.50)
	_air(s, 0.024, 0.141, 230, 1250, 0.35, 0.87)
	_store("air_back", s, 0.145)


func _counter(key: String, s: PackedFloat32Array, peak: float) -> void:
	_ring(s, 0, 1310, 422, 0.014, 0.92)
	_air(s, 0.024, 0.04, 3750, 1290, 0.027, 1.13)
	_ring(s, 0.024, 918, 245, 0.018, 0.85)
	_store(key, s, peak)


func _blank(seconds: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(ceili(seconds * RATE))
	return samples


## A moving band of noise with an asymmetric, smooth envelope.
func _air(s: PackedFloat32Array, delay: float, duration: float,
		from_hz: float, to_hz: float, peak_at: float, level: float) -> void:
	var offset := roundi(delay * RATE)
	var n := mini(roundi(duration * RATE), s.size() - offset)
	var low := 0.0
	var band := 0.0
	for i in n:
		var u := float(i) / n
		var cutoff := lerpf(from_hz, to_hz, u)
		var f := 2.0 * sin(PI * cutoff / RATE)
		low += f * band
		band += f * (_rng.randf_range(-1.0, 1.0) - low - 0.69 * band)
		var env := u / peak_at if u < peak_at else (1.0 - u) / (1.0 - peak_at)
		s[offset + i] += level * smoothstep(0.0, 1.0, env) * band / sqrt(f)


## Quickly falling resonance simulates an object struck under tension.
func _ring(s: PackedFloat32Array, delay: float, from_hz: float,
		to_hz: float, decay: float, level: float) -> void:
	var offset := roundi(delay * RATE)
	var phase := 0.0
	for i in mini(s.size() - offset, ceili(decay * RATE * 6.0)):
		var t := i / (RATE * decay)
		s[offset + i] += level * exp(-t) * sin(phase)
		phase += TAU / RATE * lerpf(to_hz, from_hz, exp(-4.0 * t))


func _store(key: String, samples: PackedFloat32Array, peak: float) -> void:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	var maximum := 0.001
	for sample in samples:
		maximum = maxf(maximum, absf(sample))
	for i in samples.size():
		var edge := minf(1.0, (samples.size() - 1 - i) / 80.0)
		var value := tanh(samples[i] * 1.55 / maximum) * peak * edge
		pcm.encode_s16(2 * i, roundi(32767.0 * value))
	var clip := AudioStreamWAV.new()
	clip.mix_rate = RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.data = pcm
	_clips[key] = clip
