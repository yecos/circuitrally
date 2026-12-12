extends Node3D
## Art Studio: inspección de arte, luz, clima, efectos y sonido sin carrera ni física.
##
## Usa los presentadores de producción. El estado del vehículo se simula con los
## controles del panel, así que no depende de gameplay/.
## Ratón: botón derecho para orbitar, rueda para acercar.

const SCENES := ["Estudio", "Circuito principal", "Circuito corto"]
const SCENE_LAYOUTS := ["", "red_blue_pro", "default"]
const MEASURE_SECONDS := 5.0

var state: VehicleState = VehicleState.new()
var weather: WeatherController
var presenter: VehiclePresenter3D
var last_measure: Dictionary = {}

var _lighting: LightingRig3D
var _weather_effects: WeatherEffects3D
var _turntable: Node3D
var _studio: Node3D
var _samples: Array[ShaderMaterial] = []
var _track: TrackSpline
var _trackside: TracksideBuilder3D
var _terrain: TerrainBuilder3D
var _camera: Camera3D
var _yaw: float = 0.7
var _pitch: float = 0.32
var _distance: float = 7.5
var _rotate: bool = false
var _track_ratio: float = 0.02
var _livery: int = -1
var _performance: Label
var _frame_times: PackedFloat32Array = []
var _measure_left: float = 0.0
var _draw_calls: float = 0.0
var _closing: bool = false

## Cierra sin dejar sonidos sin liberar (#31). Ver CleanExit.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _closing:
		_closing = true
		var tree := get_tree()
		queue_free()
		CleanExit.quit(tree)

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_lighting = LightingRig3D.new()
	add_child(_lighting)
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	add_child(_turntable)
	_weather_effects = WeatherEffects3D.new()
	_weather_effects.follow = _turntable
	add_child(_weather_effects)
	weather = WeatherController.new()
	add_child(weather)
	weather.state.changed.connect(_apply_weather)
	_camera = Camera3D.new()
	_camera.fov = 46.5
	_camera.current = true
	add_child(_camera)
	_build_studio()
	state.active = true
	set_livery(-1)
	weather.set_time_of_day("day")
	_build_panels()
	print("HGE_ART_STUDIO_READY")

