extends Node

## Self-contained procedural audio synthesizer & stream manager.
## Zero missing files — synthesizes crisp AudioStreamWAV loops and one-shots
## routed strictly through Master / Music / SFX buses controlled by SettingsOverlay.

const SAMPLE_RATE := 22050
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"

var _engine_player: AudioStreamPlayer
var _screech_player: AudioStreamPlayer
var _rumble_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0

var _streams: Dictionary = {}
var _music_mode: String = ""   # "", "menu", "race"
var _last_collision_time: float = -10.0
var _time_elapsed: float = 0.0
var _audio_ready: bool = false
var _engine_active: bool = false
var engine_base_hz: float = 58.0
var engine_top_pitch: float = 2.05
var engine_cadence_hz: float = 14.0
var engine_grit: float = 1.85
var _preview_timer: float = 0.0
var _preview_duration: float = 0.0
var _preview_elapsed: float = 0.0


func set_engine_profile(base_hz: float, top_pitch: float, cadence_hz: float, grit: float) -> void:
	engine_base_hz = clampf(base_hz, 36.0, 110.0)
	engine_top_pitch = clampf(top_pitch, 1.4, 3.2)
	engine_cadence_hz = clampf(cadence_hz, 7.0, 32.0)
	engine_grit = clampf(grit, 1.0, 3.0)
	_streams["engine"] = _make_engine_loop()
	if _engine_player != null:
		_engine_player.stream = _streams["engine"]


func play_engine_preview(car_id: String, duration: float = 2.8) -> void:
	var profiles := {"corvette": [52.0, 1.82, 8.0, 2.35], "ferrari": [76.0, 2.75, 24.0, 1.25], "civic": [69.0, 2.45, 16.0, 1.65], "porsche": [60.0, 2.05, 12.0, 1.45]}
	var key := car_id.to_lower()
	if not profiles.has(key):
		key = "corvette"
	var p: Array = profiles[key]
	set_engine_profile(float(p[0]), float(p[1]), float(p[2]), float(p[3]))
	_preview_duration = clampf(duration, 0.5, 12.0)
	_preview_elapsed = 0.0
	_preview_timer = _preview_duration
	_engine_active = true
	_engine_player.volume_db = -9.0
	_engine_player.pitch_scale = 0.72
	if not _engine_player.playing:
		_engine_player.play()



func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_players()
	_synthesize_all_streams()
	_audio_ready = true
	if has_node("/root/GameManager"):
		GameManager.game_state_changed.connect(_on_game_state_changed)
	_on_game_state_changed(GameManager.GameState.INITIALIZING, GameManager.current_state)


func _process(delta: float) -> void:
	_time_elapsed += delta
	if _preview_timer > 0.0:
		_preview_timer -= delta
		_preview_elapsed += delta
		var t := clampf(_preview_elapsed / maxf(_preview_duration, 0.01), 0.0, 1.0)
		var rev := 0.18 + 0.82 * (0.5 - 0.5 * cos(TAU * t))
		_engine_player.pitch_scale = lerpf(0.68, engine_top_pitch, rev)
		_engine_player.volume_db = lerpf(-17.0, -6.0, rev)
		if _preview_timer <= 0.0:
			_engine_player.volume_db = -80.0
	# Softly duck music when paused.
	if _music_player != null and _music_player.playing:
		var target_db := -17.5 if get_tree().paused else -11.5
		_music_player.volume_db = lerpf(_music_player.volume_db, target_db, 1.0 - exp(-6.0 * delta))


