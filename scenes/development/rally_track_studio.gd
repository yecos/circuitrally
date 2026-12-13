extends Node3D
## Rally Track Studio: inspección de una ruta de punto a punto (Valle Andino).
## Vuelo libre y vista cenital, teletransporte a cualquier km, sectores, segmentos
## montados, curvas, salidas, perfil, minimapa, iluminación y medición. Sin carrera
## ni física: no depende de gameplay/.
##
## Copiloto: las notas de rally se generan de la ruta y se anuncian a la velocidad elegida.
## Vuelo: botón derecho para mirar, WASD para moverse, Q/E para bajar y subir,
## Mayús para ir más rápido y la rueda para cambiar la velocidad. T: vista cenital
## (WASD desplaza, rueda acerca). Re Pág / Av Pág: 500 m adelante o atrás.

signal studio_ready

const MEASURE_SECONDS := 5.0
const OVERLAYS := ["Sectores", "Segmentos", "Curvas", "Salidas", "Notas"]

var route: RallyRoute
var world: RallyWorld3D
var streamer: RallyStreamer
var weather: WeatherController
var camera: Camera3D
var top_camera: Camera3D
## Punto que sigue el streaming: bajo la cámara.
var probe: Node3D
var minimap: RallyMinimap
var copilot: RallyCopilotHud
var voice: CopilotVoice
var pacenotes: Array[Pacenote] = []
## Velocidad con la que el copiloto calcula la antelación de sus avisos.
var copilot_speed := 30.0
var voice_enabled := true
var profile: RallyProfileGraph
var is_ready := false
var top_view := false
var current_distance := 0.0
var fly_speed := 40.0
var last_measure := {}
var load_ms := 0

var _lighting: LightingRig3D
var _overlays := {}
var _info: Label
var _perf: Label
var _km: SpinBox
var _top_check: CheckBox
var _yaw := 0.0
var _pitch := -0.25
var _look := false
var _since_info := 0.0
var _frame_times := PackedFloat32Array()
var _measure_left := 0.0

func _ready() -> void:
	var started := Time.get_ticks_msec()
	_lighting = LightingRig3D.new()
	add_child(_lighting)
	weather = WeatherController.new()
	add_child(weather)
	weather.state.changed.connect(_on_weather_changed)
	weather.set_time_of_day("day")
	_lighting.apply(weather.state)

	route = RallyRoute.new()
	route.name = "RallyRoute"
	add_child(route)
	pacenotes = RallyPacenotes.generate_default(route.data)
	world = RallyWorld3D.attach(route)
	world.build_base()

	probe = Node3D.new()
	probe.name = "StreamingProbe"
	add_child(probe)
	streamer = RallyStreamer.new()
	streamer.name = "RallyStreamer"
	add_child(streamer)
	streamer.setup(route)
	streamer.add_layer(RallyVisualLayer.create(world))
	streamer.focus.append(probe)

	camera = Camera3D.new()
	camera.name = "FlyCamera"
	camera.far = 9000.0
	camera.fov = 65.0
	add_child(camera)
	top_camera = Camera3D.new()
	top_camera.name = "TopCamera"
	top_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	top_camera.size = 900.0
	top_camera.far = 6000.0
	add_child(top_camera)
	camera.make_current()

	_build_overlays()
	_build_ui()
	teleport(5.0)
	load_ms = Time.get_ticks_msec() - started
	is_ready = true
	print("HGE_RALLY_TRACK_STUDIO_READY load_ms=", load_ms)
	studio_ready.emit()

func _on_weather_changed() -> void:
	_lighting.apply(weather.state)
	if top_view:
		_clear_top_fog()

# --- Acciones -------------------------------------------------------------------

## Lleva la cámara a una distancia de la ruta, detrás y por encima de la calzada,
## y carga sus segmentos antes de seguir.
func teleport(distance: float) -> void:
	current_distance = clampf(distance, 0.0, route.stage_length())
	var f := route.frame_at_distance(current_distance)
	var p: Vector3 = f.point
	var fwd: Vector3 = f.forward
	camera.global_position = p - fwd * 14.0 + Vector3.UP * 6.0
	camera.look_at(p + fwd * 30.0, Vector3.UP)
	_yaw = camera.rotation.y
	_pitch = camera.rotation.x
	top_camera.global_position = Vector3(p.x, p.y + 1500.0, p.z)
	top_camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	probe.global_position = p
	streamer.load_now()
	if _km:
		_km.set_value_no_signal(current_distance / 1000.0)
	_update_info()

