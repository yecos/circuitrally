extends Node3D
## Escena principal: crea los sistemas de ambos departamentos y conecta sus contratos.
## La lógica de cada sistema vive en su módulo; aquí solo se compone.

var track: TrackSpline
var player: ArcadeCarController3D
var camera: RaceCamera3D
var ai_racers: Array[AIRacer3D] = []
var race_manager: RaceManager3D
var race_hud: RaceHUD
var runtime_bridge: HermesRuntimeBridge
var replay_manager: ReplayManager3D
var weather: WeatherController
var lighting: LightingRig3D
var weather_effects: WeatherEffects3D
var trackside: TracksideBuilder3D
var _closing: bool = false

## Tiempo que el servidor de audio necesita para liberar los generadores de sonido.
const CLOSE_AUDIO_RELEASE_SEC := 0.1

var current_time_preset: String:
	get: return weather.state.time_preset
var rain_intensity: float:
	get: return weather.state.rain_intensity

func _ready() -> void:
	get_tree().auto_accept_quit = false
	InputActions.register_defaults()
	_build_environment()
	_build_track()
	_build_trackside()
	_spawn_player()
	_spawn_ai()
	_spawn_camera()
	_spawn_race_manager()
	_spawn_replay_manager()
	_spawn_runtime_bridge()
	_build_weather()
	print("HGE_GODOT_RUNTIME_READY")

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("cycle_time_of_day"):
		weather.cycle_time_of_day()
	if Input.is_action_just_pressed("toggle_rain"):
		weather.set_rain_enabled(weather.state.rain_target < 0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		close_game()

## Cierra el juego sin dejar sonidos sin liberar (#31). El servidor de audio libera
## los AudioStreamGeneratorPlayback desde su hilo un poco después de borrar el nodo;
## si Godot sale antes, quedan como instancias perdidas al cerrar.
func close_game() -> void:
	if _closing:
		return
	_closing = true
	var tree := get_tree()
	queue_free()
	tree.create_timer(CLOSE_AUDIO_RELEASE_SEC, true, false, true).timeout.connect(tree.quit)

func set_time_of_day(preset: String) -> bool:
	return weather.set_time_of_day(preset)

func set_rain_intensity(value: float, immediate: bool = true) -> void:
	weather.set_rain_intensity(value, immediate)

func trigger_lightning(strength: float = 1.0) -> void:
	weather_effects.trigger_lightning(strength)

func weather_snapshot() -> Dictionary:
	return weather.snapshot()

func set_start_lights(count: int, green: bool = false) -> void:
	trackside.set_start_lights(count, green)

func _build_environment() -> void:
	lighting = LightingRig3D.new()
	lighting.name = "LightingRig"
	add_child(lighting)

	var terrain := TerrainBuilder3D.new()
	terrain.name = "RollingTerrain"
	terrain.world_size = 760.0
	terrain.resolution = 160
	add_child(terrain)

func _build_trackside() -> void:
	trackside = TracksideBuilder3D.new()
	trackside.name = "SafeTrackside"
	trackside.track = track
	add_child(trackside)
	trackside.rebuild()
	track.track_rebuilt.connect(trackside.rebuild)

func _build_weather() -> void:
	weather_effects = WeatherEffects3D.new()
	weather_effects.name = "WeatherEffects"
	weather_effects.follow = player
	add_child(weather_effects)

	weather = WeatherController.new()
	weather.name = "WeatherController"
	add_child(weather)
	weather.state.changed.connect(_apply_weather)
	track.track_rebuilt.connect(_apply_weather)
	_apply_weather()

func _apply_weather() -> void:
	var state := weather.state
	var night := state.night_factor()
	lighting.apply(state)
	weather_effects.apply(state)
	track.set_surface_wetness(state.surface_wetness)
	trackside.set_light_factor(maxf(night, state.rain_intensity * 0.34))
	get_tree().call_group(VehiclePresenter3D.GROUP, "set_environment_visuals", state.rain_intensity, night)

func _build_track() -> void:
	track = TrackSpline.new()
	track.name = "RedBlueCircuitPRO"
	track.auto_build_layout = "red_blue_pro"
	TrackAssembly.attach(track)
	add_child(track)

func _spawn_player() -> void:
	player = ArcadeCarController3D.new()
	player.name = "PlayerCar"
	player.track = track
	player.add_to_group("race_cars")
	add_child(player)

	var spawn := track.get_world_transform_at_ratio(0.018)
	spawn.origin += spawn.basis.x * -1.4 + Vector3.UP * 0.48
	player.global_transform = spawn
	VehiclePresenter3D.attach(player, player.state, VehicleLiveries.PLAYER, track)
	trackside.vehicle_state = player.state

func _spawn_ai() -> void:
	for i in range(5):
		var ai := AIRacer3D.new()
		ai.name = "Rival%d" % (i + 1)
		ai.track = track
		ai.progress_ratio = fposmod(0.985 - float(i) * 0.012, 1.0)

		# Same physics for every car. Only the driver's decisions change.
		var styles := ["smooth", "balanced", "late_braker", "drifter", "aggressive"]
		var drift_biases := [0.04, 0.16, 0.24, 0.78, 0.48]
		var late_brake_biases := [0.00, 0.10, 0.55, 0.24, 0.48]
		var throttle_commitments := [0.42, 0.58, 0.68, 0.90, 0.78]
		var countersteer_skills := [0.92, 0.90, 0.84, 0.94, 0.86]
		var line_variations := [0.12, 0.22, 0.34, 0.46, 0.58]

		ai.speed_mps = 25.0 + float(i) * 0.80
		ai.driver_skill = clampf(0.82 + float(i) * 0.03, 0.0, 1.0)
		ai.aggression = clampf(0.38 + float(i) * 0.12, 0.0, 1.0)
		ai.braking_confidence = clampf(0.86 + float(i) * 0.025, 0.0, 1.0)
		ai.lane_offset = (float(i % 3) - 1.0) * 0.92

		ai.driving_style = styles[i]
		ai.drift_bias = drift_biases[i]
		ai.late_brake_bias = late_brake_biases[i]
		ai.throttle_commitment = throttle_commitments[i]
		ai.countersteer_skill = countersteer_skills[i]
		ai.line_variation = line_variations[i]
		ai.line_phase = float(i) * 1.37
		add_child(ai)

		var spawn := track.get_world_transform_at_ratio(ai.progress_ratio)
		spawn.origin += spawn.basis.x * ai.lane_offset + Vector3.UP * 0.48
		ai.global_transform = spawn
		ai.reset_dynamics()
		VehiclePresenter3D.attach(ai, ai.state, VehicleLiveries.rival(i), track)
		ai_racers.append(ai)

func _spawn_camera() -> void:
	camera = RaceCamera3D.new()
	camera.name = "RaceCamera"
	camera.target = player
	camera.state = player.state
	add_child(camera)

	var forward := -player.global_transform.basis.z.normalized()
	camera.global_position = player.global_position + Vector3.UP * camera.height - forward * camera.follow_distance
	camera.look_at(player.global_position + forward * camera.look_ahead, Vector3.UP)

func _spawn_race_manager() -> void:
	race_manager = RaceManager3D.new()
	race_manager.name = "RaceManager"
	race_manager.track = track
	race_manager.player = player
	race_manager.ai_racers = ai_racers
	race_manager.total_laps = 3
	race_manager.state.start_lights_changed.connect(trackside.set_start_lights)
	race_manager.state.flag_changed.connect(trackside.set_race_flag)
	add_child(race_manager)

	race_hud = RaceHUD.new()
	race_hud.name = "RaceHUD"
	race_hud.race = race_manager.state
	race_hud.vehicle = player.state
	add_child(race_hud)

func _spawn_replay_manager() -> void:
	replay_manager = ReplayManager3D.new()
	replay_manager.name = "ReplayManager"
	replay_manager.player = player
	replay_manager.state = player.state
	replay_manager.replay_started.connect(player.begin_replay)
	replay_manager.replay_pose_requested.connect(player.set_replay_pose)
	replay_manager.replay_finished.connect(player.end_replay)
	replay_manager.track = track
	replay_manager.live_camera = camera
	replay_manager.race_hud = race_hud
	add_child(replay_manager)

func _spawn_runtime_bridge() -> void:
	runtime_bridge = HermesRuntimeBridge.new()
	runtime_bridge.name = "HermesRuntimeBridge"
	runtime_bridge.player = player
	runtime_bridge.track = track
	runtime_bridge.ai_racers = ai_racers
	runtime_bridge.race_manager = race_manager
	runtime_bridge.replay_manager = replay_manager
	add_child(runtime_bridge)
