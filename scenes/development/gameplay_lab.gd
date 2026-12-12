extends Node3D
## Gameplay Lab: conducción, medidas, choques y rivales con gráficos ligeros.
##
## Usa el vehículo, los rivales y las barreras de producción. Los parámetros que se
## cambian aquí no se guardan: cópialos a ArcadeCarController3D cuando convenzan.

const LAYOUTS := ["default", "red_blue_pro"]
const START_RATIO := 0.018
const MAX_RIVALS := 5
## Parámetro, mínimo y máximo de cada control.
const TUNING := [
	["tire_mu", 0.6, 1.8],
	["front_cornering_stiffness", 40000.0, 130000.0],
	["rear_cornering_stiffness", 40000.0, 130000.0],
	["stability_assist", 0.0, 1.0],
	["max_controlled_slip_deg", 10.0, 50.0],
	["max_steer_low_speed_deg", 15.0, 40.0],
	["max_steer_high_speed_deg", 4.0, 16.0],
	["steering_input_rate", 2.0, 10.0],
	["max_engine_torque_nm", 200.0, 600.0],
	["brake_force", 15.0, 60.0],
	["vehicle_mass", 800.0, 1800.0],
	["surface_grip_offroad", 0.2, 1.0],
	["car_restitution", 0.0, 0.8],
]

var track: TrackSpline
var player: ArcadeCarController3D
var rivals: Array[AIRacer3D] = []
var target_car: ArcadeCarController3D
var last_benchmark: Dictionary = {}

var _camera: RaceCamera3D
var _terrain: TerrainBuilder3D
var _defaults: Dictionary = {}
var _sliders: Dictionary = {}
var _rivals_slider: HSlider
var _telemetry: Label
var _results: Label

func _ready() -> void:
	InputActions.register_defaults()
	_build_light()
	_build_track(LAYOUTS[0])
	player = ArcadeCarController3D.new()
	player.name = "PlayerCar"
	player.track = track
	player.add_to_group("race_cars")
	add_child(player)
	VehiclePresenter3D.attach(player, player.state, VehicleLiveries.PLAYER, track)
	_defaults = VehicleBenchmark.tuning_of(player)
	_camera = RaceCamera3D.new()
	_camera.target = player
	_camera.state = player.state
	add_child(_camera)
	reset_player()
	_build_panels()
	print("HGE_GAMEPLAY_LAB_READY")

func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 6 == 0:
		_update_telemetry()

func set_layout(index: int) -> void:
	clear_target()
	_rivals_slider.value = 0
	set_rival_count(0)
	track.free()
	_build_track(LAYOUTS[index])
	player.track = track
	for child in player.get_children():
		if child is VehiclePresenter3D:
			child.free()
	VehiclePresenter3D.attach(player, player.state, VehicleLiveries.PLAYER, track)
	reset_player()

func reset_player() -> void:
	_place(player, START_RATIO, 0.0)
	player.fuel_liters = player.fuel_capacity_liters
	player.tire_health = 1.0
	player.damage = 0.0
	player.publish_state()
	var forward := -player.global_transform.basis.z.normalized()
	_camera.global_position = player.global_position + Vector3.UP * _camera.height - forward * _camera.follow_distance

func set_autopilot(enabled: bool) -> void:
	player.autopilot_enabled = enabled
	player.input_enabled = not enabled

## Coloca los rivales por delante del jugador.
func set_rival_count(count: int) -> void:
	for rival in rivals:
		rival.free()
	rivals.clear()
	for i in range(clampi(count, 0, MAX_RIVALS)):
		var rival := AIRacer3D.new()
		rival.name = "Rival%d" % (i + 1)
		rival.track = track
		rival.lane_offset = -0.9 if i % 2 == 0 else 0.9
		var ratio := fposmod(START_RATIO + float(i + 1) * 9.0 / track.get_length(), 1.0)
		rival.progress_ratio = ratio
		add_child(rival)
		_place(rival, ratio, rival.lane_offset)
		VehiclePresenter3D.attach(rival, rival.state, VehicleLiveries.rival(i), track)
		rivals.append(rival)

## Lanza al jugador contra un coche parado 12 m más adelante. Retira los rivales para
## que el choque sea repetible.
func launch_collision(speed_kmh: float, target_mass: float) -> void:
	clear_target()
	_rivals_slider.value = 0
	set_rival_count(0)
	reset_player()
	target_car = ArcadeCarController3D.new()
	target_car.name = "TargetCar"
	target_car.track = track
	target_car.input_enabled = false
	target_car.vehicle_mass = target_mass
	target_car.add_to_group("race_cars")
	add_child(target_car)
	target_car.global_transform = player.global_transform.translated_local(Vector3(0.0, 0.0, -12.0))
	target_car.reset_dynamics()
	VehiclePresenter3D.attach(target_car, target_car.state, VehicleLiveries.rival(0), track)
	player.longitudinal_speed = speed_kmh / 3.6
	player.current_gear = 3
	player.pending_gear = 3

func clear_target() -> void:
	if is_instance_valid(target_car):
		target_car.free()
	target_car = null

func set_tuning(parameter: String, value: float) -> void:
	player.set(parameter, value)

func restore_tuning() -> void:
	for parameter: String in _defaults:
		player.set(parameter, _defaults[parameter])
	for parameter: String in _sliders:
		(_sliders[parameter] as HSlider).value = _defaults[parameter]

