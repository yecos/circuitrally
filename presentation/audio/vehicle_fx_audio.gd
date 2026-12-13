class_name VehicleFxAudio3D
extends AudioStreamPlayer3D

var state: VehicleState
var playback: AudioStreamGeneratorPlayback
var sample_rate: float = 22050.0
var phase: float = 0.0
var wetness := 0.0
var _grit := 0.0
var _pebble := 0.0
var _rattle := 0.0
var _body := 0.0
var _resonance := 0.0
var _strike := 0.0
var _tire := 0.0
var _low := 0.0
var _mid := 0.0
var _thud := 0.0
var _ring := 0.0
var _crunch := 0.0
var _cooldown := 0.0
var noise_state: int = 1337
var impact_envelope: float = 0.0
var shift_envelope: float = 0.0
var _was_shifting: bool = false

func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = sample_rate
	generator.buffer_length = 0.12
	stream = generator
	unit_size = 10.0
	noise_state += int(get_instance_id() & 65535)
	max_distance = 50.0
	volume_db = -6.5
	# Sin ventana (pruebas y CI) no se reproduce: en Windows, Godot 4.7.2 puede caerse
	# al cerrar (-1073741819) mientras suena un AudioStreamGenerator.
	if DisplayServer.get_name() != "headless":
		play()
		playback = get_stream_playback() as AudioStreamGeneratorPlayback
	# Preparar el primer bloque antes del primer fotograma.
	_process(0.0)

func trigger_impact(strength: float) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if _cooldown > 0.0 and strength <= _strike:
		return
	_cooldown = 0.09
	_strike = strength
	_resonance = 480.0 + 240.0 * (1.0 - strength) + float(noise_state % 115)
	_rattle = strength * strength
	impact_envelope = strength
	_crunch = sqrt(strength)
	_thud = 0.0
	_ring = 0.0

func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if state == null or playback == null:
		return

	if state.is_shifting and not _was_shifting:
		shift_envelope = 1.0
	_was_shifting = state.is_shifting

	var available := playback.get_frames_available()
	if available <= 0:
		return

	var tire_gain := VehicleEffects3D.tire_slip(state) * (1.0 - wetness * 0.66)
	var road_gain := clampf(state.speed_kmh / 165.0, 0.0, 1.0)
	var gravel_gain := smoothstep(0.0, 90.0, state.speed_kmh) if state.is_offroad else 0.0
	var wind_gain := pow(road_gain, 1.55)
	var steam := smoothstep(0.4, 1.0, state.part(VehicleState.Part.RADIATOR))
	var step := TAU / sample_rate
	var pitch := 485.0 + state.speed_kmh * 1.85 + tire_gain * 205.0
	for _i in range(available):
		noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
		var noise := float(noise_state) / 1073741824.0 - 1.0
		_low += 0.044 * (noise - _low)
		_mid += 0.32 * (noise - _mid)
		_tire += 0.002 * (tire_gain - _tire)
		phase = fmod(phase + step * (pitch + 320.0 * _low), TAU)
		var squeal := (sin(phase) + sin(phase * 2.0) * 0.32 + _mid * 0.95) * _tire * 0.088
		var road := (_mid * 0.045 + (noise - _mid) * wetness * 0.052) * road_gain
		_grit += (gravel_gain - _grit) * 0.002
		if noise > 0.996 and _grit > 0.02:
			_pebble = _grit * (0.07 + absf(_mid) * 0.18)
		var gravel := (_mid + _low * 1.8) * _grit * 0.115 + noise * _pebble
		_pebble *= 0.992
		var hiss := (noise - _mid) * steam * 0.032
		var wind := _low * wind_gain * 0.24
		_body = fmod(_body + step * (94.0 + 42.0 * shift_envelope), TAU)
		var shift_clunk := (_mid + _low + sin(_body) * 0.72) * shift_envelope * 0.15
		var impact := 0.0
		if impact_envelope > 0.0001:
			_thud += step * (51.0 + 82.0 * _crunch)
			_ring += step * (_resonance + 130.0 * impact_envelope)
			impact = (sin(_thud) * 0.39 + _low * 0.54) * impact_envelope
			impact += (noise * 0.24 + sin(_ring) * 0.105 + _mid * 0.31) * _crunch
			impact_envelope *= 0.99954
			_crunch *= 0.9988
		# Vibración de chapa tras el ataque corto del golpe.
		if _rattle > 0.001:
			impact += _rattle * (sin(_body) * 0.095 + _mid * 0.21) * absf(sin(_body * 0.5))
			_rattle *= 0.99976
		var sample := tanh(squeal + road + gravel + wind + shift_clunk + impact + hiss)
		playback.push_frame(Vector2(sample, sample))
		shift_envelope *= 0.9984
