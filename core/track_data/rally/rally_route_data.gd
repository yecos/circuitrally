class_name RallyRouteData
extends RefCounted
## Ruta de rally abierta, muestreada a lo largo de la calzada.
##
## La genera RallyRouteBuilder a partir de un diseño parametrizable (JSON). Cada
## muestra guarda posición 3D, distancia acumulada medida sobre la geometría 3D,
## elevación, curvatura, ancho, peralte, pendiente, superficie, sector y marcas
## (puente, túnel, guardarraíl…). No crea nodos, mallas ni colisiones.
##
## Unidades: metros, grados para el peralte, pendiente como fracción (0.08 = 8 %).
## La curvatura es 1/m con signo: positiva hacia la derecha, como
## TrackSpline.signed_curvature_at_distance().

const FLAG_BRIDGE := 1
const FLAG_TUNNEL := 2
const FLAG_GUARD_LEFT := 4
const FLAG_GUARD_RIGHT := 8
const FLAG_WALL_LEFT := 16
const FLAG_WALL_RIGHT := 32
const FLAG_SPECTATORS := 64
const FLAG_OVERTAKE := 128
const FLAG_HAIRPIN := 256
const FLAG_CREST := 512
const FLAG_URBAN := 1024
const FLAG_CLIFF_LEFT := 2048
const FLAG_CLIFF_RIGHT := 4096
const FLAG_VIEWPOINT := 8192
const FLAG_NAMES := {
	"bridge": FLAG_BRIDGE, "tunnel": FLAG_TUNNEL,
	"guard_left": FLAG_GUARD_LEFT, "guard_right": FLAG_GUARD_RIGHT,
	"wall_left": FLAG_WALL_LEFT, "wall_right": FLAG_WALL_RIGHT,
	"spectators": FLAG_SPECTATORS, "overtake": FLAG_OVERTAKE,
	"hairpin": FLAG_HAIRPIN, "crest": FLAG_CREST, "urban": FLAG_URBAN,
	"cliff_left": FLAG_CLIFF_LEFT, "cliff_right": FLAG_CLIFF_RIGHT,
	"viewpoint": FLAG_VIEWPOINT,
}

const GRID_CELL := 32.0
const HINT_WINDOW := 150.0
const HINT_PENALTY := 900.0

var route_id := ""
var display_name := ""
var world_seed := 0
## Altitud real (m s. n. m.) que corresponde a y = 0 en el mundo.
var base_altitude := 0.0
var sample_step := 2.0
## Distancia de la meta. Las muestras siguen después: zona de desaceleración.
var finish_distance := 0.0
var surfaces: Array[String] = []

var positions := PackedVector3Array()
var distances := PackedFloat64Array()
var headings := PackedFloat32Array()
var curvatures := PackedFloat32Array()
var widths := PackedFloat32Array()
var banks := PackedFloat32Array()
var grades := PackedFloat32Array()
var surface_ids := PackedByteArray()
var sector_ids := PackedByteArray()
var flags := PackedInt32Array()
var element_ids := PackedInt32Array()

## {id, name, biome, start, end, default_width}
var sectors: Array[Dictionary] = []
## {index, start, end, sector, kind, direction, min_radius, angle_deg}
var curves: Array[Dictionary] = []
## {type, start, end, side}
var events: Array[Dictionary] = []
## {distance, label}
var spawn_points: Array[Dictionary] = []
## {index, start, end, aabb}
var segments: Array[Dictionary] = []
## Ajuste aplicado a las rectas de cada sector para cuadrar su longitud.
var sector_trim: Array[float] = []

var _grid: Dictionary = {}

func sample_count() -> int:
	return positions.size()

func total_length() -> float:
	return distances[distances.size() - 1] if not distances.is_empty() else 0.0

func altitude_at(distance: float) -> float:
	return sample_at(distance).point.y + base_altitude

## Longitud medida sumando los tramos 3D entre muestras consecutivas.
func measured_length(from_distance: float = 0.0, to_distance: float = -1.0) -> float:
	if to_distance < 0.0:
		to_distance = total_length()
	var total := 0.0
	var previous := sample_at(from_distance).point as Vector3
	var a := _index_at(from_distance) + 1
	var b := _index_at(to_distance)
	for i in range(a, b + 1):
		total += previous.distance_to(positions[i])
		previous = positions[i]
	total += previous.distance_to(sample_at(to_distance).point as Vector3)
	return total