func set_top_view(enabled: bool) -> void:
	top_view = enabled
	if _top_check:
		_top_check.set_pressed_no_signal(enabled)
	if enabled:
		_clear_top_fog()
		var p := probe.global_position
		top_camera.global_position = Vector3(p.x, p.y + 1500.0, p.z)
		top_camera.make_current()
	else:
		camera.make_current()

## La vista cenital mira desde 1,5 km: con la niebla del entorno no se ve el
## terreno. Usa una copia del entorno actual sin niebla.
func _clear_top_fog() -> void:
	var environment := get_world_3d().environment
	if environment == null:
		return
	var copy := environment.duplicate() as Environment
	copy.fog_enabled = false
	copy.volumetric_fog_enabled = false
	top_camera.environment = copy

func set_overlay(overlay_name: String, visible_now: bool) -> void:
	if _overlays.has(overlay_name):
		(_overlays[overlay_name] as Node3D).visible = visible_now

func overlay_count(overlay_name: String) -> int:
	return (_overlays[overlay_name] as Node3D).get_child_count() if _overlays.has(overlay_name) else 0

func info_text() -> String:
	return _info.text if _info else ""

func start_measure() -> void:
	_frame_times.clear()
	_measure_left = MEASURE_SECONDS

# --- Capas de ayuda -------------------------------------------------------------

func _build_overlays() -> void:
	var data := route.data
	for overlay_name: String in OVERLAYS:
		var node := Node3D.new()
		node.name = "Overlay" + overlay_name
		add_child(node)
		_overlays[overlay_name] = node
	for s in data.sectors:
		var color := RallyMinimap.SECTOR_COLORS[(int(s.id) - 1) % RallyMinimap.SECTOR_COLORS.size()]
		_marker(_overlays["Sectores"], float(s.start), 40.0, color,
			"S%d · %s\n%.2f km" % [int(s.id), s.name, float(s.start) / 1000.0], 3000.0)
	for s in data.segments:
		_marker(_overlays["Segmentos"], float(s.start), 14.0, Color(1, 1, 1, 0.8), "Segmento %d" % int(s.index), 900.0)
	for c in data.curves:
		if not bool(c.in_stage):
			continue
		var mid := (float(c.start) + float(c.end)) * 0.5
		var color := Color("#ff5c5c") if c.kind == "hairpin" else (Color("#ff9f43") if c.kind == "slow" else Color("#f2c14e"))
		var text := "%s %s · R%d · %d°" % [_kind_name(str(c.kind)), "der." if c.direction == "right" else "izq.", int(c.min_radius), int(c.angle_deg)]
		_label(_overlays["Curvas"], route.frame_at_distance(mid).point + Vector3.UP * 4.0, text, color, 500.0)
	for sp in data.spawn_points:
		_marker(_overlays["Salidas"], float(sp.distance), 6.0, Color("#3ddc84"), str(sp.label), 1200.0)
	for n in pacenotes:
		if n.merged:
			continue
		_label(_overlays["Notas"], route.frame_at_distance(n.distance).point + Vector3.UP * 7.0,
			n.text, RallyCopilotHud.note_color(n), 450.0)
	set_overlay("Segmentos", false)
	set_overlay("Salidas", false)
	set_overlay("Notas", false)

static func _kind_name(kind: String) -> String:
	match kind:
		"hairpin": return "Horquilla"
		"slow": return "Lenta"
		"medium": return "Media"
		_: return "Rápida"

func _marker(parent: Node3D, distance: float, height: float, color: Color, text: String, range_end: float) -> void:
	var p: Vector3 = route.frame_at_distance(distance).point
	var post := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.25
	mesh.bottom_radius = 0.25
	mesh.height = height
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	post.mesh = mesh
	post.position = p + Vector3.UP * height * 0.5
	post.visibility_range_end = range_end
	parent.add_child(post)
	_label(parent, p + Vector3.UP * (height + 2.0), text, color, range_end)

