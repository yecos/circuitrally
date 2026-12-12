class_name RaceHUD
extends CanvasLayer
## Información de carrera en pantalla. Solo lee RaceState y VehicleState.

var race: RaceState
var vehicle: VehicleState

var _position_label: Label
var _lap_label: Label
var _speed_label: Label
var _gear_label: Label
var _rpm_label: Label
var _drift_label: Label
var _status_label: Label
var _timing_label: Label
var _resources_label: Label
var _rpm_bar: ProgressBar
var _flag_label: Label
var _start_panel: Panel
var _start_light_nodes: Array[ColorRect] = []

func _ready() -> void:
	_build_hud()
	_update_hud()

func _process(_delta: float) -> void:
	if visible:
		_update_hud()

func _build_hud() -> void:
	layer = 20

	var left_panel := _make_hud_panel(Vector2(18, 18), Vector2(286, 184), Color("#e83d48"))
	left_panel.name = "RaceInfoPanel"
	add_child(left_panel)
	var right_panel := _make_hud_panel(Vector2(1000, 18), Vector2(262, 210), Color("#2f7fff"))
	right_panel.name = "VehicleInfoPanel"
	add_child(right_panel)
	var drift_panel := _make_hud_panel(Vector2(18, 650), Vector2(220, 46), Color("#f0c541"))
	drift_panel.name = "DriftPanel"
	add_child(drift_panel)
	var controls_panel := _make_hud_panel(Vector2(265, 664), Vector2(750, 34), Color("#58636c"))
	controls_panel.name = "ControlsPanel"
	add_child(controls_panel)

	var start_panel := _make_hud_panel(Vector2(493, 78), Vector2(294, 76), Color("#e83d48"))
	start_panel.name = "StartSequencePanel"
	add_child(start_panel)
	_start_panel = start_panel
	for i in range(5):
		var light := ColorRect.new()
		light.name = "StartHUDLight%d" % i
		light.position = Vector2(24.0 + float(i) * 51.0, 20.0)
		light.size = Vector2(34.0, 34.0)
		light.color = Color("#301216")
		start_panel.add_child(light)
		_start_light_nodes.append(light)

	_flag_label = _make_label("YELLOW", 14)
	_flag_label.name = "RaceFlagLabel"
	_flag_label.position = Vector2(595, 158)
	_flag_label.size = Vector2(90, 24)
	_flag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_flag_label)

	_position_label = _make_label("1st", 44)
	_position_label.position = Vector2(34, 24)
	add_child(_position_label)

	_lap_label = _make_label("LAP 1/%d · S1" % race.total_laps, 18)
	_lap_label.position = Vector2(38, 78)
	add_child(_lap_label)

	_timing_label = _make_label("LAP 0:00.000\nBEST --:--.---\nSECTOR 0.000s", 14)
	_timing_label.position = Vector2(38, 108)
	add_child(_timing_label)

	_speed_label = _make_label("000 km/h", 30)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.position = Vector2(1018, 26)
	_speed_label.size = Vector2(214, 40)
	add_child(_speed_label)

	_gear_label = _make_label("1", 58)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.position = Vector2(1138, 64)
	_gear_label.size = Vector2(92, 70)
	add_child(_gear_label)

	_rpm_label = _make_label("1050 RPM", 13)
	_rpm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rpm_label.position = Vector2(1020, 132)
	_rpm_label.size = Vector2(210, 22)
	add_child(_rpm_label)

	_rpm_bar = _make_rpm_bar()
	_rpm_bar.name = "RPMBar"
	_rpm_bar.position = Vector2(1022, 158)
	_rpm_bar.size = Vector2(208, 10)
	add_child(_rpm_bar)

	_resources_label = _make_label("FUEL 100%   TIRES 100%   DMG 0%", 13)
	_resources_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_resources_label.position = Vector2(1018, 182)
	_resources_label.size = Vector2(214, 28)
	add_child(_resources_label)

	_drift_label = _make_label("SLIP 0.0°   DRIFT 0%", 14)
	_drift_label.position = Vector2(32, 661)
	_drift_label.size = Vector2(196, 24)
	add_child(_drift_label)

	var controls := _make_label("W/S DRIVE  ·  A/D STEER  ·  SPACE BRAKE / SHIFT BOOST  ·  E PIT  ·  R REPLAY  ·  T TIME  ·  Y RAIN", 12)
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.position = Vector2(279, 671)
	controls.size = Vector2(722, 20)
	add_child(controls)

	_status_label = _make_label("", 30)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.position = Vector2(440, 24)
	_status_label.size = Vector2(400, 44)
	add_child(_status_label)

	_update_start_light_hud()

