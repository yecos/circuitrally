class_name RaceHUD
extends CanvasLayer
## Información de carrera en pantalla. Solo lee RaceState y VehicleState.
## Diseño: studio/gdd/19-interfaz.md (referentes 01bff0, 5ed7fa y 6467aa de la Galería).
## Cada bloque se ancla a su esquina para que funcione en pantallas anchas.

const WHITE := Color("#f5f4ef")
const MUTED := Color(0.96, 0.96, 0.94, 0.72)
const RED := Color("#e83d48")
const BLUE := Color("#2f7fff")
const YELLOW := Color("#f0c541")
const GREEN := Color("#3fe08a")
const PANEL_BG := Color(0.035, 0.05, 0.065, 0.70)
const CONTROLS_VISIBLE_SECONDS := 8.0

var race: RaceState
var vehicle: VehicleState
## Opcionales. Si faltan, el minimapa y el total de participantes no se muestran.
var track: TrackSpline
var follow: Node3D
var rival_markers: Array[Node3D] = []
var field_size: int = 0
## Modo tramo (punto a punto). Con stage_title, el HUD muestra kilómetros y el nombre del sector.
var stage_title: String = ""
var stage_length_m: float = 0.0
var stage_distance_m: float = 0.0
var stage_sector_name: String = ""
var stage_sector_index: int = 1
## Posición de las marcas de sector en la barra de progreso (0..1).
var split_fractions: Array[float] = [1.0 / 3.0, 2.0 / 3.0]
var controls_text: String = "W/S CONDUCIR  ·  A/D GIRAR  ·  ESPACIO FRENO  ·  SHIFT TURBO  ·  E BOXES  ·  R REPETICIÓN  ·  T HORA  ·  Y LLUVIA"

var _font: SystemFont
var _font_italic: SystemFont

var _position_label: Label
var _field_label: Label
var _lap_label: Label
var _timing_label: Label
var _sector_label: Label
var _sector_delta_label: Label
var _best_label: Label
var _best_caption: Label
var _progress_fill: ColorRect
var _progress_dot: Panel
var _status_label: Label
var _flag_label: Label
var _start_panel: Panel
var _start_light_nodes: Array[Panel] = []
var _tachometer: HUDTachometer
var _gear_label: Label
var _speed_label: Label
var _drift_panel: Panel
var _drift_label: Label
var _slip_label: Label
var _controls_panel: Panel
var _car_status: HUDCarStatus
var _fuel_label: Label
var _damage_label: Label
var _heat_label: Label
var _minimap: HUDMinimap

var _race_clock: float = 0.0
var _drift_score: float = 0.0
var _drift_alpha: float = 0.0
var _previous_sector_time: float = 0.0

func _ready() -> void:
	_build_fonts()
	_build_hud()

func _process(delta: float) -> void:
	if race == null or vehicle == null:
		return
	_update_hud(delta)

# --- Construcción -----------------------------------------------------------

func _build_fonts() -> void:
	# Fuentes del sistema (sin archivos externos); si no existe ninguna, Godot usa la suya.
	var names := PackedStringArray(["Saira Condensed", "Barlow Condensed", "Roboto Condensed", "Arial Narrow", "DejaVu Sans Condensed", "sans-serif"])
	_font = SystemFont.new()
	_font.font_names = names
	_font.font_weight = 700
	_font_italic = SystemFont.new()
	_font_italic.font_names = names
	_font_italic.font_weight = 800
	_font_italic.font_italic = true