func _build_players() -> void:
	var bus_music := BUS_MUSIC if AudioServer.get_bus_index(BUS_MUSIC) >= 0 else &"Master"
	var bus_sfx := BUS_SFX if AudioServer.get_bus_index(BUS_SFX) >= 0 else &"Master"

	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "EngineLoop"
	_engine_player.bus = bus_sfx
	_engine_player.volume_db = -80.0
	add_child(_engine_player)

	_screech_player = AudioStreamPlayer.new()
	_screech_player.name = "TireScreechLoop"
	_screech_player.bus = bus_sfx
	_screech_player.volume_db = -80.0
	add_child(_screech_player)

	_rumble_player = AudioStreamPlayer.new()
	_rumble_player.name = "SurfaceRumbleLoop"
	_rumble_player.bus = bus_sfx
	_rumble_player.volume_db = -80.0
	add_child(_rumble_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = bus_music
	_music_player.volume_db = -11.5
	add_child(_music_player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "MenuAmbientPlayer"
	_ambient_player.bus = bus_music
	_ambient_player.volume_db = -14.0
	add_child(_ambient_player)

	for i in 10:
		var p := AudioStreamPlayer.new()
		p.name = "SFX_%d" % i
		p.bus = bus_sfx
		add_child(p)
		_sfx_pool.append(p)


func _synthesize_all_streams() -> void:
	_streams["engine"] = _make_engine_loop()
	_streams["screech"] = _make_screech_loop()
	_streams["rumble"] = _make_rumble_loop()
	_streams["shift_up"] = _make_shift_pop(true)
	_streams["shift_down"] = _make_shift_pop(false)
	_streams["boost"] = _make_boost_whoosh()
	_streams["collision"] = _make_collision_thud()
	_streams["countdown_tick"] = _make_tone_burst(620.0, 0.14, 0.36, 0.0)
	_streams["countdown_go"] = _make_tone_burst(980.0, 0.34, 0.42, 0.06)
	_streams["checkpoint"] = _make_chime([660.0, 880.0], 0.18, 0.28)
	_streams["lap"] = _make_chime([587.3, 880.0, 1174.7], 0.32, 0.30)
	_streams["finish"] = _make_chime([523.3, 659.3, 784.0, 1046.5], 0.72, 0.34)
	_streams["ui_hover"] = _make_tone_burst(920.0, 0.032, 0.11, 0.0)
	_streams["ui_click"] = _make_chime([520.0, 780.0], 0.075, 0.20)
	_streams["ui_swoosh"] = _make_swoosh(0.18)
	_streams["achievement"] = _make_chime([587.3, 740.0, 880.0, 1174.7, 1480.0], 0.85, 0.30)
	_streams["slingshot"] = _make_chime([784.0, 1046.5, 1318.5], 0.28, 0.34)
	_streams["nitro_rush"] = _make_swoosh(0.42)
	_streams["clean_air"] = _make_chime([659.3, 987.8], 0.22, 0.28)
	_streams["prop_hit"] = _make_tone_burst(185.0, 0.11, 0.32, 0.25)
	_streams["menu_ambient"] = _make_menu_ambient()
	_streams["race_music"] = _make_synthwave_loop()

	_engine_player.stream = _streams["engine"]
	_screech_player.stream = _streams["screech"]
	_rumble_player.stream = _streams["rumble"]
	_ambient_player.stream = _streams["menu_ambient"]
	_music_player.stream = _streams["race_music"]


func _on_game_state_changed(_prev: GameManager.GameState, curr: GameManager.GameState) -> void:
	if not _audio_ready:
		return
	match curr:
		GameManager.GameState.MAIN_MENU:
			stop_vehicle_loops()
			play_menu_music()
		GameManager.GameState.RACING:
			play_race_music()
		GameManager.GameState.PAUSED:
			_fade_vehicle_loops_down()


func play_menu_music() -> void:
	if _music_mode == "menu" and _ambient_player.playing:
		return
	_music_mode = "menu"
	_music_player.stop()
	if not _ambient_player.playing:
		_ambient_player.volume_db = -14.0
		_ambient_player.play()


func play_race_music() -> void:
	if _music_mode == "race" and _music_player.playing:
		return
	_music_mode = "race"
	_ambient_player.stop()
	if not _music_player.playing:
		_music_player.volume_db = -11.5
		_music_player.play()


func update_vehicle_audio(
	rpm_norm: float,
	throttle: float,
	speed_ms: float,
	is_drifting: bool,
	is_recovering: bool,
	slip_angle_rad: float,
	surface_name: String
) -> void:
	if not _audio_ready:
		return
	if get_tree().paused:
		_fade_vehicle_loops_down()
		return

	_engine_active = true
	if not _engine_player.playing:
		_engine_player.play()
	if not _screech_player.playing:
		_screech_player.play()
	if not _rumble_player.playing:
		_rumble_player.play()

	var clamped_rpm := clampf(rpm_norm, 0.0, 1.0)
	_engine_player.pitch_scale = lerpf(0.68, engine_top_pitch, clamped_rpm)
	var eng_lin := lerpf(0.14, 0.42, clampf(throttle * 0.65 + clamped_rpm * 0.55, 0.0, 1.0))
	_engine_player.volume_db = linear_to_db(eng_lin)

	# Filtered tire screech fades in smoothly on asphalt drift / hard slide.
	var speed_gate := clampf((speed_ms - 4.5) / 14.0, 0.0, 1.0)
	var slip_factor := clampf(absf(slip_angle_rad) / 0.55, 0.0, 1.0)
	var screech_lin := 0.0
	if surface_name != "OFF-ROAD":
		if is_drifting:
			screech_lin = speed_gate * lerpf(0.18, 0.36, slip_factor)
		elif is_recovering:
			screech_lin = speed_gate * slip_factor * 0.22
	_screech_player.pitch_scale = lerpf(0.88, 1.18, slip_factor)
	_screech_player.volume_db = linear_to_db(screech_lin) if screech_lin > 0.005 else -80.0

	# Gritty low rumble on shoulder / off-road.
	var rumble_lin := 0.0
	if surface_name == "OFF-ROAD":
		rumble_lin = clampf(speed_ms / 18.0, 0.0, 1.0) * 0.32
	elif surface_name == "SHOULDER":
		rumble_lin = clampf(speed_ms / 22.0, 0.0, 1.0) * 0.16
	_rumble_player.pitch_scale = lerpf(0.75, 1.25, clampf(speed_ms / 35.0, 0.0, 1.0))
	_rumble_player.volume_db = linear_to_db(rumble_lin) if rumble_lin > 0.005 else -80.0


func _fade_vehicle_loops_down() -> void:
	if _engine_player != null:
		_engine_player.volume_db = -80.0
	if _screech_player != null:
		_screech_player.volume_db = -80.0
	if _rumble_player != null:
		_rumble_player.volume_db = -80.0


func stop_vehicle_loops() -> void:
	_engine_active = false
	if _engine_player != null:
		_engine_player.stop()
		_engine_player.volume_db = -80.0
	if _screech_player != null:
		_screech_player.stop()
		_screech_player.volume_db = -80.0
	if _rumble_player != null:
		_rumble_player.stop()
		_rumble_player.volume_db = -80.0


func play_sfx(stream_name: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if not _audio_ready or not _streams.has(stream_name) or _sfx_pool.is_empty():
		return
	var p: AudioStreamPlayer = _sfx_pool[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_pool.size()
	p.stream = _streams[stream_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()


func play_collision(impact_speed: float) -> void:
	if _time_elapsed - _last_collision_time < 0.18:
		return
	var norm := clampf((impact_speed - 2.0) / 28.0, 0.0, 1.0)
	if norm <= 0.05:
		return
	_last_collision_time = _time_elapsed
	play_sfx("collision", lerpf(-16.0, -2.0, norm), lerpf(0.85, 1.12, norm))


func play_shift(upshift: bool) -> void:
	play_sfx("shift_up" if upshift else "shift_down", -7.0 if upshift else -10.0, 1.0)


func play_boost() -> void:
	play_sfx("boost", -4.5, 1.0)


func play_countdown(is_go: bool) -> void:
	play_sfx("countdown_go" if is_go else "countdown_tick", -4.0 if is_go else -6.0, 1.0)


func play_checkpoint() -> void:
	play_sfx("checkpoint", -6.5, 1.0)


func play_lap() -> void:
	play_sfx("lap", -4.5, 1.0)


func play_finish() -> void:
	play_sfx("finish", -3.0, 1.0)


func play_ui_hover() -> void:
	play_sfx("ui_hover", -16.0, 1.0)


func play_ui_click() -> void:
	play_sfx("ui_click", -9.0, 1.0)


func play_ui_swoosh() -> void:
	play_sfx("ui_swoosh", -11.0, 1.0)


func play_achievement() -> void:
	play_sfx("achievement", -4.0, 1.0)


func play_slingshot_chime() -> void:
	play_sfx("slingshot", -4.0, 1.05)


func play_nitro_rush() -> void:
	play_sfx("nitro_rush", -5.5, 1.08)


func play_clean_air() -> void:
	play_sfx("clean_air", -5.0, 1.0)


func play_prop_hit(impact_speed: float) -> void:
	var norm := clampf(impact_speed / 35.0, 0.15, 1.0)
	play_sfx("prop_hit", lerpf(-14.0, -4.5, norm), lerpf(0.85, 1.25, norm))


func get_loaded_stream_names() -> Array:
	return _streams.keys()


# ==============================================================================
# PROCEDURAL 16-BIT PCM AUDIO GENERATORS
# ==============================================================================

func _pack_pcm16(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var s := clampi(int(round(clampf(samples[i], -1.0, 1.0) * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _make_engine_loop() -> AudioStreamWAV:
	# Exact integer cycles in 1.0s buffer so looping is completely click-free.
	var n := SAMPLE_RATE
	var data := PackedFloat32Array()
	data.resize(n)
	var f0 := engine_base_hz
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var p1 := TAU * f0 * t
		var p2 := TAU * (f0 * 2.0) * t
		var p3 := TAU * (f0 * 3.0) * t
		var p4 := TAU * (f0 * 1.5) * t
		var wave := (
			sin(p1) * 0.42
			+ sin(p2 + 0.3) * 0.28
			+ sin(p3) * 0.16
			+ sin(p4) * 0.14
		)
		# Soft exhaust grit saturation
		var shaped := tanh(wave * engine_grit) * 0.55
		# Subtle firing-pulse amplitude ripple
		shaped *= 0.88 + 0.12 * sin(TAU * engine_cadence_hz * t)
		data[i] = shaped
	return _pack_pcm16(data, true)


func _make_screech_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4041
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var noise := rng.randf_range(-1.0, 1.0)
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, noise, 0.35)
		hp = noise - lp
		var squeal := sin(TAU * 1860.0 * t + sin(TAU * 9.0 * t) * 2.2) * 0.22
		var sig := (hp * 0.55 + squeal) * 0.42
		data[i] = sig
	# Crossfade last 512 samples into start for seamless loop
	for i in 512:
		var alpha := float(i) / 512.0
		data[n - 512 + i] = lerpf(data[n - 512 + i], data[i], alpha)
	return _pack_pcm16(data, true)


func _make_rumble_loop() -> AudioStreamWAV:
	var n := SAMPLE_RATE
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071
	var lp := 0.0
	for i in n:
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.065)
		var t := float(i) / float(SAMPLE_RATE)
		data[i] = (lp * 1.6 + sin(TAU * 42.0 * t) * 0.20) * 0.48
	for i in 512:
		var alpha := float(i) / 512.0
		data[n - 512 + i] = lerpf(data[n - 512 + i], data[i], alpha)
	return _pack_pcm16(data, true)


func _make_shift_pop(upshift: bool) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.14)
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337 if upshift else 1338
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * (28.0 if upshift else 22.0))
		var freq := lerpf(210.0, 95.0, t / 0.14) if upshift else lerpf(180.0, 320.0, t / 0.14)
		var tone := sin(TAU * freq * t) * 0.55
		var crackle := rng.randf_range(-1.0, 1.0) * 0.30 * exp(-t * 48.0)
		data[i] = (tone + crackle) * env * 0.72
	return _pack_pcm16(data, false)


func _make_boost_whoosh() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.58)
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9009
	var lp := 0.0
	for i in n:
		var u := float(i) / float(n)
		var env := sin(pow(u, 0.55) * PI)
		var cutoff := lerpf(0.08, 0.42, sin(u * PI))
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), cutoff)
		var turbine := sin(TAU * lerpf(220.0, 880.0, u) * float(i) / float(SAMPLE_RATE)) * 0.18
		data[i] = (lp * 0.78 + turbine) * env * 0.70
	return _pack_pcm16(data, false)


func _make_collision_thud() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.28)
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5511
	var lp := 0.0
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 16.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.20)
		var bass := sin(TAU * lerpf(118.0, 38.0, t / 0.28) * t) * 0.72
		data[i] = (bass + lp * 0.52) * env * 0.85
	return _pack_pcm16(data, false)