func _index_at(distance: float) -> int:
	var d := clampf(distance, 0.0, total_length())
	var i := int(floor(d / sample_step))
	i = clampi(i, 0, distances.size() - 2)
	while i > 0 and distances[i] > d:
		i -= 1
	while i < distances.size() - 2 and distances[i + 1] < d:
		i += 1
	return i

## Marco de la calzada a una distancia. Sin vuelta: fuera de la ruta se recorta.
## point, forward, right (con peralte), normal, width, bank_deg, grade, curvature,
## sector (1..6), surface, flags, distance.
func sample_at(distance: float) -> Dictionary:
	var d := clampf(distance, 0.0, total_length())
	var i := _index_at(d)
	var span := maxf(0.0001, distances[i + 1] - distances[i])
	var t := clampf((d - distances[i]) / span, 0.0, 1.0)
	var p := positions[i].lerp(positions[i + 1], t)
	var forward := (positions[i + 1] - positions[i]).normalized()
	var flat_right := Vector3(-forward.z, 0.0, forward.x).normalized()
	var bank := lerpf(banks[i], banks[i + 1], t)
	var b := deg_to_rad(bank)
	var up_flat := flat_right.cross(forward).normalized()
	var right := (flat_right * cos(b) + Vector3.UP * sin(b)).normalized()
	var normal := right.cross(forward).normalized()
	if normal.y < 0.0:
		normal = -normal
	if up_flat.y < 0.0:
		up_flat = -up_flat
	var nearest := i if t < 0.5 else i + 1
	return {
		"distance": d,
		"point": p,
		"forward": forward,
		"right": right,
		"normal": normal,
		"width": lerpf(widths[i], widths[i + 1], t),
		"bank_deg": bank,
		"grade": lerpf(grades[i], grades[i + 1], t),
		"curvature": lerpf(curvatures[i], curvatures[i + 1], t),
		"sector": int(sector_ids[nearest]),
		"surface": surfaces[surface_ids[nearest]] if not surfaces.is_empty() else "asphalt",
		"flags": flags[nearest],
	}

func transform_at(distance: float) -> Transform3D:
	var f := sample_at(distance)
	var basis := Basis(f.right, f.normal, -f.forward).orthonormalized()
	return Transform3D(basis, f.point)

func sector_at(distance: float) -> Dictionary:
	for s in sectors:
		if distance < float(s.end):
			return s
	return sectors[sectors.size() - 1]

func has_flag_at(distance: float, flag: int) -> bool:
	return (int(sample_at(distance).flags) & flag) != 0

# --- Consultas espaciales ---------------------------------------------------

func build_spatial_index() -> void:
	_grid.clear()
	for i in range(positions.size()):
		var key := _cell_key(positions[i].x, positions[i].z)
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var list: PackedInt32Array = _grid[key]
		list.append(i)
		_grid[key] = list

func _cell_key(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / GRID_CELL)), int(floor(z / GRID_CELL)))