func _build_hud() -> void:
	layer = 20

	# Arriba a la izquierda: posición y vuelta.
	var race_panel := _make_panel("RaceInfoPanel", Vector2(0, 0), Vector2(20, 18), Vector2(230, 128))
	_make_label_in(race_panel, "POSICIÓN", 15, Vector2(16, 8), Vector2(200, 20), MUTED)
	_position_label = _make_label_in(race_panel, "1", 66, Vector2(14, 16), Vector2(90, 80), WHITE, true)
	_field_label = _make_label_in(race_panel, "/6", 30, Vector2(54, 50), Vector2(80, 40), MUTED, true)
	_lap_label = _make_label_in(race_panel, "VUELTA 1/3", 20, Vector2(16, 94), Vector2(200, 26), WHITE)

	# Arriba al centro: progreso de la vuelta, semáforo y avisos.
	var progress := Control.new()
	progress.name = "ProgressPanel"
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(progress, Vector2(0.5, 0), Vector2(-240, 24), Vector2(480, 40))
	add_child(progress)
	var track_bar := ColorRect.new()
	track_bar.color = Color(1, 1, 1, 0.26)
	track_bar.position = Vector2(0, 8)
	track_bar.size = Vector2(480, 8)
	track_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(track_bar)
	_progress_fill = ColorRect.new()
	_progress_fill.color = WHITE
	_progress_fill.position = Vector2(0, 8)
	_progress_fill.size = Vector2(0, 8)
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(_progress_fill)
	for fraction in split_fractions:
		var split := ColorRect.new()
		split.color = YELLOW
		split.position = Vector2(480.0 * fraction - 1.5, 2)
		split.size = Vector2(3, 20)
		split.mouse_filter = Control.MOUSE_FILTER_IGNORE
		progress.add_child(split)
	_progress_dot = _make_round(Vector2(22, 22), RED, WHITE, 3)
	_progress_dot.position = Vector2(-11, 1)
	progress.add_child(_progress_dot)

	_flag_label = _make_label_in(self, "AMARILLA", 15, Vector2.ZERO, Vector2.ZERO, YELLOW)
	_flag_label.name = "RaceFlagLabel"
	_flag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_flag_label, Vector2(0.5, 0), Vector2(-160, 50), Vector2(320, 22))

	_start_panel = _make_panel("StartSequencePanel", Vector2(0.5, 0), Vector2(-147, 80), Vector2(294, 72))
	for i in range(5):
		var light := _make_round(Vector2(38, 38), Color("#301216"), Color(1, 1, 1, 0.18), 2)
		light.name = "StartHUDLight%d" % i
		light.position = Vector2(20.0 + float(i) * 52.0, 17.0)
		_start_panel.add_child(light)
		_start_light_nodes.append(light)

	_status_label = _make_label_in(self, "", 44, Vector2.ZERO, Vector2.ZERO, WHITE, true)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(_status_label, Vector2(0.5, 0), Vector2(-320, 160), Vector2(640, 56))

	# Arriba a la derecha: tiempos.
	var timing := _make_panel("TimingPanel", Vector2(1, 0), Vector2(-270, 18), Vector2(250, 128))
	_timing_label = _make_label_in(timing, "0:00.000", 44, Vector2(16, 4), Vector2(220, 52), WHITE, true)
	_sector_label = _make_label_in(timing, "SECTOR 1", 18, Vector2(16, 62), Vector2(120, 24), WHITE)
	_sector_delta_label = _make_label_in(timing, "", 18, Vector2(110, 62), Vector2(124, 24), GREEN)
	_sector_delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_best_caption = _make_label_in(timing, "MEJOR VUELTA", 18, Vector2(16, 92), Vector2(130, 24), MUTED)
	_best_label = _make_label_in(timing, "--:--.---", 18, Vector2(110, 92), Vector2(124, 24), WHITE)
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# Abajo a la izquierda: minimapa.
	_minimap = HUDMinimap.new()
	_minimap.name = "Minimap"
	_minimap.hud = self
	_anchor(_minimap, Vector2(0, 1), Vector2(22, -212), Vector2(190, 190))
	add_child(_minimap)

	# Abajo a la derecha: tacómetro y estado del coche.
	var vehicle_panel := Control.new()
	vehicle_panel.name = "VehicleInfoPanel"
	vehicle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(vehicle_panel, Vector2(1, 1), Vector2(-430, -296), Vector2(420, 290))
	add_child(vehicle_panel)

	_tachometer = HUDTachometer.new()
	_tachometer.name = "RPMBar"
	_tachometer.hud = self
	_tachometer.position = Vector2(140, 10)
	_tachometer.size = Vector2(280, 280)
	vehicle_panel.add_child(_tachometer)
	_gear_label = _make_label_in(_tachometer, "1", 80, Vector2(0, 86), Vector2(280, 90), WHITE, true)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label = _make_label_in(_tachometer, "000", 44, Vector2(0, 170), Vector2(280, 50), WHITE, true)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var unit := _make_label_in(_tachometer, "KM/H", 15, Vector2(0, 216), Vector2(280, 20), MUTED)
	unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Silueta de daño por piezas (vista desde arriba, el morro hacia arriba).
	var status_panel := _make_panel("CarStatusPanel", Vector2.ZERO, Vector2(14, 6), Vector2(116, 236))
	remove_child(status_panel)
	vehicle_panel.add_child(status_panel)
	_car_status = HUDCarStatus.new()
	_car_status.name = "CarDamageSilhouette"
	_car_status.hud = self
	_car_status.position = Vector2(16, 8)
	_car_status.size = Vector2(84, 150)
	status_panel.add_child(_car_status)
	_make_label_in(status_panel, "TEMP", 16, Vector2(12, 160), Vector2(50, 22), MUTED)
	_heat_label = _make_label_in(status_panel, "OK", 16, Vector2(50, 160), Vector2(54, 22), WHITE)
	_heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_make_label_in(status_panel, "GAS", 16, Vector2(12, 184), Vector2(50, 22), MUTED)
	_fuel_label = _make_label_in(status_panel, "100%", 16, Vector2(50, 184), Vector2(54, 22), WHITE)
	_fuel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_make_label_in(status_panel, "DAÑO", 16, Vector2(12, 208), Vector2(50, 22), MUTED)
	_damage_label = _make_label_in(status_panel, "0%", 16, Vector2(50, 208), Vector2(54, 22), WHITE)
	_damage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# Centro: contador de derrape, solo al derrapar.
	_drift_panel = Panel.new()
	_drift_panel.name = "DriftPanel"
	_drift_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drift_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_anchor(_drift_panel, Vector2(0.5, 0.5), Vector2(-160, 20), Vector2(320, 80))
	add_child(_drift_panel)
	_drift_label = _make_label_in(_drift_panel, "DERRAPE ×1.0", 40, Vector2(0, 0), Vector2(320, 48), YELLOW, true)
	_drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slip_label = _make_label_in(_drift_panel, "", 19, Vector2(0, 46), Vector2(320, 26), WHITE)
	_slip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drift_panel.modulate.a = 0.0

	# Abajo al centro: ayuda de controles, solo al empezar.
	_controls_panel = _make_panel("ControlsPanel", Vector2(0.5, 1), Vector2(-370, -48), Vector2(740, 32))
	var controls := _make_label_in(_controls_panel, controls_text, 14, Vector2(0, 4), Vector2(740, 24), WHITE)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_update_start_light_hud()

