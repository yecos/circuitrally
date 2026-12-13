class_name WeatherEffects3D
extends Node3D
## Lluvia, relámpagos y truenos. No afecta a la conducción.

## La lluvia se emite alrededor de este nodo.
var follow: Node3D

var _rain: float = 0.0
var _rain_field: GPUParticles3D
var _lightning_light: DirectionalLight3D
var _lightning_flash: float = 0.0
var _lightning_timer: float = 5.5
var _storm_audio: StormAudio

func _ready() -> void:
	_build_weather_system()

func _process(delta: float) -> void:
	_update_storm(delta)
	if is_instance_valid(follow):
		_rain_field.global_position = follow.global_position + Vector3.UP * 6.5

func apply(weather: WeatherState) -> void:
	_rain = weather.rain_intensity
	_storm_audio.rain = _rain
	_rain_field.emitting = _rain > 0.015
	_rain_field.amount_ratio = _rain

func _build_weather_system() -> void:
	_rain_field = GPUParticles3D.new()
	_rain_field.name = "RainField"
	_rain_field.amount = 1150
	_rain_field.lifetime = 0.72
	_rain_field.randomness = 0.18
	_rain_field.emitting = false
	_rain_field.local_coords = false
	_rain_field.fixed_fps = 30
	_rain_field.visibility_aabb = AABB(Vector3(-30.0, -16.0, -34.0), Vector3(60.0, 34.0, 68.0))

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(18.0, 7.5, 24.0)
	process.direction = Vector3(-0.13, -1.0, 0.08).normalized()
	process.spread = 3.5
	process.initial_velocity_min = 24.0
	process.initial_velocity_max = 34.0
	process.gravity = Vector3(0.0, -18.0, 0.0)

	var rain_gradient := Gradient.new()
	rain_gradient.set_color(0, Color(0.72, 0.84, 0.92, 0.0))
	rain_gradient.set_color(1, Color(0.60, 0.76, 0.88, 0.0))
	rain_gradient.add_point(0.12, Color(0.72, 0.84, 0.92, 0.38))
	rain_gradient.add_point(0.80, Color(0.60, 0.76, 0.88, 0.30))
	var rain_color := GradientTexture1D.new()
	rain_color.gradient = rain_gradient
	process.color_ramp = rain_color
	_rain_field.process_material = process

	var streak := BoxMesh.new()
	streak.size = Vector3(0.008, 0.38, 0.008)
	var streak_material := StandardMaterial3D.new()
	streak_material.albedo_color = Color(0.78, 0.88, 0.96, 0.30)
	streak_material.vertex_color_use_as_albedo = true
	streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = streak_material
	_rain_field.draw_pass_1 = streak
	add_child(_rain_field)

	_lightning_light = DirectionalLight3D.new()
	_lightning_light.name = "LightningFlash"
	_lightning_light.rotation_degrees = Vector3(-62.0, 28.0, 0.0)
	_lightning_light.light_color = Color("#d8e7ff")
	_lightning_light.light_energy = 0.0
	_lightning_light.shadow_enabled = false
	add_child(_lightning_light)

	_storm_audio = StormAudio.new()
	_storm_audio.name = "StormAudio"
	add_child(_storm_audio)

func _update_storm(delta: float) -> void:
	if _rain < 0.68:
		_lightning_flash = move_toward(_lightning_flash, 0.0, delta * 7.0)
		_lightning_light.light_energy = _lightning_flash * 3.8
		_lightning_timer = maxf(_lightning_timer, 3.5)
		return

	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		trigger_lightning()
		var phase := float(Time.get_ticks_msec() % 4000) / 4000.0
		_lightning_timer = 5.0 + phase * 4.5

	_lightning_flash = move_toward(_lightning_flash, 0.0, delta * 5.5)
	_lightning_light.light_energy = _lightning_flash * 4.2

func trigger_lightning(strength: float = 1.0) -> void:
	var clamped := clampf(strength, 0.2, 1.0)
	_lightning_flash = clamped
	if _lightning_light:
		_lightning_light.light_energy = clamped * 4.2
	if _storm_audio:
		_storm_audio.trigger_thunder(clamped)