func _process(delta: float) -> void:
	if _rotate:
		_turntable.rotate_y(delta * 0.5)
	var target := _turntable.global_position + Vector3.UP * 0.6
	var direction := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw))
	_camera.global_position = target + direction * _distance
	_camera.look_at(target)
	_update_performance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_yaw -= event.relative.x * 0.008
		_pitch = clampf(_pitch + event.relative.y * 0.006, 0.03, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(2.5, _distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(120.0, _distance * 1.1)

## -1 es el coche del jugador; desde 0, los rivales.
func set_livery(index: int) -> void:
	_livery = index
	if presenter:
		# Liberarlo con free() mientras su sonido se mezcla deja a veces colgado el
		# hilo de audio al cerrar Godot (#53). Se saca del árbol y se borra al final
		# del fotograma; fuera del árbol ya no lee la pista que set_scenery libera.
		presenter.get_parent().remove_child(presenter)
		presenter.queue_free()
	presenter = VehiclePresenter3D.attach(
		_turntable, state, VehicleLiveries.PLAYER if index < 0 else VehicleLiveries.rival(index), _track)
	_apply_weather()

func set_scenery(index: int) -> void:
	for node: Node in [_trackside, _track, _terrain]:
		if node:
			node.free()
	_trackside = null
	_track = null
	_terrain = null
	_studio.visible = index == 0
	if index > 0:
		_terrain = TerrainBuilder3D.new()
		_terrain.world_size = 760.0
		_terrain.resolution = 160
		add_child(_terrain)
		# En el circuito corto el terreno supera la calzada hasta 0,44 m (ART-03).
		_terrain.position.y = -0.5 if SCENE_LAYOUTS[index] == "default" else 0.0
		_track = TrackSpline.new()
		_track.auto_build_layout = SCENE_LAYOUTS[index]
		TrackVisuals3D.attach(_track)
		add_child(_track)
		_trackside = TracksideBuilder3D.new()
		_trackside.track = _track
		_trackside.vehicle_state = state
		add_child(_trackside)
		_trackside.rebuild()
	set_track_position(_track_ratio)
	set_livery(_livery)

func set_track_position(ratio: float) -> void:
	_track_ratio = ratio
	if _track:
		_turntable.global_transform = _track.get_world_transform_at_ratio(ratio)
	else:
		_turntable.global_transform = Transform3D.IDENTITY

func set_simulated_speed(kmh: float) -> void:
	state.speed_kmh = absf(kmh)
	state.longitudinal_speed = kmh / 3.6
	state.wheel_angular_speed = state.longitudinal_speed / 0.31

func measure_performance() -> void:
	_frame_times.clear()
	_draw_calls = 0.0
	_measure_left = MEASURE_SECONDS

func _apply_weather() -> void:
	var shared := weather.state
	_lighting.apply(shared)
	_weather_effects.apply(shared)
	if _track:
		_track.set_surface_wetness(shared.surface_wetness)
	if _trackside:
		_trackside.set_light_factor(maxf(shared.night_factor(), shared.rain_intensity * 0.34))
	for material in _samples:
		material.set_shader_parameter("wetness", shared.surface_wetness)
	if presenter:
		presenter.set_environment_visuals(shared.rain_intensity, shared.night_factor())

func _build_studio() -> void:
	_studio = Node3D.new()
	_studio.name = "Studio"
	add_child(_studio)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(60.0, 60.0)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#6d7276")
	floor_material.roughness = 0.75
	floor_mesh.material = floor_material
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.position.y = -0.01
	_studio.add_child(ground)

	# Muestras de los materiales de producción, ordenadas alrededor del vehículo.
	var samples := {
		"Asfalto": WorldMaterials3D.road_material(),
		"Piano": WorldMaterials3D.curb_material(),
		"Escapatoria": WorldMaterials3D.runoff_material(),
		"Hierba": WorldMaterials3D.grass_material()
	}
	var index := 0
	for title: String in samples:
		var material: ShaderMaterial = samples[title]
		_samples.append(material)
		var plane := PlaneMesh.new()
		plane.size = Vector2(3.4, 3.4)
		plane.material = material
		var sample := MeshInstance3D.new()
		sample.name = title
		sample.mesh = plane
		sample.position = Vector3(-5.7 + float(index) * 3.8, 0.01, 5.2)
		_studio.add_child(sample)
		var label := Label3D.new()
		label.text = title
		label.font_size = 40
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = sample.position + Vector3(0.0, 0.35, 1.9)
		_studio.add_child(label)
		index += 1

func _build_panels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var scene_panel := DevPanel.new("Art Studio")
	layer.add_child(scene_panel)
	scene_panel.dock(false)
	scene_panel.add_heading("Escenario")
	scene_panel.add_options(SCENES, 0, set_scenery)
	scene_panel.add_slider("Punto de la pista", 0.0, 1.0, _track_ratio, set_track_position)
	scene_panel.add_check("Girar vehículo", false, func(on: bool) -> void: _rotate = on)
	scene_panel.add_heading("Librea")
	scene_panel.add_options(["Jugador", "Rival 1", "Rival 2", "Rival 3", "Rival 4", "Rival 5"], 0,
		func(index: int) -> void: set_livery(index - 1))
	scene_panel.add_heading("Hora y clima")
	scene_panel.add_options(["Día", "Hora dorada", "Noche"], 0,
		func(index: int) -> void: weather.set_time_of_day(WeatherState.TIME_PRESETS[index]))
	scene_panel.add_slider("Lluvia", 0.0, 1.0, 0.0, func(value: float) -> void: weather.set_rain_intensity(value))
	scene_panel.add_buttons({"Relámpago": func() -> void: _weather_effects.trigger_lightning()})
	scene_panel.add_heading("Rendimiento")
	_performance = scene_panel.add_text()
	scene_panel.add_buttons({"Medir 5 s": measure_performance})

	var car_panel := DevPanel.new("Estado simulado")
	layer.add_child(car_panel)
	car_panel.dock(true)
	car_panel.add_heading("Motor")
	car_panel.add_slider("RPM", state.idle_rpm, state.redline_rpm, state.idle_rpm, func(value: float) -> void: state.engine_rpm = value)
	car_panel.add_slider("Marcha", -1, 5, 1, func(value: float) -> void: state.current_gear = int(value), 1.0)
	car_panel.add_slider("Acelerador", 0.0, 1.0, 0.0, func(value: float) -> void: state.throttle_input = value)
	car_panel.add_check("Cambiando de marcha", false, func(on: bool) -> void: state.is_shifting = on)
	car_panel.add_heading("Movimiento")
	car_panel.add_slider("Velocidad km/h", -40.0, 200.0, 0.0, set_simulated_speed)
	car_panel.add_slider("Dirección °", -29.0, 29.0, 0.0, func(value: float) -> void: state.steering_angle_deg = value)
	car_panel.add_slider("Freno", 0.0, 1.0, 0.0, func(value: float) -> void: state.brake_input = value)
	car_panel.add_slider("Derrape", 0.0, 1.0, 0.0, func(value: float) -> void: state.drift_intensity = value)
	car_panel.add_slider("G lateral", -1.5, 1.5, 0.0, func(value: float) -> void: state.lateral_accel_g = value)
	car_panel.add_slider("G longitudinal", -1.5, 1.5, 0.0, func(value: float) -> void: state.longitudinal_accel_g = value)
	car_panel.add_check("Fuera de pista", false, func(on: bool) -> void: state.is_offroad = on)
	car_panel.add_check("Servicio en boxes", false, func(on: bool) -> void: state.pit_servicing = on)
	car_panel.add_heading("Impactos")
	car_panel.add_buttons({
		"Leve": func() -> void: state.impact_registered.emit(4.0, 4600.0),
		"Fuerte": func() -> void: state.impact_registered.emit(22.0, 25000.0)
	})
	car_panel.add_heading("Sonido")
	car_panel.add_check("Silenciar", false, func(on: bool) -> void: AudioServer.set_bus_mute(0, on))

func _update_performance(delta: float) -> void:
	if _measure_left > 0.0:
		_measure_left -= delta
		_frame_times.append(delta * 1000.0)
		_draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		if _measure_left <= 0.0:
			_finish_measure()
	if Engine.get_process_frames() % 15 != 0:
		return
	_performance.text = "%d FPS · %d llamadas de dibujo\n%.2f M primitivas · %.0f MB de vídeo\n%s" % [
		Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1.0e6,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"Midiendo…" if _measure_left > 0.0 else _measure_text()
	]

func _finish_measure() -> void:
	var sorted := _frame_times.duplicate()
	sorted.sort()
	var total := 0.0
	for value in sorted:
		total += value
	last_measure = {
		"frames": sorted.size(),
		"average_ms": total / float(sorted.size()),
		"worst_1_percent_ms": sorted[int(float(sorted.size() - 1) * 0.99)],
		"draw_calls": _draw_calls / float(sorted.size()),
		"gpu": RenderingServer.get_video_adapter_name(),
		"size": get_viewport().get_visible_rect().size
	}
	print("HGE_ART_STUDIO_PERFORMANCE ", last_measure)

func _measure_text() -> String:
	if last_measure.is_empty():
		return "Sin medida guardada"
	return "Medida: %.2f ms de media, %.2f ms en el 1 %% peor" % [last_measure.average_ms, last_measure.worst_1_percent_ms]
