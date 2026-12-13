class_name RallyMinimap
extends Control
## Minimapa de una ruta de rally dibujado desde sus muestras reales (positions).
## Colorea los sectores, marca puentes, túneles y segmentos montados, y muestra un
## marcador. Al pulsar emite la distancia de la ruta más cercana al punto.

signal distance_picked(distance: float)

const SECTOR_COLORS: Array[Color] = [
	Color("#f2c14e"), Color("#7bc96f"), Color("#e07a5f"), Color("#9ad1d4"), Color("#c38fd6"), Color("#5fb3e0")]
const STEP := 8

var data: RallyRouteData
var active_segments: Array = []
var marker_position := Vector3.ZERO
var marker_heading := 0.0
var show_marker := false
var _points := PackedVector2Array()
var _sector := PackedByteArray()
var _flags := PackedInt32Array()
var _distances := PackedFloat64Array()
var _box := Rect2()

func set_route_data(route_data: RallyRouteData) -> void:
	data = route_data
	_points.clear(); _sector.clear(); _flags.clear(); _distances.clear()
	for i in range(0, data.sample_count(), STEP):
		var p := data.positions[i]
		_points.append(Vector2(p.x, p.z))
		_sector.append(data.sector_ids[i])
		_flags.append(data.flags[i])
		_distances.append(data.distances[i])
	var b := data.bounds()
	_box = Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
	queue_redraw()

func point_count() -> int:
	return _points.size()

func set_marker(world_position: Vector3, heading: float) -> void:
	marker_position = world_position
	marker_heading = heading
	show_marker = true
	queue_redraw()

func set_active_segments(segments: Array) -> void:
	if segments != active_segments:
		active_segments = segments.duplicate()
		queue_redraw()

## Escala que mete la ruta en el control con un margen, sin deformarla.
func _scale() -> float:
	var usable := size - Vector2.ONE * 16.0
	return minf(usable.x / maxf(1.0, _box.size.x), usable.y / maxf(1.0, _box.size.y))

func to_map(world: Vector2) -> Vector2:
	var s := _scale()
	var offset := (size - _box.size * s) * 0.5
	return offset + (world - _box.position) * s

func to_world(map: Vector2) -> Vector2:
	var s := _scale()
	var offset := (size - _box.size * s) * 0.5
	return (map - offset) / s + _box.position

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.08, 0.85))
	if _points.size() < 2:
		return
	var active := {}
	for s in active_segments:
		active[int(s)] = true
	for i in range(_points.size() - 1):
		var a := to_map(_points[i])
		var b := to_map(_points[i + 1])
		var color := SECTOR_COLORS[(int(_sector[i]) - 1) % SECTOR_COLORS.size()]
		var width := 2.0
		if _flags[i] & RallyRouteData.FLAG_TUNNEL:
			color = Color(0.45, 0.45, 0.45)
		elif _flags[i] & RallyRouteData.FLAG_BRIDGE:
			color = Color.WHITE
			width = 3.5
		if active.has(_segment_of(_distances[i])):
			draw_line(a, b, Color(1, 1, 1, 0.35), width + 5.0)
		draw_line(a, b, color, width)
	draw_circle(to_map(_points[0]), 4.0, Color("#3ddc84"))
	draw_circle(to_map(_points[_points.size() - 1]), 4.0, Color("#ff5c5c"))
	if show_marker:
		var m := to_map(Vector2(marker_position.x, marker_position.z))
		var dir := Vector2(sin(marker_heading), -cos(marker_heading))
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([m + dir * 9.0, m - dir * 5.0 + side * 5.0, m - dir * 5.0 - side * 5.0]), Color("#ff3df0"))

func _segment_of(distance: float) -> int:
	for s in data.segments:
		if distance <= float(s.end):
			return int(s.index)
	return data.segments.size() - 1

func _gui_input(event: InputEvent) -> void:
	if data == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var w := to_world(event.position)
		distance_picked.emit(data.closest_distance(Vector3(w.x, 0.0, w.y)))
		accept_event()