# --- Actualización ------------------------------------------------------------

func _update_hud(delta: float) -> void:
	var pre_race := race.phase in ["formation", "grid", "lights"]
	if race.phase == "race":
		_race_clock += delta

	_start_panel.visible = pre_race
	_update_start_light_hud()

	_position_label.text = str(race.position)
	_field_label.text = "/%d" % field_size if field_size > 0 else ""
	_lap_label.text = "VUELTA %d/%d · S%d" % [mini(race.lap + 1, race.total_laps), race.total_laps, race.sector]

	_timing_label.text = _format_time(race.current_lap_time)
	_sector_label.text = "SECTOR %d" % race.sector
	if race.last_sector_time > 0.0 and _previous_sector_time > 0.0 and not is_equal_approx(race.last_sector_time, _previous_sector_time):
		var diff := race.last_sector_time - _previous_sector_time
		_sector_delta_label.text = "%s%.3f" % ["−" if diff < 0.0 else "+", absf(diff)]
		_sector_delta_label.add_theme_color_override("font_color", GREEN if diff < 0.0 else Color("#ff6b74"))
	elif race.last_sector_time > 0.0:
		_sector_delta_label.text = "%.3f" % race.last_sector_time
		_sector_delta_label.add_theme_color_override("font_color", WHITE)
	if race.last_sector_time > 0.0 and not is_equal_approx(race.last_sector_time, _previous_sector_time):
		_previous_sector_time = race.last_sector_time
	_best_label.text = _format_time(race.best_lap_time) if race.best_lap_time > 0.0 else "--:--.---"

	var lap_ratio := _lap_ratio()
	_progress_fill.size.x = 480.0 * lap_ratio
	_progress_dot.position.x = 480.0 * lap_ratio - 11.0

	_gear_label.text = vehicle.gear_display()
	_gear_label.add_theme_color_override("font_color", RED if vehicle.engine_rpm > vehicle.redline_rpm * 0.96 else WHITE)
	_speed_label.text = "%03d" % int(vehicle.speed_kmh)
	_tachometer.queue_redraw()
	_minimap.queue_redraw()
	_car_status.queue_redraw()

	_fuel_label.text = "%d%%" % int(vehicle.fuel_ratio * 100.0)
	_damage_label.text = "%d%%" % int(vehicle.damage * 100.0)
	_damage_label.add_theme_color_override("font_color", HUDCarStatus.health_color(1.0 - vehicle.damage * 1.6))
	if vehicle.engine_heat > 0.95:
		_heat_label.text = "MÁX"
	elif vehicle.engine_heat > 0.65:
		_heat_label.text = "ALTA"
	else:
		_heat_label.text = "OK"
	_heat_label.add_theme_color_override("font_color", HUDCarStatus.health_color(1.0 - vehicle.engine_heat))

	# Derrape: suma puntos mientras dura y se desvanece al terminar.
	var drifting := vehicle.drift_intensity > 0.18 and vehicle.speed_kmh > 35.0
	if drifting:
		_drift_score += vehicle.speed_kmh * vehicle.drift_intensity * delta * 10.0
	elif _drift_alpha < 0.05:
		_drift_score = 0.0
	_drift_alpha = move_toward(_drift_alpha, 1.0 if drifting else 0.0, delta * (6.0 if drifting else 1.6))
	_drift_panel.modulate.a = _drift_alpha
	_drift_label.text = "DERRAPE ×%.1f" % (1.0 + minf(3.0, _drift_score / 1500.0))
	_slip_label.text = "+%d PUNTOS" % int(_drift_score)

	# Ayuda de controles: antes de la salida y los primeros segundos.
	var show_controls := pre_race or _race_clock < CONTROLS_VISIBLE_SECONDS
	_controls_panel.modulate.a = move_toward(_controls_panel.modulate.a, 1.0 if show_controls else 0.0, delta * 1.5)

	match race.phase:
		"formation":
			_status_label.text = "VUELTA DE FORMACIÓN"
		"grid":
			_status_label.text = "PARRILLA · ESPERA"
		"lights":
			_status_label.text = ""
		"finished":
			_status_label.text = "META · %d.º" % race.position
		_:
			if vehicle.pit_servicing:
				_status_label.text = "EN BOXES"
			elif vehicle.in_pit_lane and vehicle.speed_kmh < 18.0:
				_status_label.text = "MANTÉN E PARA BOXES"
			elif vehicle.is_offroad:
				_status_label.text = "FUERA DE PISTA"
			else:
				_status_label.text = ""

	if stage_title != "":
		_lap_label.text = "%.1f / %.1f KM" % [stage_distance_m / 1000.0, stage_length_m / 1000.0]
		_sector_label.text = "SECTOR %d/%d" % [stage_sector_index, split_fractions.size() + 1]
		_best_caption.text = "TRAMO"
		_best_label.text = stage_title
		_flag_label.text = stage_sector_name.to_upper()
		_flag_label.add_theme_color_override("font_color", WHITE)
		return
	_flag_label.text = _flag_name(race.flag)
	_flag_label.add_theme_color_override("font_color", _flag_color(race.flag))

