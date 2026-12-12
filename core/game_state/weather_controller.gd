class_name WeatherController
extends Node
## Única pieza que escribe WeatherState: hora del día, lluvia y agua en la pista.

var state: WeatherState = WeatherState.new()

func _process(delta: float) -> void:
	_update_weather_transition(delta)

func cycle_time_of_day() -> void:
	var index := WeatherState.TIME_PRESETS.find(state.time_preset)
	index = (index + 1) % WeatherState.TIME_PRESETS.size()
	set_time_of_day(String(WeatherState.TIME_PRESETS[index]))

func set_time_of_day(preset: String) -> bool:
	if not WeatherState.TIME_PRESETS.has(preset):
		return false
	state.time_preset = preset
	state.changed.emit()
	print("HGE_TIME_PRESET ", state.time_preset)
	return true

func set_rain_enabled(enabled: bool) -> void:
	state.rain_target = 1.0 if enabled else 0.0
	print("HGE_RAIN_TARGET ", state.rain_target)

func set_rain_intensity(value: float, immediate: bool = true) -> void:
	state.rain_target = clampf(value, 0.0, 1.0)
	if immediate:
		_set_current_rain(state.rain_target)

func _update_weather_transition(delta: float) -> void:
	if is_equal_approx(state.rain_intensity, state.rain_target):
		return
	_set_current_rain(move_toward(state.rain_intensity, state.rain_target, delta * 0.24))

func _set_current_rain(value: float) -> void:
	state.rain_intensity = value
	# La pista se moja y se seca al ritmo de la lluvia.
	state.surface_wetness = value
	state.changed.emit()

func snapshot() -> Dictionary:
	return {
		"time_preset": state.time_preset,
		"rain_intensity": snappedf(state.rain_intensity, 0.01),
		"rain_target": snappedf(state.rain_target, 0.01),
		"surface_wetness": snappedf(state.surface_wetness, 0.01)
	}
