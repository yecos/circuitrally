class_name RallyRoute
extends TrackSpline
## Ruta de rally abierta con la misma interfaz que TrackSpline.
##
## El coche, los rivales y la carrera ya consultan la pista a través de TrackSpline
## (altura de la calzada, progreso, transformaciones). RallyRoute responde a esas
## mismas llamadas con los datos de RallyRouteData, sin dar la vuelta al final:
## una ruta de punto a punto no une la meta con la salida.
##
## ratio 0 es la salida y 1 la meta. Los valores fuera de 0..1 se recortan; las
## muestras posteriores a la meta (zona de desaceleración) se alcanzan por
## distancia con sample_frame() y frame_at_distance().
##
## No crea mallas ni colisiones: esas fases (RALLY-04, RALLY-05) construyen por
## segmentos a partir de data.segments.

const DEFAULT_DESIGN := "res://core/track_data/rally/valle_andino.json"
## Arcén transitable a cada lado de la calzada, en metros.
const SHOULDER := 1.2
## Transición hasta el terreno provisional, en metros.
const TERRAIN_BLEND := 10.0

@export_file("*.json") var design_path: String = DEFAULT_DESIGN

var data: RallyRouteData
var design: Dictionary = {}
var build_errors: Array[String] = []

## Consultas recientes {position, distance}: dan continuidad a cada vehículo sin
## que el llamador tenga que guardar nada.
const RECENT_SIZE := 12
const RECENT_RADIUS := 6.0
var _recent: Array[Dictionary] = []

func _init() -> void:
	auto_build_layout = "rally"

func _ready() -> void:
	if data == null:
		reset_active_layout()

func reset_active_layout() -> void:
	load_route(design_path)

func load_route(path: String) -> bool:
	design_path = path
	design = RallyRouteBuilder.load_design(path)
	var builder := RallyRouteBuilder.new()
	data = builder.build(design)
	build_errors = builder.errors
	if data == null:
		push_error("RallyRoute: no se pudo construir %s: %s" % [path, build_errors])
		return false
	active_layout = data.route_id
	road_half_width = data.sectors[0].default_width * 0.5
	curb_width = SHOULDER
	runoff_width = 0.0
	terrain_blend_width = TERRAIN_BLEND
	_recent.clear()
	_build_curve()
	track_rebuilt.emit()
	return true

## Curve3D de apoyo (Path3D y comprobación independiente de la longitud).
func _build_curve() -> void:
	control_points.clear()
	bank_degrees.clear()
	curve = Curve3D.new()
	curve.bake_interval = 1.0
	var every := maxi(1, int(10.0 / data.sample_step))
	for i in range(0, data.sample_count(), every):
		curve.add_point(data.positions[i])
	var last := data.positions[data.sample_count() - 1]
	if curve.get_point_position(curve.point_count - 1) != last:
		curve.add_point(last)
	for i in range(curve.point_count):
		var before := curve.get_point_position(maxi(0, i - 1))
		var after := curve.get_point_position(mini(curve.point_count - 1, i + 1))
		var tangent := (after - before) / 6.0
		curve.set_point_in(i, -tangent)
		curve.set_point_out(i, tangent)
	if is_instance_valid(path_node):
		path_node.queue_free()
	path_node = Path3D.new()
	path_node.name = "RallyPath"
	path_node.curve = curve
	add_child(path_node)

# --- Distancias propias de una ruta abierta ------------------------------------

func stage_length() -> float:
	return data.finish_distance if data != null else 0.0