func _update_start_light_hud() -> void:
	for i in range(_start_light_nodes.size()):
		var style := _start_light_nodes[i].get_theme_stylebox("panel") as StyleBoxFlat
		if style:
			style.bg_color = Color("#f13b48") if i < race.start_lights else Color("#301216")

func _lap_ratio() -> float:
	if track and follow and is_instance_valid(follow):
		return clampf(track.get_progress_ratio(follow.global_position), 0.0, 1.0)
	return clampf((float(race.sector) - 1.0) / 3.0, 0.0, 1.0)

# --- Ayudas -----------------------------------------------------------------

func _anchor(control: Control, anchor: Vector2, offset: Vector2, size_value: Vector2) -> void:
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = offset.x
	control.offset_top = offset.y
	control.offset_right = offset.x + size_value.x
	control.offset_bottom = offset.y + size_value.y

func _panel_style(radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0, 0, 0, 0.30)
	style.shadow_size = 6
	return style

func _make_panel(panel_name: String, anchor: Vector2, offset: Vector2, size_value: Vector2) -> Panel:
	var panel := Panel.new()
	panel.name = panel_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(9))
	_anchor(panel, anchor, offset, size_value)
	add_child(panel)
	return panel

func _make_round(size_value: Vector2, fill: Color, border: Color, border_width: int) -> Panel:
	var dot := Panel.new()
	dot.size = size_value
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(int(size_value.x * 0.5))
	dot.add_theme_stylebox_override("panel", style)
	return dot

