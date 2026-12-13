class_name CopilotVoice
extends Node
## Voz del copiloto (RALLY-09, #48). Recurso provisional, sin grabaciones ni
## servicios externos:
##  1. Si el sistema ofrece una voz en español (`DisplayServer.tts_*`), dice el texto.
##  2. Si no, suena un aviso corto generado: un tono por grado de la curva (más agudo
##     cuanto más cerrada), uno o dos pitidos según el peligro y un tono bajo para lo demás.
## Para las voces definitivas bastará con reproducir un audio por nota en `say()`.

const MIX_RATE := 22050.0
const BEEP_SECONDS := 0.09
const GAP_SECONDS := 0.07
const BASE_FREQUENCY := 520.0
const GRADE_STEP := 1.12

var volume_db := -8.0
## «tts» o «tono». Se decide al crear el nodo.
var mode := "tono"
var spoken: Array[String] = []
var last_tone := {}
var _voice_id := ""
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback

func _ready() -> void:
	# Sin la voz del sistema activada en el proyecto, pedirla da error en Linux.
	var voices := PackedStringArray()
	if ProjectSettings.get_setting("audio/general/text_to_speech", false):
		voices = DisplayServer.tts_get_voices_for_language("es")
	if not voices.is_empty():
		_voice_id = voices[0]
		mode = "tts"
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	generator.buffer_length = 0.6
	_player = AudioStreamPlayer.new()
	_player.stream = generator
	_player.volume_db = volume_db
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback

func _exit_tree() -> void:
	if DisplayServer.tts_is_speaking():
		DisplayServer.tts_stop()

## Describe el aviso sonoro de una nota: frecuencia y número de pitidos.
static func tone_for(n: Pacenote) -> Dictionary:
	if n.is_curve():
		return {"frequency": BASE_FREQUENCY * pow(GRADE_STEP, float(6 - n.grade)),
			"beeps": 2 if (n.kind == Pacenote.HAIRPIN or n.no_cut) else 1}
	return {"frequency": 330.0, "beeps": 1}

func say(n: Pacenote) -> void:
	spoken.append(n.text)
	if mode == "tts" and _voice_id != "":
		DisplayServer.tts_speak(n.text, _voice_id, 70, 1.0, 1.15, 0, true)
		return
	last_tone = tone_for(n)
	_beeps(float(last_tone.frequency), int(last_tone.beeps))

func _beeps(frequency: float, count: int) -> void:
	if _playback == null:
		return
	for b in count:
		var frames := int(BEEP_SECONDS * MIX_RATE)
		for i in frames:
			var t := float(i) / MIX_RATE
			var envelope := sin(PI * float(i) / frames)
			var v := sin(TAU * frequency * t) * 0.35 * envelope
			if _playback.can_push_buffer(1):
				_playback.push_frame(Vector2(v, v))
		for i in int(GAP_SECONDS * MIX_RATE):
			if _playback.can_push_buffer(1):
				_playback.push_frame(Vector2.ZERO)