## Distancia a lo largo de la ruta del punto de calzada más cercano.
## hint (>= 0) desempata cruces a distinto nivel a favor del tramo cercano.
func closest_distance(world_position: Vector3, hint: float = -1.0) -> float:
	var best_index := _closest_sample(world_position, hint)
	if best_index < 0:
		return 0.0
	# Refina sobre los dos tramos que tocan la muestra.
	var best_d := distances[best_index]
	var best_dist := INF
	for j in [best_index - 1, best_index]:
		if j < 0 or j >= positions.size() - 1:
			continue
		var a := positions[j]
		var b := positions[j + 1]
		var ab := b - a
		var t := clampf((world_position - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
		var q := a + ab * t
		var dist := q.distance_squared_to(world_position)
		if dist < best_dist:
			best_dist = dist
			best_d = lerpf(distances[j], distances[j + 1], t)
	return best_d

func _closest_sample(world_position: Vector3, hint: float) -> int:
	if positions.is_empty():
		return -1
	if _grid.is_empty():
		build_spatial_index()
	var center := _cell_key(world_position.x, world_position.z)
	for ring in range(0, 64):
		var best := -1
		var best_score := INF
		for cx in range(center.x - ring - 1, center.x + ring + 2):
			for cz in range(center.y - ring - 1, center.y + ring + 2):
				if ring > 0 and absi(cx - center.x) <= ring and absi(cz - center.y) <= ring:
					continue
				var key := Vector2i(cx, cz)
				if not _grid.has(key):
					continue
				for i in (_grid[key] as PackedInt32Array):
					var score := positions[i].distance_squared_to(world_position)
					if hint >= 0.0 and absf(distances[i] - hint) > HINT_WINDOW:
						# Penaliza tramos lejanos del recorrido: puentes, túneles y
						# patas vecinas de una escalera de horquillas.
						score += HINT_PENALTY
					if score < best_score:
						best_score = score
						best = i
		if best >= 0:
			return best
	# Sin muestras cerca: búsqueda completa.
	var fallback := 0
	var fallback_score := INF
	for i in range(positions.size()):
		var s := positions[i].distance_squared_to(world_position)
		if s < fallback_score:
			fallback_score = s
			fallback = i
	return fallback

## Índices de muestras a menos de radius metros en planta.
func samples_near(x: float, z: float, radius: float) -> PackedInt32Array:
	if _grid.is_empty():
		build_spatial_index()
	var result := PackedInt32Array()
	var cells := int(ceil(radius / GRID_CELL))
	var center := _cell_key(x, z)
	var r2 := radius * radius
	for cx in range(center.x - cells, center.x + cells + 1):
		for cz in range(center.y - cells, center.y + cells + 1):
			var key := Vector2i(cx, cz)
			if not _grid.has(key):
				continue
			for i in (_grid[key] as PackedInt32Array):
				var p := positions[i]
				if (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) <= r2:
					result.append(i)
	return result

## Altura continua del suelo lejos de la calzada: media ponderada por la
## distancia en planta de las muestras de carretera cercanas. Sin saltos al pasar
## entre dos tramos (por ejemplo, entre patas de una escalera de horquillas).
## Provisional hasta el terreno de RALLY-03.
func blended_road_height(x: float, z: float, radius: float = 70.0) -> float:
	var near := samples_near(x, z, radius)
	if near.is_empty():
		var i := _closest_sample(Vector3(x, 0.0, z), -1.0)
		return positions[i].y
	var total := 0.0
	var weight := 0.0
	for i in near:
		var p := positions[i]
		var d2 := (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z)
		var w := 1.0 / (d2 + 4.0)
		total += p.y * w
		weight += w
	var blended := total / weight
	if near.size() < 4:
		var i := _closest_sample(Vector3(x, blended, z), -1.0)
		var far := sqrt((positions[i].x - x) * (positions[i].x - x) + (positions[i].z - z) * (positions[i].z - z))
		return lerpf(blended, positions[i].y, clampf(far / radius, 0.0, 1.0))
	return blended

## Desplazamiento lateral con signo (positivo a la derecha) respecto al eje.
func lateral_offset(world_position: Vector3, distance: float) -> float:
	var f := sample_at(distance)
	var flat_right := Vector3(-(f.forward as Vector3).z, 0.0, (f.forward as Vector3).x).normalized()
	return (world_position - (f.point as Vector3)).dot(flat_right)

func bounds() -> AABB:
	if positions.is_empty():
		return AABB()
	var box := AABB(positions[0], Vector3.ZERO)
	for p in positions:
		box = box.expand(p)
	return box

## Huella determinista de la geometría para comparar máquinas y versiones.
func fingerprint() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var buffer := PackedFloat32Array()
	for i in range(0, positions.size(), 5):
		buffer.append(snappedf(positions[i].x, 0.01))
		buffer.append(snappedf(positions[i].y, 0.01))
		buffer.append(snappedf(positions[i].z, 0.01))
	ctx.update(buffer.to_byte_array())
	return ctx.finish().hex_encode().substr(0, 16)
