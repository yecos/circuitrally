class_name RallyProfileGraph
extends Control
## Perfil topográfico de una ruta de rally: altitud frente a distancia, coloreada por
## pendiente, con los sectores y un marcador. Al pulsar emite la distancia.

signal distance_picked(distance: float)

const STEP := 10

var data: RallyRouteData
var marker_distance := -1.0
var _d := PackedFloat32Array()
var _h := PackedFloat32Array()
var _g := PackedFloat32Array()
var _lo := 0.0
var _hi := 1.0

func set_route_data(route_data: RallyRouteData) -> void:
	data = route_data
	_d.clear(); _h.clear(); _g.clear()
	_lo = INF
	_hi = -INF
	for i in range(0, data.sample_count(), STEP):
		_d.append(data.distances[i])
		_h.append(data.positions[i].y)
		_g.append(data.grades[i])
		_lo = minf(_lo, data.positions[i].y)
		_hi = maxf(_hi, data.positions[i].y)
	_lo -= 20.0
	_hi += 20.0
	queue_redraw()

func set_marker(distance: float) -> void:
	marker_distance = distance
	queue_redraw()

## Color de una pendiente (fracción): verde suave, amarillo, naranja y rojo > 10 %.
static func grade_color(grade: float) -> Color:
	var g := absf(grade)
	if g > 0.10:
		return Color("#ff5c5c")
	if g > 0.07:
		return Color("#ff9f43")
	if g > 0.04:
		return Color("#f2c14e")
	return Color("#7bc96f")

func _x(distance: float) -> float:
	return 8.0 + distance / maxf(1.0, data.total_length()) * (size.x - 16.0)

func _y(height: float) -> float:
	return size.y - 18.0 - (height - _lo) / maxf(1.0, _hi - _lo) * (size.y - 34.0)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.08, 0.85))
	if _d.size() < 2:
		return
	var font := get_theme_default_font()
	for s in data.sectors:
		var x := _x(float(s.start))
		draw_line(Vector2(x, 4.0), Vector2(x, size.y - 16.0), Color(1, 1, 1, 0.18), 1.0)
		draw_string(font, Vector2(x + 3.0, 14.0), "S%d" % int(s.id), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.7))
	var floor_y := size.y - 18.0
	for i in range(_d.size() - 1):
		var a := Vector2(_x(_d[i]), _y(_h[i]))
		var b := Vector2(_x(_d[i + 1]), _y(_h[i + 1]))
		var color := grade_color(_g[i])
		draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, floor_y), Vector2(a.x, floor_y)]), Color(color, 0.25))
		draw_line(a, b, color, 2.0)
	draw_string(font, Vector2(8.0, size.y - 4.0), "%d m" % int(_lo + 20.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6))
	draw_string(font, Vector2(size.x - 70.0, size.y - 4.0), "%.1f km" % (data.total_length() / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6))
	if marker_distance >= 0.0:
		var x := _x(marker_distance)
		draw_line(Vector2(x, 4.0), Vector2(x, floor_y), Color("#ff3df0"), 2.0)

func _gui_input(event: InputEvent) -> void:
	if data == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var d := clampf((event.position.x - 8.0) / maxf(1.0, size.x - 16.0), 0.0, 1.0) * data.total_length()
		distance_picked.emit(d)
		accept_event()
