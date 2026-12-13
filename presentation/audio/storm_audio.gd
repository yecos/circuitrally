class_name StormAudio
extends AudioStreamPlayer

var rain := 0.0
var _rain_gain := 0.0
var _rolling := 0.0
var _crack := 0.0
var _drops := Vector2.ZERO
var playback: AudioStreamGeneratorPlayback
var sample_rate: float = 22050.0
var thunder_envelope: float = 0.0
var thunder_strength: float = 0.0
var phase_low: float = 0.0
var phase_rumble: float = 0.0
var noise_state: int = 421337

func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = sample_rate
	generator.buffer_length = 0.22
	stream = generator
	volume_db = -8.0
	# Sin ventana (pruebas y CI) no se reproduce: en Windows, Godot 4.7.2 puede caerse
	# al cerrar (-1073741819) mientras suena un AudioStreamGenerator.
	if DisplayServer.get_name() != "headless":
		play()
		playback = get_stream_playback() as AudioStreamGeneratorPlayback
	_process(0.0)

func trigger_thunder(strength: float = 1.0) -> void:
	thunder_strength = clampf(strength, 0.15, 1.0)
	thunder_envelope = 1.0
	_crack = 1.0

func _process(_delta: float) -> void:
	if playback == null:
		return

	var available := playback.get_frames_available()
	if available <= 0:
		return

	for _i in range(available):
		noise_state = int((noise_state * 1664525 + 1013904223) & 0x7fffffff)
		var noise := float(noise_state) / 1073741824.0 - 1.0
		var stereo := Vector2(noise, float(noise_state & 65535) / 32768.0 - 1.0)
		_rain_gain += (rain - _rain_gain) * 0.00015
		_drops += (stereo - _drops) * 0.38
		var bed := (stereo * 0.042 + _drops * 0.085) * _rain_gain
		if thunder_envelope > 0.0008:
			_rolling += (noise - _rolling) * 0.021
			phase_low += TAU * (32.0 + 19.0 * thunder_envelope) / sample_rate
			phase_rumble += TAU * (57.0 + 24.0 * _crack) / sample_rate
			var body := sin(phase_low) * 0.26 + sin(phase_rumble) * 0.12 + _rolling * 1.7
			var thunder := (body * thunder_envelope + noise * _crack * 0.47) * thunder_strength
			bed += Vector2.ONE * tanh(thunder)
			thunder_envelope *= 0.999907
			_crack *= 0.9987
		else:
			thunder_envelope = 0.0
		playback.push_frame(bed)