func _make_label_in(parent: Node, text_value: String, font_size: int, position_value: Vector2, size_value: Vector2, color: Color, italic := false) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font_italic if italic else _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.position = position_value
	if size_value != Vector2.ZERO:
		label.size = size_value
	parent.add_child(label)
	return label

func _format_time(seconds: float) -> String:
	var minutes := int(seconds) / 60
	var remainder := fmod(seconds, 60.0)
	return "%d:%06.3f" % [minutes, remainder]

func _flag_name(state: String) -> String:
	match state:
		"green":
			return "VERDE"
		"yellow":
			return "AMARILLA"
		"red":
			return "ROJA"
		"checkered":
			return "A CUADROS"
	return state.to_upper()

func _flag_color(state: String) -> Color:
	match state:
		"green":
			return Color("#45e271")
		"yellow":
			return Color("#ffd84a")
		"red":
			return Color("#ff4252")
		"checkered":
			return Color.WHITE
	return Color.WHITE

# --- Elementos dibujados --------------------------------------------------------

## Esfera analógica: 0–9 ×1000 RPM, zona roja desde redline_rpm, luces de cambio.
class HUDTachometer extends Control:
	var hud: RaceHUD

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _value_angle(value: float) -> float:
		return deg_to_rad(135.0 + clampf(value / 9.0, 0.0, 1.0) * 270.0)

	func _draw() -> void:
		if hud == null or hud.vehicle == null:
			return
		var state := hud.vehicle
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		draw_circle(center, radius - 2.0, RaceHUD.PANEL_BG)
		var arc_radius := radius - 22.0
		var redline := state.redline_rpm / 1000.0
		draw_arc(center, arc_radius, _value_angle(0.0), _value_angle(9.0), 64, Color(1, 1, 1, 0.20), 10.0, true)
		draw_arc(center, arc_radius, _value_angle(redline), _value_angle(9.0), 24, RaceHUD.RED, 10.0, true)
		var rpm := state.engine_rpm / 1000.0
		var fill_color := RaceHUD.RED if rpm >= redline else RaceHUD.WHITE
		draw_arc(center, arc_radius, _value_angle(0.0), _value_angle(rpm), 64, fill_color, 10.0, true)

		var font := hud._font
		for i in range(19):
			var value := float(i) * 0.5
			var angle := _value_angle(value)
			var direction := Vector2(cos(angle), sin(angle))
			var major := i % 2 == 0
			var tick_color := RaceHUD.RED if value >= redline else RaceHUD.WHITE
			draw_line(center + direction * (arc_radius + 8.0), center + direction * (arc_radius - (14.0 if major else 6.0)), tick_color, 3.0 if major else 2.0, true)
			if major:
				var label_pos := center + direction * (arc_radius - 32.0)
				draw_string(font, label_pos + Vector2(-12, 8), str(int(value)), HORIZONTAL_ALIGNMENT_CENTER, 24, 22, RaceHUD.WHITE)

		var needle_angle := _value_angle(rpm)
		var needle_dir := Vector2(cos(needle_angle), sin(needle_angle))
		draw_line(center + needle_dir * 40.0, center + needle_dir * (arc_radius - 4.0), RaceHUD.RED, 5.0, true)

		# Luces de cambio: verde, verde, amarillo, rojo, rojo; parpadean en azul al corte.
		var colors := [RaceHUD.GREEN, RaceHUD.GREEN, RaceHUD.YELLOW, RaceHUD.RED, RaceHUD.RED]
		var ratio := state.engine_rpm / maxf(1.0, state.redline_rpm)
		var blink := ratio > 0.97 and int(Time.get_ticks_msec() / 70) % 2 == 0
		for i in range(5):
			var lit := ratio > 0.72 + float(i) * 0.055
			var color: Color = RaceHUD.BLUE if blink else (colors[i] if lit else Color(1, 1, 1, 0.16))
			draw_circle(center + Vector2((float(i) - 2.0) * 20.0, -58.0), 7.0, color)

		draw_string(font, center + Vector2(-60, radius - 16.0), "×1000 RPM", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, RaceHUD.MUTED)

