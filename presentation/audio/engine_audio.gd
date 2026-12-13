class_name EngineAudio3D
extends AudioStreamPlayer3D

var variant := 1
var _release := 0.0
var _loaded := false
var _frequency := 36.0
var _gain := 0.0
var _rumble := 0.0
var _seed := 531
var state: VehicleState
var playback: AudioStreamGeneratorPlayback
var phase: float = 0.0
var sub_phase: float = 0.0
var whine_phase: float = 0.0
var sample_rate: float = 22050.0
var _smooth_rpm: float = 0.0
var _smooth_load: float = 0.0
var _shift_pop_envelope: float = 0.0
var _was_shifting: bool = false

func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = sample_rate
	generator.buffer_length = 0.12
	stream = generator
	unit_size = 10.0
	_seed += int(get_instance_id() & 65535)
	max_distance = 58.0
	volume_db = -7.5
	# Sin ventana (pruebas y CI) no se reproduce: en Windows, Godot 4.7.2 puede caerse
	# al cerrar (-1073741819) mientras suena un AudioStreamGenerator.
	if DisplayServer.get_name() != "headless":
		play()
		playback = get_stream_playback() as AudioStreamGeneratorPlayback
	# Preparar el primer bloque antes del primer fotograma.
	_process(0.0)

func _process(delta: float) -> void:
	if state == null or playback == null:
		return

	var raw_rpm := clampf(
		(state.engine_rpm - state.idle_rpm) / maxf(1.0, state.redline_rpm - state.idle_rpm),
		0.0,
		1.08
	)
	_smooth_rpm = lerpf(_smooth_rpm, raw_rpm, 1.0 - exp(-14.0 * delta))
	_smooth_load = lerpf(_smooth_load, clampf(state.throttle_input, 0.0, 1.0), 1.0 - exp(-10.0 * delta))

	# Descarga de admisión al cerrar gas después de acelerar.
	if _smooth_load > 0.72:
		_loaded = true
	if _loaded and state.throttle_input < 0.18:
		_release = _smooth_rpm * _smooth_load
		_loaded = false

	if state.is_shifting and not _was_shifting:
		_shift_pop_envelope = 1.0
	_was_shifting = state.is_shifting

	var available := playback.get_frames_available()
	if available <= 0:
		return

	var shift_cut := 0.40 if state.is_shifting else 1.0
	# Perfiles sonoros GT: pulsos por vuelta del cigüeñal.
	var pulses := 2.0 if variant == 1 else (3.0 if variant == 2 else (4.0 if variant == 3 else 2.5))
	var rpm := lerpf(state.idle_rpm, state.redline_rpm, _smooth_rpm)
	var firing_frequency := rpm * pulses / 60.0
	var heat := smoothstep(0.72, 1.0, state.engine_heat)
	var damage := maxf(heat, state.part(VehicleState.Part.ENGINE))
	var step := TAU / sample_rate
	var coast := _smooth_rpm * (1.0 - _smooth_load)
	var rasp := [0.17, 0.25, 0.12, 0.29][clampi(variant - 1, 0, 3)] as float
	var gear_whine_frequency := 245.0 + state.speed_kmh * 4.2 + float(maxi(state.current_gear, 1)) * 48.0
	var amplitude := (0.055 + _smooth_load * 0.115 + _smooth_rpm * 0.042) * shift_cut
	var whine_gain := clampf(state.speed_kmh / 170.0, 0.0, 1.0) * 0.014

	for _i in range(available):
		_frequency += (firing_frequency - _frequency) * 0.005
		var advance := step * _frequency * (1.0 + _rumble * (0.022 + damage * 0.12))
		phase = fmod(phase + advance, TAU)
		sub_phase = fmod(sub_phase + advance * 0.5, TAU)
		_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
		var noise := float(_seed) / 1073741824.0 - 1.0
		_rumble += 0.13 * (noise - _rumble)
		_gain += 0.004 * (amplitude - _gain)
		whine_phase = fmod(whine_phase + TAU * gear_whine_frequency / sample_rate, TAU)

		var exhaust := (
			sin(phase) * 0.47
			+ sin(phase * 2.0) * rasp
			+ sin(phase * 3.0) * 0.095
			+ sin(sub_phase) * 0.31 + _rumble * 0.36
		)
		var intake := (sin(phase * 4.0) + 0.55 * sin(phase * 6.0)) * _smooth_load * 0.018
		var whine := sin(whine_phase) * whine_gain
		var shift_pop := (sin(sub_phase) + noise * 0.66) * _shift_pop_envelope * 0.072
		var pulse := maxf(0.0, sin(phase))
		var burble := _rumble * pulse * (0.16 * coast + 0.28 * damage)
		var release := (noise - _rumble) * _release * 0.067
		_release *= 0.99955
		var sample := tanh((exhaust * _gain + intake + whine + shift_pop + burble + release) * 1.75) * 0.78
		playback.push_frame(Vector2(sample, sample))
		_shift_pop_envelope *= 0.9981