func _make_label(text_value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#f5f4ef"))
	label.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.02, 0.82))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _make_hud_panel(position_value: Vector2, size_value: Vector2, accent: Color) -> Panel:
	var panel := Panel.new()
	panel.position = position_value
	panel.size = size_value
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.035, 0.045, 0.76)
	style.border_color = Color(0.62, 0.68, 0.72, 0.24)
	style.set_border_width_all(1)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	style.shadow_size = 8
	panel.add_theme_stylebox_override("panel", style)

	var accent_bar := ColorRect.new()
	accent_bar.color = accent
	accent_bar.position = Vector2(0, 0)
	accent_bar.size = Vector2(4, size_value.y)
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(accent_bar)
	return panel

func _make_rpm_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 7600.0
	bar.value = 1050.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.12, 0.14, 0.95)
	bg.corner_radius_top_left = 4
	bg.corner_radius_top_right = 4
	bg.corner_radius_bottom_left = 4
	bg.corner_radius_bottom_right = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#e83d48")
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_left = 4
	fill.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar

func _format_time(seconds: float) -> String:
	var minutes := int(seconds) / 60
	var remainder := fmod(seconds, 60.0)
	return "%d:%06.3f" % [minutes, remainder]

func _ordinal(value: int) -> String:
	var mod10 := value % 10
	var mod100 := value % 100

	if mod10 == 1 and mod100 != 11:
		return "%dst" % value
	if mod10 == 2 and mod100 != 12:
		return "%dnd" % value
	if mod10 == 3 and mod100 != 13:
		return "%drd" % value
	return "%dth" % value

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

func _update_hud() -> void:
	_start_panel.visible = race.phase in ["formation", "grid", "lights"]
	_update_start_light_hud()
	_position_label.text = _ordinal(race.position)
	_lap_label.text = "LAP %d/%d · S%d" % [min(race.lap + 1, race.total_laps), race.total_laps, race.sector]
	_speed_label.text = "%03d km/h" % int(vehicle.speed_kmh)
	_gear_label.text = vehicle.gear_display()
	_rpm_label.text = "%04d RPM%s" % [
		int(vehicle.engine_rpm),
		"  SHIFT" if vehicle.is_shifting else ""
	]
	if _rpm_bar:
		_rpm_bar.max_value = vehicle.redline_rpm
		_rpm_bar.value = vehicle.engine_rpm
	_drift_label.text = "SLIP %4.1f°   DRIFT %3d%%" % [
		absf(vehicle.vehicle_slip_angle_deg),
		int(vehicle.drift_intensity * 100.0)
	]

	var best_text := "--:--.---"
	if race.best_lap_time > 0.0:
		best_text = _format_time(race.best_lap_time)

	_timing_label.text = "LAP %s\nBEST %s\nSECTOR %.3fs" % [
		_format_time(race.current_lap_time),
		best_text,
		race.last_sector_time
	]

	_resources_label.text = "FUEL %3d%%   TIRES %3d%%   DMG %3d%%" % [
		int(vehicle.fuel_ratio * 100.0),
		int(vehicle.tire_health * 100.0),
		int(vehicle.damage * 100.0)
	]

	match race.phase:
		"formation":
			_status_label.text = "FORMATION LAP"
		"grid":
			_status_label.text = "GRID · HOLD"
		"lights":
			_status_label.text = "LIGHTS"
		"finished":
			_status_label.text = "FINISH · " + _ordinal(race.position)
		_:
			if vehicle.pit_servicing:
				_status_label.text = "PIT SERVICE"
			elif vehicle.in_pit_lane and vehicle.speed_kmh < 18.0:
				_status_label.text = "HOLD E FOR PIT"
			elif vehicle.is_offroad:
				_status_label.text = "OFF ROAD"
			else:
				_status_label.text = ""

	if _flag_label:
		_flag_label.text = race.flag.to_upper()
		_flag_label.modulate = _flag_color(race.flag)

func _update_start_light_hud() -> void:
	for i in range(_start_light_nodes.size()):
		var light := _start_light_nodes[i]
		light.color = Color("#f13b48") if i < race.start_lights else Color("#301216")