## Silueta del coche vista desde arriba con cada pieza coloreada por su daño (verde intacta,
## amarilla tocada, roja rota). Ruedas: color del neumático; brazo y amortiguador: suspensión.
## Una pieza que acaba de recibir un golpe parpadea en blanco; una rota parpadea en rojo.
class HUDCarStatus extends Control:
	const PART := VehicleState.Part
	const OUTLINE := Color(0.02, 0.03, 0.04, 0.9)
	const RAIL := Color(0.96, 0.96, 0.94, 0.45)
	var hud: RaceHUD
	var _previous: PackedFloat32Array = PackedFloat32Array()
	var _flash: PackedFloat32Array = PackedFloat32Array()
	var _clock: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_previous.resize(VehicleState.PART_COUNT)
		_flash.resize(VehicleState.PART_COUNT)

	## Verde (salud 1) → amarillo (0,5) → rojo (0), sin saltos.
	static func health_color(health: float) -> Color:
		var h := clampf(health, 0.0, 1.0)
		if h >= 0.5:
			return RaceHUD.YELLOW.lerp(RaceHUD.GREEN, (h - 0.5) * 2.0)
		return RaceHUD.RED.lerp(RaceHUD.YELLOW, h * 2.0)

	func _process(delta: float) -> void:
		_clock += delta
		if hud == null or hud.vehicle == null:
			return
		var state := hud.vehicle
		for i in range(VehicleState.PART_COUNT):
			var value := state.part(i)
			if value > _previous[i] + 0.03:
				_flash[i] = 1.0
			if value < _previous[i] - 0.001 or value > _previous[i] + 0.03:
				_previous[i] = value
			_flash[i] = maxf(0.0, _flash[i] - delta * 2.5)

	func _part_color(index: int) -> Color:
		var damage := hud.vehicle.part(index)
		var color := health_color(1.0 - damage)
		if damage > 0.95:
			color.a = 0.55 + 0.45 * absf(sin(_clock * 6.0))
		return color.lerp(Color.WHITE, _flash[index])

	func _line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
		draw_line(a, b, OUTLINE, width + 2.5, true)
		draw_line(a, b, color, width, true)

	func _arc(center: Vector2, radius: float, from: float, to: float, color: Color, width: float) -> void:
		draw_arc(center, radius, from, to, 16, OUTLINE, width + 2.5, true)
		draw_arc(center, radius, from, to, 16, color, width, true)

	func _box(rect: Rect2, color: Color) -> void:
		draw_rect(rect.grow(1.2), OUTLINE)
		draw_rect(rect, color)

	func _draw() -> void:
		if hud == null or hud.vehicle == null:
			return
		var state := hud.vehicle
		var tire := health_color(state.tire_health)
		var gap := 0.09

		# Parachoques: dos mitades delante y dos detrás.
		_arc(Vector2(42, 36), 27.0, PI + gap, PI * 1.5 - gap, _part_color(PART.BUMPER_FL), 4.0)
		_arc(Vector2(42, 36), 27.0, PI * 1.5 + gap, TAU - gap, _part_color(PART.BUMPER_FR), 4.0)
		_arc(Vector2(42, 114), 27.0, PI * 0.5 + gap, PI - gap, _part_color(PART.BUMPER_RL), 4.0)
		_arc(Vector2(42, 114), 27.0, gap, PI * 0.5 - gap, _part_color(PART.BUMPER_RR), 4.0)

		# Costados con retrovisores.
		var side_l := _part_color(PART.SIDE_L)
		var side_r := _part_color(PART.SIDE_R)
		_line(Vector2(15, 60), Vector2(15, 90), side_l, 4.0)
		_line(Vector2(69, 60), Vector2(69, 90), side_r, 4.0)
		draw_colored_polygon(PackedVector2Array([Vector2(13, 62), Vector2(5, 66), Vector2(13, 68)]), side_l)
		draw_colored_polygon(PackedVector2Array([Vector2(71, 62), Vector2(79, 66), Vector2(71, 68)]), side_r)

		# Chasis: eje central y ejes delantero y trasero.
		_line(Vector2(42, 46), Vector2(42, 106), RAIL, 2.0)

		# Radiador (rejilla) y motor.
		var radiator := _part_color(PART.RADIATOR)
		_box(Rect2(29, 13, 26, 8), radiator)
		for x in range(32, 54, 4):
			draw_line(Vector2(x, 14), Vector2(x, 20), OUTLINE, 1.2)
		var engine := _part_color(PART.ENGINE)
		if state.engine_heat > 0.65:
			var glow := Color(1.0, 0.45, 0.1, 0.35 + 0.35 * absf(sin(_clock * 8.0)) * state.engine_heat)
			draw_rect(Rect2(28, 22, 28, 22), glow, false, 2.5)
		_box(Rect2(31, 26, 22, 15), engine)
		for x in [34, 40, 46]:
			draw_rect(Rect2(x, 23, 4, 3), engine)
		draw_line(Vector2(31, 33), Vector2(53, 33), OUTLINE, 1.0)

		# Caja de cambios con un engranaje.
		var gearbox := _part_color(PART.GEARBOX)
		_box(Rect2(34, 88, 16, 13), gearbox)
		draw_arc(Vector2(42, 94.5), 4.0, 0.0, TAU, 12, OUTLINE, 1.5, true)

		# Ruedas con su suspensión: brazo desde el chasis y amortiguador.
		var wheels := {
			PART.SUSPENSION_FL: [Vector2(4, 30), Vector2(42, 43), 1.0],
			PART.SUSPENSION_FR: [Vector2(68, 30), Vector2(42, 43), -1.0],
			PART.SUSPENSION_RL: [Vector2(4, 94), Vector2(42, 107), 1.0],
			PART.SUSPENSION_RR: [Vector2(68, 94), Vector2(42, 107), -1.0],
		}
		for index: int in wheels:
			var data: Array = wheels[index]
			var corner: Vector2 = data[0]
			var axle: Vector2 = data[1]
			var inward: float = data[2]
			var suspension := _part_color(index)
			var inner_x := corner.x + (12.0 if inward > 0.0 else 0.0)
			_line(Vector2(inner_x, axle.y), axle, suspension, 3.0)
			_box(Rect2(inner_x + inward * 3.0 - 1.5, axle.y - 7.0, 3.0, 14.0), suspension)
			# Neumático redondeado.
			var wheel_rect := Rect2(corner, Vector2(12, 26))
			draw_rect(wheel_rect.grow(1.5), OUTLINE)
			draw_rect(wheel_rect, tire)
			for y in range(int(corner.y) + 5, int(corner.y) + 24, 5):
				draw_line(Vector2(corner.x + 1, y), Vector2(corner.x + 11, y), Color(0, 0, 0, 0.25), 1.0)

