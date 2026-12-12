class_name LightingRig3D
extends Node3D
## Cielo, sol, luz de relleno, niebla y tratamiento de imagen.

var _environment_resource: Environment
var _sky_material: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _sky_fill: DirectionalLight3D

func _ready() -> void:
	_build_environment()

func _build_environment() -> void:
	var environment_node := WorldEnvironment.new()
	environment_node.name = "PremiumEnvironment"

	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#245f92")
	sky_material.sky_horizon_color = Color("#b8d7df")
	sky_material.ground_horizon_color = Color("#b9c9a1")
	sky_material.ground_bottom_color = Color("#3d5237")
	sky_material.sun_angle_max = 18.0
	sky_material.sun_curve = 0.06
	sky.sky_material = sky_material

	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_color = Color("#c5d9e4")
	environment.ambient_light_energy = 0.50
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.03
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.0
	environment.adjustment_contrast = 1.13
	environment.adjustment_saturation = 1.04

	_set_env_if_exists(environment, "ssao_enabled", true)
	_set_env_if_exists(environment, "ssao_radius", 1.45)
	_set_env_if_exists(environment, "ssao_intensity", 2.20)
	_set_env_if_exists(environment, "ssil_enabled", true)
	_set_env_if_exists(environment, "ssr_enabled", true)
	_set_env_if_exists(environment, "ssr_max_steps", 96)
	_set_env_if_exists(environment, "ssr_fade_in", 0.12)
	_set_env_if_exists(environment, "ssr_fade_out", 2.4)
	_set_env_if_exists(environment, "glow_enabled", true)
	_set_env_if_exists(environment, "glow_intensity", 0.34)
	_set_env_if_exists(environment, "glow_bloom", 0.040)
	_set_env_if_exists(environment, "fog_enabled", true)
	_set_env_if_exists(environment, "fog_light_color", Color("#cbdde2"))
	_set_env_if_exists(environment, "fog_density", 0.00038)
	_set_env_if_exists(environment, "fog_sky_affect", 0.03)
	_set_env_if_exists(environment, "volumetric_fog_enabled", true)
	_set_env_if_exists(environment, "volumetric_fog_density", 0.0032)
	_set_env_if_exists(environment, "volumetric_fog_length", 125.0)
	_set_env_if_exists(environment, "volumetric_fog_ambient_inject", 0.22)
	_set_env_if_exists(environment, "volumetric_fog_sky_affect", 0.08)

	environment_node.environment = environment
	_environment_resource = environment
	_sky_material = sky_material
	add_child(environment_node)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38.0, -42.0, 0.0)
	sun.light_color = Color("#ffdda9")
	sun.light_energy = 1.68
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 300.0
	sun.shadow_blur = 1.05
	sun.shadow_bias = 0.050
	sun.shadow_normal_bias = 1.20
	_sun = sun
	add_child(sun)

	# A low-energy cool fill keeps the shaded side of cars and pit buildings
	# readable while preserving a strong warm key-light direction.
	var sky_fill := DirectionalLight3D.new()
	sky_fill.name = "SkyFill"
	sky_fill.rotation_degrees = Vector3(-26.0, 136.0, 0.0)
	sky_fill.light_color = Color("#9fc6df")
	sky_fill.light_energy = 0.18
	sky_fill.shadow_enabled = false
	_sky_fill = sky_fill
	add_child(sky_fill)

func _set_env_if_exists(environment: Environment, property_name: String, value: Variant) -> void:
	for info in environment.get_property_list():
		if String(info.name) == property_name:
			environment.set(property_name, value)
			return