func _label(parent: Node3D, at: Vector3, text: String, color: Color, range_end: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.modulate = color
	label.outline_size = 8
	label.font_size = 40
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.visibility_range_end = range_end
	parent.add_child(label)

# --- Interfaz -------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "StudioUI"
	add_child(layer)
	var panel := DevPanel.new("Rally Track Studio", 340.0)
	layer.add_child(panel)
	panel.dock(false)
	panel.add_heading(route.data.display_name if route.data.display_name != "" else route.data.route_id)
	_info = panel.add_text()

	panel.add_heading("Ir a")
	var row := HBoxContainer.new()
	_km = SpinBox.new()
	_km.min_value = 0.0
	_km.max_value = route.stage_length() / 1000.0
	_km.step = 0.05
	_km.suffix = "km"
	_km.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_km.value_changed.connect(func(value: float) -> void: teleport(value * 1000.0))
	row.add_child(_km)
	panel.add_control(row)
	var jumps := {}
	for sp in route.data.spawn_points:
		if str(sp.label).begins_with("S") or sp.label == "Salida":
			var d := float(sp.distance)
			jumps[str(sp.label).get_slice(" ", 0)] = func() -> void: teleport(d)
	jumps["Meta"] = func() -> void: teleport(route.stage_length() - 30.0)
	panel.add_buttons(jumps)
	panel.add_buttons({
		"−500 m": func() -> void: teleport(current_distance - 500.0),
		"+500 m": func() -> void: teleport(current_distance + 500.0),
	})

	panel.add_heading("Vista")
	_top_check = panel.add_check("Cenital (T)", false, func(on: bool) -> void: set_top_view(on))
	for overlay_name: String in OVERLAYS:
		panel.add_check(overlay_name, (_overlays[overlay_name] as Node3D).visible,
			func(on: bool) -> void: set_overlay(overlay_name, on))
	var collisions := panel.add_text()
	collisions.text = "Colisiones: aún no hay (RALLY-04B, #43). Controles de paso: los define RALLY-06 (#45); hoy se marcan los cortes de sector."

	panel.add_heading("Copiloto")
	panel.add_text().text = "%d notas generadas desde la geometría. Se anuncian ~3 s antes a la velocidad elegida." % pacenotes.size()
	panel.add_slider("Velocidad (m/s)", 10.0, 70.0, copilot_speed, func(value: float) -> void: copilot_speed = value)
	panel.add_check("Voz y avisos", voice_enabled, func(on: bool) -> void: voice_enabled = on)

	panel.add_heading("Iluminación")
	var presets: Array = Array(WeatherState.TIME_PRESETS)
	panel.add_options(presets, presets.find("day"),
		func(index: int) -> void: weather.set_time_of_day(WeatherState.TIME_PRESETS[index]))
	panel.add_slider("Lluvia", 0.0, 1.0, 0.0, func(value: float) -> void: weather.set_rain_intensity(value))

	panel.add_heading("Rendimiento")
	_perf = panel.add_text()
	panel.add_buttons({"Medir %d s" % int(MEASURE_SECONDS): start_measure})

	voice = CopilotVoice.new()
	add_child(voice)
	copilot = RallyCopilotHud.new()
	copilot.name = "Copilot"
	copilot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	copilot.offset_left = -340.0
	copilot.offset_top = 345.0
	copilot.offset_right = -10.0
	copilot.offset_bottom = 345.0 + RallyCopilotHud.ROW * RallyCopilotHud.VISIBLE_AHEAD
	layer.add_child(copilot)
	copilot.set_notes(pacenotes)
	copilot.note_announced.connect(func(n: Pacenote) -> void:
		if voice_enabled:
			voice.say(n))
	minimap = RallyMinimap.new()
	minimap.name = "Minimap"
	minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -330.0
	minimap.offset_top = 10.0
	minimap.offset_right = -10.0
	minimap.offset_bottom = 330.0
	layer.add_child(minimap)
	minimap.set_route_data(route.data)
	minimap.distance_picked.connect(teleport)

	profile = RallyProfileGraph.new()
	profile.name = "Profile"
	profile.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	profile.offset_left = 360.0
	profile.offset_right = -10.0
	profile.offset_top = -150.0
	profile.offset_bottom = -10.0
	layer.add_child(profile)
	profile.set_route_data(route.data)
	profile.distance_picked.connect(teleport)

func _update_info() -> void:
	if _info == null:
		return
	var data := route.data
	var d := route.distance_at(probe.global_position, current_distance)
	current_distance = d
	var f := route.frame_at_distance(d)
	var sector := data.sector_at(d)
	var k := absf(float(f.curvature))
	var flags: Array[String] = []
	for flag_name: String in RallyRouteData.FLAG_NAMES:
		if int(f.flags) & int(RallyRouteData.FLAG_NAMES[flag_name]):
			flags.append(flag_name)
	var cam := get_viewport().get_camera_3d()
	var ground := route.terrain_height(cam.global_position)
	_info.text = "\n".join([
		"km %.3f de %.3f" % [d / 1000.0, route.stage_length() / 1000.0],
		"S%d %s (%s)" % [int(sector.get("id", 0)), sector.get("name", ""), sector.get("biome", "")],
		"Altitud %.0f m · pendiente %+.1f %%" % [data.altitude_at(d), float(f.grade) * 100.0],
		"Radio %s · peralte %.1f° · ancho %.1f m" % ["recta" if k < 0.001 else "%d m" % int(1.0 / k), float(f.bank_deg), float(f.width)],
		"Superficie %s%s" % [f.surface, (" · " + ", ".join(flags)) if not flags.is_empty() else ""],
		"Cámara a %.0f m sobre el terreno" % (cam.global_position.y - ground),
	])
	var fwd: Vector3 = f.forward
	minimap.set_marker(probe.global_position, atan2(fwd.x, -fwd.z))
	minimap.set_active_segments(streamer.built_segments(0))
	profile.set_marker(d)
	copilot.update_position(d, copilot_speed)
	var st := streamer.stats
	var lines := [
		"%d fps · %.1f ms" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second())],
		"Llamadas de dibujo %d · primitivas %d" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)],
		"Segmentos montados %s · en cola %d" % [str(streamer.built_segments(0)), streamer.pending_count()],
		"Montaje máx. %.2f ms · preparación máx. %.0f ms" % [int(st.max_commit_us) / 1000.0, float(st.prepare_ms_max)],
	]
	if _measure_left > 0.0:
		lines.append("Midiendo… %.1f s" % _measure_left)
	elif not last_measure.is_empty():
		lines.append("Medida: media %.2f ms · p99 %.2f ms · máx. %.2f ms" % [last_measure.avg_ms, last_measure.p99_ms, last_measure.max_ms])
	_perf.text = "\n".join(lines)