## Distancia recorrida del punto de calzada más cercano (0 en la salida).
func distance_at(world_position: Vector3, hint: float = -1.0) -> float:
	if data == null:
		return 0.0
	var slot := -1
	if hint < 0.0:
		var best := RECENT_RADIUS * RECENT_RADIUS
		for i in range(_recent.size()):
			var dist := (_recent[i].position as Vector3).distance_squared_to(world_position)
			if dist == 0.0:
				return float(_recent[i].distance)
			if dist < best:
				best = dist
				slot = i
		if slot >= 0:
			hint = float(_recent[slot].distance)
	var d := data.closest_distance(to_local(world_position), hint)
	var entry := {"position": world_position, "distance": d}
	if slot >= 0:
		_recent[slot] = entry
	else:
		_recent.push_front(entry)
		if _recent.size() > RECENT_SIZE:
			_recent.pop_back()
	return d

func frame_at_distance(distance: float) -> Dictionary:
	var f := data.sample_at(distance)
	f.point = to_global(f.point)
	f.forward = global_transform.basis * (f.forward as Vector3)
	f.right = global_transform.basis * (f.right as Vector3)
	f.normal = global_transform.basis * (f.normal as Vector3)
	return f

func transform_at_distance(distance: float) -> Transform3D:
	return global_transform * data.transform_at(distance)

func spawn_transform(distance: float, lift: float = 0.0) -> Transform3D:
	var t := transform_at_distance(distance)
	t.origin += t.basis.y * lift
	return t

func _lateral(world_position: Vector3, distance: float) -> float:
	return data.lateral_offset(to_local(world_position), distance)

## Altura de la calzada (con peralte) bajo una posición, en coordenadas locales.
func _road_height(local_position: Vector3, distance: float) -> float:
	var f := data.sample_at(distance)
	var lateral := data.lateral_offset(local_position, distance)
	var right: Vector3 = f.right
	var flat_len := Vector2(right.x, right.z).length()
	return (f.point as Vector3).y + (right.y / maxf(0.001, flat_len)) * lateral

## Terreno provisional hasta RALLY-03: superficie continua que interpola las
## alturas de los tramos de carretera cercanos. Determinista.
func provisional_terrain_height(world_position: Vector3, _distance: float = -1.0) -> float:
	var local := to_local(world_position)
	return to_global(Vector3(local.x, data.blended_road_height(local.x, local.z), local.z)).y

# --- Interfaz de TrackSpline ---------------------------------------------------

func rebuild() -> void:
	if data != null:
		_build_curve()
		track_rebuilt.emit()

func track_snapshot() -> Dictionary:
	return {
		"layout": active_layout,
		"point_count": data.sample_count() if data else 0,
		"length": snappedf(stage_length(), 0.1),
		"road_width": road_half_width * 2.0,
		"runoff_width": runoff_width,
		"pit_offset": 0.0,
		"points": [],
	}

## La ruta se edita sobre su diseño (RallyRouteEditor), no por puntos de control.
func set_control_point(_index: int, _x: float, _z: float, _bank: float) -> bool:
	last_validation_errors = ["rally_route_edit_design"]
	return false

func set_bank(_index: int, _bank: float) -> bool:
	last_validation_errors = ["rally_route_edit_design"]
	return false

func replace_control_points(_points: Array) -> bool:
	last_validation_errors = ["rally_route_edit_design"]
	return false

func track_analysis() -> Dictionary:
	var report := RallyRouteValidator.validate(data, design)
	return {"valid": report.valid, "errors": report.errors, "warnings": report.warnings, "stats": report.stats}

func get_length() -> float:
	return stage_length()

func get_progress_ratio(world_position: Vector3) -> float:
	return clampf(distance_at(world_position) / maxf(0.001, stage_length()), 0.0, 1.0)

func get_closest_world_point(world_position: Vector3) -> Vector3:
	return to_global(data.sample_at(distance_at(world_position)).point)

func get_surface_height(world_position: Vector3) -> float:
	var d := distance_at(world_position)
	var local := to_local(world_position)
	return to_global(Vector3(local.x, _road_height(local, d), local.z)).y

func get_bank_degrees_at_world(world_position: Vector3) -> float:
	return float(data.sample_at(distance_at(world_position)).bank_deg)