## Minimapa del circuito con el jugador en rojo y los rivales en azul, norte arriba.
class HUDMinimap extends Control:
	var hud: RaceHUD
	var _points: PackedVector2Array = PackedVector2Array()
	var _origin: Vector2 = Vector2.ZERO
	var _scale: float = 1.0
	var _track_length: float = -1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _project(world: Vector3) -> Vector2:
		return size * 0.5 + (Vector2(world.x, world.z) - _origin) * _scale

	func _rebuild() -> void:
		_points = PackedVector2Array()
		var baked := hud.track.curve.get_baked_points()
		if baked.size() < 2:
			return
		var min_v := Vector2(INF, INF)
		var max_v := Vector2(-INF, -INF)
		for p in baked:
			min_v = min_v.min(Vector2(p.x, p.z))
			max_v = max_v.max(Vector2(p.x, p.z))
		_origin = (min_v + max_v) * 0.5
		_scale = (minf(size.x, size.y) - 46.0) / maxf(1.0, maxf(max_v.x - min_v.x, max_v.y - min_v.y))
		var step := maxi(1, baked.size() / 160)
		for i in range(0, baked.size(), step):
			_points.append(_project(baked[i]))
		_points.append(_project(baked[0]))
		_track_length = hud.track.get_length()

	func _draw() -> void:
		if hud == null or hud.track == null:
			return
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		draw_circle(center, radius, RaceHUD.PANEL_BG)
		draw_arc(center, radius - 1.5, 0.0, TAU, 64, Color(1, 1, 1, 0.75), 3.0, true)
		if not is_equal_approx(_track_length, hud.track.get_length()) or _points.is_empty():
			_rebuild()
		if _points.size() >= 2:
			draw_polyline(_points, Color(1, 1, 1, 0.55), 6.0, true)
		for rival in hud.rival_markers:
			if is_instance_valid(rival):
				draw_circle(_project(rival.global_position), 5.0, RaceHUD.BLUE)
		if hud.follow and is_instance_valid(hud.follow):
			var p := _project(hud.follow.global_position)
			draw_circle(p, 8.0, RaceHUD.WHITE)
			draw_circle(p, 5.5, RaceHUD.RED)
		draw_string(hud._font, Vector2(center.x - 8.0, 22.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 15, RaceHUD.MUTED)
