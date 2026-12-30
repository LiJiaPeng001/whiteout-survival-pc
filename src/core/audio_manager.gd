extends Node
## Procedurally generated sound. Every sound is synthesized at startup from
## simple oscillators and noise, so the game ships no third-party audio.

const MIX_RATE := 22050

var _sfx: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _next_player := 0
var _last_click_ms := 0


func _ready() -> void:
	_ensure_bus("Music")
	_ensure_bus("SFX")
	SettingsManager.apply_audio()
	_sfx["click"] = _tone([880.0], 0.05, 0.35, "sine")
	_sfx["confirm"] = _tone([660.0, 990.0], 0.16, 0.35, "sine")
	_sfx["back"] = _tone([520.0, 390.0], 0.14, 0.3, "sine")
	_sfx["error"] = _tone([196.0], 0.18, 0.3, "square")
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.stream = _make_ambience()
	add_child(_music)
	if DisplayServer.get_name() != "headless":
		_music.play()
	get_tree().node_added.connect(_on_node_added)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		if not b.pressed.is_connected(_on_button_pressed):
			b.pressed.connect(_on_button_pressed)
		if b.mouse_default_cursor_shape == Control.CURSOR_ARROW:
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _on_button_pressed() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_click_ms < 40:
		return
	_last_click_ms = now
	play("click")


func play(sound: String) -> void:
	if not _sfx.has(sound) or _players.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _sfx[sound]
	p.play()


func _wave(kind: String, phase: float) -> float:
	match kind:
		"square":
			return 0.6 if sin(phase) >= 0.0 else -0.6
		"triangle":
			return asin(sin(phase)) * (2.0 / PI)
		_:
			return sin(phase)


func _to_stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


## A short sequence of notes with a soft attack and exponential decay.
func _tone(notes: Array, seconds: float, gain: float, kind: String) -> AudioStreamWAV:
	var total := int(seconds * MIX_RATE)
	var per_note := maxi(1, total / notes.size())
	var samples := PackedFloat32Array()
	samples.resize(total)
	for i in total:
		var note_index := mini(notes.size() - 1, i / per_note)
		var local := float(i - note_index * per_note) / float(MIX_RATE)
		var freq := float(notes[note_index])
		var attack := clampf(local / 0.005, 0.0, 1.0)
		var decay := exp(-local * 28.0)
		var tail := clampf(float(total - i) / float(MIX_RATE) / 0.01, 0.0, 1.0)
		samples[i] = _wave(kind, TAU * freq * local) * attack * decay * tail * gain
	return _to_stream(samples, false)


## Quiet wind: low-passed noise with a slow swell, plus a soft low drone.
## Frequencies are chosen so the loop point is continuous.
func _make_ambience() -> AudioStreamWAV:
	var seconds := 8.0
	var total := int(seconds * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(total)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230
	var low := 0.0
	var band := 0.0
	for i in total:
		var t := float(i) / float(MIX_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		low += 0.035 * (white - low)
		band += 0.12 * (low - band)
		var swell := 0.55 + 0.45 * sin(TAU * t / seconds * 2.0)
		var wind := (low - band * 0.5) * 2.2 * swell
		var drone := 0.05 * sin(TAU * 55.0 * t) + 0.035 * sin(TAU * 82.5 * t + 0.7) * (0.7 + 0.3 * sin(TAU * t / seconds))
		samples[i] = wind * 0.5 + drone
	# Crossfade the end into the start so looping does not click.
	var fade := int(0.5 * MIX_RATE)
	for i in fade:
		var a := float(i) / float(fade)
		var idx := total - fade + i
		samples[idx] = samples[idx] * (1.0 - a) + samples[i] * a
	return _to_stream(samples, true)