func is_on_track(world_position: Vector3, extra_margin: float = 0.0) -> bool:
	if data == null:
		return false
	var d := distance_at(world_position)
	var f := data.sample_at(d)
	var local := to_local(world_position)
	if absf(local.y - (f.point as Vector3).y) > 12.0:
		return false
	return absf(data.lateral_offset(local, d)) <= float(f.width) * 0.5 + extra_margin

func get_sector_index(world_position: Vector3) -> int:
	return int(data.sample_at(distance_at(world_position)).sector)

func is_in_pit_zone(_world_position: Vector3) -> bool:
	return false

func get_world_transform_at_ratio(ratio: float) -> Transform3D:
	return transform_at_distance(clampf(ratio, 0.0, 1.0) * stage_length())

func _bank_at_ratio(ratio: float) -> float:
	return float(data.sample_at(clampf(ratio, 0.0, 1.0) * stage_length()).bank_deg)

func signed_curvature_at_distance(distance: float) -> float:
	return float(data.sample_at(distance).curvature)

func curve_strength_at_distance(distance: float) -> float:
	return smoothstep(0.0025, 0.0140, absf(signed_curvature_at_distance(distance)))

## Marco local (como TrackSpline) a una distancia, recortado a la ruta.
func sample_frame(distance: float) -> Dictionary:
	var f := data.sample_at(distance)
	return {"point": f.point, "forward": f.forward, "right": f.right, "normal": f.normal}

## Toda la ruta tiene suelo: calzada, arcén y, fuera, el terreno de la ruta.
## Así el coche nunca consulta el terreno del circuito cerrado.
func contains_surface_corridor(_world_position: Vector3, _extra_margin: float = 0.0) -> bool:
	return data != null

func get_drivable_surface_height(world_position: Vector3) -> float:
	if data == null:
		return world_position.y
	var d := distance_at(world_position)
	var f := data.sample_at(d)
	var local := to_local(world_position)
	var lateral := absf(data.lateral_offset(local, d))
	var road := to_global(Vector3(local.x, _road_height(local, d), local.z)).y
	var edge := float(f.width) * 0.5 + SHOULDER
	if lateral <= edge:
		return road
	var terrain := provisional_terrain_height(world_position, d)
	var blend := smoothstep(edge, edge + TERRAIN_BLEND, lateral)
	return lerpf(road, terrain, blend)

func pit_merge_at_ratio(_ratio: float) -> float:
	return 0.0

func _rebuild_pit_lane() -> void:
	_pit_centers.clear()

func pit_center_at(t: float) -> Vector3:
	return data.sample_at(t * stage_length()).point

func is_pit_active(_ratio: float) -> bool:
	return false

func is_pit_gate(_ratio: float) -> bool:
	return false

func base_barrier_offset(ratio: float) -> float:
	var f := data.sample_at(clampf(ratio, 0.0, 1.0) * stage_length())
	return float(f.width) * 0.5 + SHOULDER + 0.6

func get_barrier_offset(_side: float, ratio: float) -> float:
	return base_barrier_offset(ratio)

func trackside_offset_conflicts(ratio: float, side: float, offset: float) -> bool:
	var distance := clampf(ratio, 0.0, 1.0) * stage_length()
	return barrier_conflicts(sample_frame(distance), side, offset, distance)

func barrier_conflicts(frame: Dictionary, side: float, offset: float, source_distance: float) -> bool:
	var candidate: Vector3 = frame.point + frame.right * side * offset
	var other := data.closest_distance(candidate, -1.0)
	if absf(other - source_distance) < 42.0:
		return false
	var f := data.sample_at(other)
	var flat := Vector2(candidate.x - (f.point as Vector3).x, candidate.z - (f.point as Vector3).z).length()
	return flat < float(f.width) * 0.5 + SHOULDER + 1.25 and absf(candidate.y - (f.point as Vector3).y) < 6.0