## Ajusta cielo, luces y niebla al estado meteorológico.
func apply(weather: WeatherState) -> void:
	if _environment_resource == null or _sky_material == null or _sun == null or _sky_fill == null:
		return

	var sky_top := Color("#214d79")
	var sky_horizon := Color("#e1a06d")
	var ground_horizon := Color("#9e8a66")
	var ground_bottom := Color("#35452f")
	var ambient_color := Color("#c3b8aa")
	var ambient_energy := 0.36
	var exposure := 1.00
	var contrast := 1.16
	var saturation := 1.08
	var sun_rotation := Vector3(-18.0, -58.0, 0.0)
	var sun_color := Color("#ffb66d")
	var sun_energy := 2.05
	var fill_color := Color("#7fa4c8")
	var fill_energy := 0.14
	var base_fog_density := 0.00042
	var base_volumetric_density := 0.0035

	match weather.time_preset:
		"day":
			sky_top = Color("#245f92")
			sky_horizon = Color("#b8d7df")
			ground_horizon = Color("#b9c9a1")
			ground_bottom = Color("#3d5237")
			ambient_color = Color("#c5d9e4")
			ambient_energy = 0.50
			exposure = 1.03
			contrast = 1.13
			saturation = 1.04
			sun_rotation = Vector3(-38.0, -42.0, 0.0)
			sun_color = Color("#ffdda9")
			sun_energy = 1.68
			fill_color = Color("#9fc6df")
			fill_energy = 0.18
			base_fog_density = 0.00038
			base_volumetric_density = 0.0032
		"night":
			sky_top = Color("#071124")
			sky_horizon = Color("#1b3150")
			ground_horizon = Color("#172431")
			ground_bottom = Color("#081014")
			ambient_color = Color("#607694")
			ambient_energy = 0.28
			exposure = 1.36
			contrast = 1.12
			saturation = 0.94
			sun_rotation = Vector3(-26.0, 34.0, 0.0)
			sun_color = Color("#b5cce3")
			sun_energy = 0.18
			fill_color = Color("#637fa8")
			fill_energy = 0.34
			base_fog_density = 0.00055
			base_volumetric_density = 0.0042

	var rain := clampf(weather.rain_intensity, 0.0, 1.0)
	var storm_top := Color("#101a26")
	var storm_horizon := Color("#536474")
	var storm_ground := Color("#303a36")
	sky_top = sky_top.lerp(storm_top, rain * 0.72)
	sky_horizon = sky_horizon.lerp(storm_horizon, rain * 0.74)
	ground_horizon = ground_horizon.lerp(storm_ground, rain * 0.66)
	ground_bottom = ground_bottom.lerp(Color("#18211f"), rain * 0.62)
	ambient_color = ambient_color.lerp(Color("#8798a8"), rain * 0.58)
	ambient_energy *= lerpf(1.0, 0.80, rain)
	sun_energy *= lerpf(1.0, 0.48, rain)
	fill_energy *= lerpf(1.0, 1.18, rain)
	saturation *= lerpf(1.0, 0.88, rain)

	_sky_material.sky_top_color = sky_top
	_sky_material.sky_horizon_color = sky_horizon
	_sky_material.ground_horizon_color = ground_horizon
	_sky_material.ground_bottom_color = ground_bottom
	_sky_material.sun_angle_max = 16.0 if weather.time_preset == "golden_hour" else 18.0

	_environment_resource.ambient_light_color = ambient_color
	_environment_resource.ambient_light_energy = ambient_energy
	_environment_resource.tonemap_exposure = exposure
	_environment_resource.adjustment_contrast = contrast
	_environment_resource.adjustment_saturation = saturation

	_set_env_if_exists(_environment_resource, "fog_light_color", sky_horizon.lerp(Color("#aab8c2"), rain * 0.45))
	_set_env_if_exists(_environment_resource, "fog_density", lerpf(base_fog_density, 0.00125, rain))
	_set_env_if_exists(_environment_resource, "fog_sky_affect", lerpf(0.03, 0.16, rain))
	_set_env_if_exists(_environment_resource, "volumetric_fog_density", lerpf(base_volumetric_density, 0.0080, rain))
	_set_env_if_exists(_environment_resource, "volumetric_fog_ambient_inject", lerpf(0.22, 0.38, rain))
	_set_env_if_exists(_environment_resource, "volumetric_fog_sky_affect", lerpf(0.08, 0.24, rain))

	_sun.rotation_degrees = sun_rotation
	_sun.light_color = sun_color
	_sun.light_energy = sun_energy
	_sky_fill.light_color = fill_color
	_sky_fill.light_energy = fill_energy