func _make_tone_burst(freq: float, dur: float, amp: float, harm: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedFloat32Array()
	data.resize(n)
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var u := float(i) / float(n)
		var env := minf(u * 18.0, 1.0) * pow(1.0 - u, 1.25)
		var s := sin(TAU * freq * t) + sin(TAU * freq * 2.0 * t) * harm
		data[i] = s * env * amp
	return _pack_pcm16(data, false)


func _make_chime(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedFloat32Array()
	data.resize(n)
	var step := dur / float(maxi(freqs.size(), 1))
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var val := 0.0
		for k in freqs.size():
			var start_t := float(k) * step * 0.55
			if t >= start_t:
				var dt := t - start_t
				var env := minf(dt * 45.0, 1.0) * exp(-dt * 4.5)
				val += sin(TAU * float(freqs[k]) * dt) * env * (0.75 / float(freqs.size()))
		data[i] = val * amp * 1.9
	return _pack_pcm16(data, false)


func _make_swoosh(dur: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedFloat32Array()
	data.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var lp := 0.0
	for i in n:
		var u := float(i) / float(n)
		var env := sin(u * PI)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), lerpf(0.05, 0.28, u))
		data[i] = lp * env * 0.45
	return _pack_pcm16(data, false)


func _make_menu_ambient() -> AudioStreamWAV:
	# Seamless 8-second warm dark-showroom ambient pad (integer cycles -> zero loop click)
	var dur := 8.0
	var n := int(SAMPLE_RATE * dur)
	var data := PackedFloat32Array()
	data.resize(n)
	# Warm Am9sus4 chord frequencies with exact integer cycles over 8.0s
	var freqs := [55.0, 110.0, 165.0, 196.0, 220.0, 247.0]
	var weights := [0.22, 0.24, 0.16, 0.12, 0.10, 0.06]
	var lp := 0.0
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var swell := 0.78 + 0.22 * sin(TAU * 0.125 * t)
		var sub_swell := 0.85 + 0.15 * cos(TAU * 0.25 * t)
		var sig := 0.0
		for k in freqs.size():
			var f := float(freqs[k])
			var w := float(weights[k])
			# Soft detuned pair using exact integer-cycle +/- 0.125 Hz offsets
			var s1 := sin(TAU * f * t)
			var s2 := sin(TAU * (f + 0.125) * t + 0.5)
			# Gentle triangle warmth on lower voices
			var tri := (2.0 / PI) * asin(s1) if k < 2 else s1
			sig += (s1 * 0.65 + s2 * 0.25 + tri * 0.10) * w
		lp = lerpf(lp, sig, 0.08)
		data[i] = clampf(lp * swell * sub_swell * 0.34, -0.95, 0.95)
	return _pack_pcm16(data, true)


func _make_synthwave_loop() -> AudioStreamWAV:
	# Upbeat 4-bar synthwave driving loop at 120 BPM (8.0s exact)
	var dur := 8.0
	var n := int(SAMPLE_RATE * dur)
	var data := PackedFloat32Array()
	data.resize(n)
	var bass_roots := [55.0, 55.0, 43.65, 49.0]  # A1, A1, F1, G1
	var arp_notes := [220.0, 261.63, 329.63, 392.0, 329.63, 261.63, 220.0, 329.63]
	for i in n:
		var t := float(i) / float(SAMPLE_RATE)
		var bar := int(floor(t / 2.0)) % 4
		var beat_t := fposmod(t, 0.5)
		var eighth_idx := int(floor(t / 0.25))
		var eighth_t := fposmod(t, 0.25)

		# Kick drum on every beat
		var kick_env := exp(-beat_t * 22.0)
		var kick := sin(TAU * lerpf(118.0, 44.0, minf(beat_t * 9.0, 1.0)) * beat_t) * kick_env * 0.42

		# Driving synthwave bassline on 8th notes
		var root_f := float(bass_roots[bar])
		var bass_env := exp(-eighth_t * 7.5)
		var bass := tanh((sin(TAU * root_f * t) + 0.45 * sin(TAU * root_f * 2.0 * t)) * 1.5) * bass_env * 0.26

		# Shimmering arpeggio pulse
		var arp_f := float(arp_notes[eighth_idx % arp_notes.size()]) * (0.8 if bar == 2 else 1.0)
		var arp_env := exp(-eighth_t * 9.0)
		var arp := sin(TAU * arp_f * t) * arp_env * 0.11

		# Soft pad shimmer
		var pad := (sin(TAU * root_f * 4.0 * t) + sin(TAU * root_f * 6.0 * t)) * 0.045

		data[i] = clampf(kick + bass + arp + pad, -0.92, 0.92)
	return _pack_pcm16(data, true)