## Mide la configuración actual y la compara con la de producción.
func run_benchmark() -> void:
	var base := VehicleBenchmark.run(_defaults)
	last_benchmark = VehicleBenchmark.run(VehicleBenchmark.tuning_of(player))
	var rows := [
		["0-100 km/h", "zero_to_hundred_s", "s"], ["Velocidad a 14 s", "speed_after_14s_kmh", "km/h"],
		["Frenada 100-0", "braking_distance_m", "m"], ["Tiempo de frenada", "braking_time_s", "s"],
		["Giro a 80: deslizamiento", "step_slip_deg", "°"], ["Giro a 80: guiñada", "step_yaw_deg_s", "°/s"],
		["Derrape máximo", "drift_slip_deg", "°"], ["Recuperación", "drift_recovery_s", "s"],
	]
	var lines: Array[String] = ["Actual (producción)"]
	for row: Array in rows:
		lines.append("%s: %.2f (%.2f) %s" % [row[0], last_benchmark[row[1]], base[row[1]], row[2]])
	_results.text = "\n".join(lines)
	print("HGE_GAMEPLAY_LAB_BENCHMARK ", last_benchmark)

func copy_tuning() -> void:
	var lines: Array[String] = []
	for parameter: String in _defaults:
		if not is_equal_approx(player.get(parameter), _defaults[parameter]):
			lines.append("%s = %s  # antes %s" % [parameter, player.get(parameter), _defaults[parameter]])
	DisplayServer.clipboard_set("\n".join(lines))

func _place(car: ArcadeCarController3D, ratio: float, lane: float) -> void:
	var spawn := track.get_world_transform_at_ratio(ratio)
	spawn.origin += spawn.basis.x * lane + Vector3.UP * car.ride_height
	car.global_transform = spawn
	car.reset_dynamics()

func _build_track(layout: String) -> void:
	track = TrackSpline.new()
	track.name = "Track"
	track.auto_build_layout = layout
	TrackAssembly.attach(track)
	add_child(track)
	# En el circuito corto el terreno supera la calzada hasta 0,44 m (ART-03).
	_terrain.position.y = -0.5 if layout == "default" else 0.0

func _build_light() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#9fb4c4")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.6
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	add_child(sun)
	_terrain = TerrainBuilder3D.new()
	_terrain.world_size = 760.0
	_terrain.resolution = 160
	add_child(_terrain)

func _build_panels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var lab := DevPanel.new("Gameplay Lab")
	layer.add_child(lab)
	lab.dock(false)
	lab.add_heading("Prueba")
	lab.add_options(["Circuito corto", "Circuito principal"], 0, set_layout)
	lab.add_check("Piloto automático", false, set_autopilot)
	_rivals_slider = lab.add_slider("Rivales", 0, MAX_RIVALS, 0, func(value: float) -> void: set_rival_count(int(value)), 1.0)
	lab.add_buttons({"Reiniciar coche": reset_player})
	lab.add_heading("Choque contra un coche parado")
	var speed := lab.add_slider("Velocidad km/h", 10.0, 160.0, 60.0, func(_value: float) -> void: pass, 5.0)
	var mass := lab.add_slider("Masa del otro kg", 600.0, 3000.0, 1160.0, func(_value: float) -> void: pass, 20.0)
	lab.add_buttons({
		"Lanzar": func() -> void: launch_collision(speed.value, mass.value),
		"Quitar": clear_target
	})
	lab.add_heading("Telemetría")
	_telemetry = lab.add_text()

	var tuning := DevPanel.new("Parámetros", 390.0)
	layer.add_child(tuning)
	tuning.dock(true)
	for row: Array in TUNING:
		var parameter: String = row[0]
		_sliders[parameter] = tuning.add_slider(parameter, row[1], row[2], _defaults[parameter],
			func(value: float) -> void: set_tuning(parameter, value))
	tuning.add_buttons({"Restaurar": restore_tuning, "Copiar cambios": copy_tuning})
	tuning.add_heading("Medidas repetibles")
	tuning.add_buttons({"Medir": run_benchmark})
	_results = tuning.add_text()
	_results.text = "Compara esta configuración con la de producción."

func _update_telemetry() -> void:
	var data := player.telemetry()
	_telemetry.text = "\n".join([
		"%.0f km/h · marcha %s · %.0f rpm" % [data.speed_kmh, data.gear, data.engine_rpm],
		"Volante %.1f° · guiñada %.1f °/s" % [data.steering_angle_deg, data.yaw_rate_deg_s],
		"G long. %.2f · lat. %.2f" % [data.longitudinal_accel_g, data.lateral_accel_g],
		"Deslizamiento %.1f° · derrape %.2f" % [data.vehicle_slip_angle_deg, data.drift_intensity],
		"Saturación del. %.2f · tras. %.2f" % [data.front_tire_saturation, data.rear_tire_saturation],
		"Impactos %d · último %.1f m/s, %.0f N·s" % [data.impact_count, data.last_impact_speed_mps, data.last_impact_impulse_ns],
		"Daño %.0f %% · neumáticos %.0f %%" % [data.damage_percent, data.tire_percent],
		"Fuera de pista: %s" % ("sí" if data.offroad else "no"),
	])