# --- Bucle y entrada ------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_ready:
		return
	_move(delta)
	if _measure_left > 0.0:
		_frame_times.append(delta * 1000.0)
		_measure_left -= delta
		if _measure_left <= 0.0:
			_finish_measure()
	_since_info += delta
	if _since_info >= 0.2:
		_since_info = 0.0
		_update_info()

func _move(delta: float) -> void:
	var input := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): input.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): input.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): input.x += 1.0
	if Input.is_physical_key_pressed(KEY_E): input.y += 1.0
	if Input.is_physical_key_pressed(KEY_Q): input.y -= 1.0
	var speed := fly_speed * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	if top_view:
		top_camera.global_position += Vector3(input.x, 0.0, input.z) * top_camera.size * 0.6 * delta
		var c := top_camera.global_position
		probe.global_position = Vector3(c.x, route.terrain_height(c), c.z)
	else:
		if input != Vector3.ZERO:
			camera.global_position += camera.global_basis * Vector3(input.x, 0.0, input.z) * speed * delta
			camera.global_position.y += input.y * speed * delta
		probe.global_position = camera.global_position

func _finish_measure() -> void:
	var sorted := _frame_times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in sorted:
		total += t
	var n := maxi(1, sorted.size())
	last_measure = {"frames": sorted.size(), "avg_ms": total / n,
		"p99_ms": sorted[mini(n - 1, int(n * 0.99))] if sorted.size() > 0 else 0.0,
		"max_ms": sorted[n - 1] if sorted.size() > 0 else 0.0, "km": current_distance / 1000.0}
	print("HGE_RALLY_TRACK_STUDIO_MEASURE ", last_measure)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_look = button.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _look and not top_view else Input.MOUSE_MODE_VISIBLE
		elif button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.25 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8
			if top_view:
				top_camera.size = clampf(top_camera.size / factor, 60.0, 12000.0)
			else:
				fly_speed = clampf(fly_speed * factor, 5.0, 1500.0)
	elif event is InputEventMouseMotion and _look and not top_view:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * 0.004
		_pitch = clampf(_pitch - motion.relative.y * 0.004, -1.5, 1.5)
		camera.rotation = Vector3(_pitch, _yaw, 0.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_T:
				set_top_view(not top_view)
			KEY_PAGEUP:
				teleport(current_distance + 500.0)
			KEY_PAGEDOWN:
				teleport(current_distance - 500.0)
