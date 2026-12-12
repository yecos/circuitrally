class_name RallyTerrain
extends RefCounted
## Altura del terreno de una ruta de rally, coherente con la carretera.
##
## Función pura de (x, z) en coordenadas locales de la ruta: misma semilla, mismo
## terreno en cualquier equipo. La comparten la física (RallyRoute) y las mallas.
##
## Capas, de abajo arriba:
##  1. Relieve natural: campo base suavizado desde las altitudes de la ruta, más
##     ruido fractal por bioma y montañas que crecen al alejarse de la carretera.
##  2. Ríos y quebradas tallados bajo los puentes.
##  3. La carretera manda: plataforma a la altura de la calzada (con peralte) y
##     taludes de pendiente limitada hacia el relieve: desmonte hacia arriba,
##     terraplén hacia abajo. Donde el diseño marca muro, el desmonte es casi
##     vertical; donde marca precipicio, el terraplén cae fuerte. Bajo los puentes
##     el terreno queda por debajo del tablero; sobre los túneles, por encima.
##     También las plataformas para edificios y fincas.
##
## Las restricciones de todos los tramos cercanos se combinan con máximo y mínimo
## y se relajan con la distancia: el resultado es continuo incluso entre las patas
## de una escalera de horquillas.

const DEFAULTS := {
	"influence_radius": 110.0,
	"segment_step": 4.0,
	"shoulder": 1.2,
	"fill_ratio": 0.67,
	"cut_ratio": 1.0,
	"wall_ratio": 6.0,
	"cliff_ratio": 2.5,
	"bridge_clearance": 9.0,
	"tunnel_cover": 14.0,
	"base_spacing": 150.0,
	"base_cell": 128.0,
	"base_smoothing": 260.0,
	"margin": 1500.0,
	"relief_frequency": 0.0016,
	"mountain_frequency": 0.0009,
	"mountain_start": 70.0,
	"mountain_full": 700.0,
	"biomes": {},
	"rivers": [],
	"platforms": [],
}
const SEGMENT_CELL := 48.0
## Franja junto al borde de la calzada en la que el terreno converge a ella.
const EDGE_BLEND := 2.0
const RIVER_CELL := 64.0

var data: RallyRouteData
var cfg := {}
var world_seed := 0

# Tramos de carretera cada segment_step metros.
var _seg_a := PackedVector3Array()
var _seg_b := PackedVector3Array()
var _seg_half := PackedFloat32Array()
var _seg_bank := PackedFloat32Array()
var _seg_flags := PackedInt32Array()
var _seg_distance := PackedFloat32Array()
var _seg_grid := {}

# Campos gruesos: altura base, amplitud de relieve y de montaña, distancia a la ruta.
var _grid_origin := Vector2.ZERO
var _grid_nx := 0
var _grid_nz := 0
var _base := PackedFloat32Array()
var _relief := PackedFloat32Array()
var _mountain := PackedFloat32Array()
var _road_distance := PackedFloat32Array()

var _relief_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()

## {kind, half_width, points: PackedVector2Array, bed: PackedFloat32Array, bridge_distance}
var rivers: Array[Dictionary] = []
var _river_segments: Array[Vector3i] = []
var _river_grid := {}

## {name, center: Vector2, axis: Vector2, half_along, half_across, height, distance, side}
var platforms: Array[Dictionary] = []

var build_ms := 0.0

static func create(route: RallyRouteData, design: Dictionary) -> RallyTerrain:
	var terrain := RallyTerrain.new()
	terrain._build(route, design)
	return terrain

func _build(route: RallyRouteData, design: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	data = route
	world_seed = route.world_seed
	cfg = DEFAULTS.duplicate(true)
	cfg.merge(design.get("terrain", {}), true)
	_setup_noise()
	_build_segments()
	_build_fields(design)
	_build_rivers()
	_build_platforms()
	build_ms = (Time.get_ticks_usec() - started) / 1000.0

func _setup_noise() -> void:
	_relief_noise.seed = world_seed
	_relief_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_relief_noise.frequency = float(cfg.relief_frequency)
	_relief_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_relief_noise.fractal_octaves = 5
	_mountain_noise.seed = world_seed + 7919
	_mountain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mountain_noise.frequency = float(cfg.mountain_frequency)
	_mountain_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_mountain_noise.fractal_octaves = 4

# --- Tramos de carretera ---------------------------------------------------------

func _build_segments() -> void:
	var every := maxi(1, int(round(float(cfg.segment_step) / data.sample_step)))
	var n := data.sample_count()
	var i := 0
	while i < n - 1:
		var j := mini(i + every, n - 1)
		var a := data.positions[i]
		var b := data.positions[j]
		var f := data.sample_at(data.distances[i])
		var right: Vector3 = f.right
		var flat := Vector2(right.x, right.z).length()
		_seg_a.append(a)
		_seg_b.append(b)
		_seg_half.append((data.widths[i] + data.widths[j]) * 0.25)
		_seg_bank.append(right.y / maxf(0.001, flat))
		_seg_flags.append(data.flags[i] | data.flags[j])
		_seg_distance.append(data.distances[i])
		var key := _cell(Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5), SEGMENT_CELL)
		if not _seg_grid.has(key):
			_seg_grid[key] = PackedInt32Array()
		var list: PackedInt32Array = _seg_grid[key]
		list.append(_seg_a.size() - 1)
		_seg_grid[key] = list
		i = j

func _cell(p: Vector2, size: float) -> Vector2i:
	return Vector2i(int(floor(p.x / size)), int(floor(p.y / size)))

func _segments_near(x: float, z: float, radius: float) -> PackedInt32Array:
	var result := PackedInt32Array()
	var reach := radius + float(cfg.segment_step)
	var c0 := _cell(Vector2(x - reach, z - reach), SEGMENT_CELL)
	var c1 := _cell(Vector2(x + reach, z + reach), SEGMENT_CELL)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var key := Vector2i(cx, cz)
			if _seg_grid.has(key):
				result.append_array(_seg_grid[key])
	return result

# --- Campos gruesos ---------------------------------------------------------------

func _build_fields(design: Dictionary) -> void:
	var biomes: Dictionary = cfg.biomes
	var anchors: Array[Vector4] = [] # x, z, altitud local, índice de sector
	var d := 0.0
	var spacing := float(cfg.base_spacing)
	while d <= data.total_length():
		var p := data.sample_at(d).point as Vector3
		anchors.append(Vector4(p.x, p.z, p.y, float(data.sample_at(d).sector)))
		d += spacing
	var relief_by_sector := {}
	var mountain_by_sector := {}
	for s in design.sectors:
		var b: Dictionary = biomes.get(str(s.get("biome", "")), {})
		relief_by_sector[int(s.id)] = float(b.get("relief", 25.0))
		mountain_by_sector[int(s.id)] = float(b.get("mountain", 120.0))
	var box := data.bounds()
	var margin := float(cfg.margin)
	var cell := float(cfg.base_cell)
	_grid_origin = Vector2(box.position.x - margin, box.position.z - margin)
	_grid_nx = int(ceil((box.size.x + margin * 2.0) / cell)) + 1
	_grid_nz = int(ceil((box.size.z + margin * 2.0) / cell)) + 1
	var count := _grid_nx * _grid_nz
	_base.resize(count)
	_relief.resize(count)
	_mountain.resize(count)
	_road_distance.resize(count)
	var smooth2 := float(cfg.base_smoothing) * float(cfg.base_smoothing)
	for iz in range(_grid_nz):
		for ix in range(_grid_nx):
			var gx := _grid_origin.x + ix * cell
			var gz := _grid_origin.y + iz * cell
			var wsum := 0.0
			var hsum := 0.0
			var rsum := 0.0
			var msum := 0.0
			var nearest := INF
			for a in anchors:
				var d2 := (a.x - gx) * (a.x - gx) + (a.y - gz) * (a.y - gz)
				nearest = minf(nearest, d2)
				var w := 1.0 / (d2 + smooth2)
				w *= w
				wsum += w
				hsum += a.z * w
				rsum += float(relief_by_sector[int(a.w)]) * w
				msum += float(mountain_by_sector[int(a.w)]) * w
			var k := iz * _grid_nx + ix
			_base[k] = hsum / wsum
			_relief[k] = rsum / wsum
			_mountain[k] = msum / wsum
			_road_distance[k] = sqrt(nearest)

func _field(values: PackedFloat32Array, x: float, z: float) -> float:
	var cell := float(cfg.base_cell)
	var fx := clampf((x - _grid_origin.x) / cell, 0.0, float(_grid_nx - 1) - 0.001)
	var fz := clampf((z - _grid_origin.y) / cell, 0.0, float(_grid_nz - 1) - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var k := iz * _grid_nx + ix
	var top := lerpf(values[k], values[k + 1], tx)
	var bottom := lerpf(values[k + _grid_nx], values[k + _grid_nx + 1], tx)
	return lerpf(top, bottom, tz)

## Relieve sin carretera: lo que habría si no se hubiera construido la ruta.
func natural_height(x: float, z: float) -> float:
	var base := _field(_base, x, z)
	var relief := _field(_relief, x, z) * _relief_noise.get_noise_2d(x, z)
	var away := smoothstep(float(cfg.mountain_start), float(cfg.mountain_full), _field(_road_distance, x, z))
	# El ruido ridged va de -1 a 1 con crestas en 1: montañas hacia arriba.
	var ridge := (_mountain_noise.get_noise_2d(x, z) + 0.6) * 0.62
	var mountain := _field(_mountain, x, z) * away * ridge
	return base + relief + mountain

# --- Ríos y quebradas -----------------------------------------------------------------

func _build_rivers() -> void:
	var specs: Array = cfg.rivers
	var bridges: Array[Dictionary] = []
	for e in data.events:
		if e.type == "bridge":
			bridges.append(e)
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	for bi in range(bridges.size()):
		var spec: Dictionary = specs[bi] if bi < specs.size() else {}
		var e := bridges[bi]
		var center_d := (float(e.start) + float(e.end)) * 0.5
		var f := data.sample_at(center_d)
		var deck := (f.point as Vector3).y
		var forward := Vector2((f.forward as Vector3).x, (f.forward as Vector3).z).normalized()
		var across := Vector2(-forward.y, forward.x)
		across = across.rotated(rng.randf_range(-0.3, 0.3))
		var half_width := float(spec.get("width", 10.0)) * 0.5
		var bed0 := deck - float(cfg.bridge_clearance) - float(spec.get("depth", 2.0))
		var fall := float(spec.get("fall", 0.025))
		var length := float(spec.get("length", 900.0))
		var start := Vector2((f.point as Vector3).x, (f.point as Vector3).z)
		var upstream := _trace_river(start, -across, length, center_d, rng)
		var downstream := _trace_river(start, across, length, center_d, rng)
		var points := PackedVector2Array()
		var bed := PackedFloat32Array()
		for i in range(upstream.size() - 1, 0, -1):
			points.append(upstream[i])
			bed.append(bed0 + i * 10.0 * fall)
		for i in range(downstream.size()):
			points.append(downstream[i])
			bed.append(bed0 - i * 10.0 * fall)
		var river := {
			"kind": str(spec.get("kind", "river")),
			"name": str(spec.get("name", "Río %d" % (bi + 1))),
			"half_width": half_width,
			"points": points,
			"bed": bed,
			"bridge_distance": center_d,
		}
		rivers.append(river)
		var r_index := rivers.size() - 1
		for i in range(points.size() - 1):
			_river_segments.append(Vector3i(r_index, i, 0))
			var key := _cell((points[i] + points[i + 1]) * 0.5, RIVER_CELL)
			if not _river_grid.has(key):
				_river_grid[key] = PackedInt32Array()
			var list: PackedInt32Array = _river_grid[key]
			list.append(_river_segments.size() - 1)
			_river_grid[key] = list

## Avanza en pasos de 10 m con meandros. Se detiene antes de acercarse a otro
## tramo de la carretera que no sea su puente.
func _trace_river(start: Vector2, direction: Vector2, length: float, bridge_d: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array([start])
	var p := start
	var dir := direction.normalized()
	var phase := rng.randf_range(0.0, TAU)
	var travelled := 0.0
	while travelled < length:
		dir = dir.rotated(sin(phase + travelled * 0.012) * 0.06)
		var next := p + dir * 10.0
		var blocked := false
		for i in data.samples_near(next.x, next.y, 45.0):
			if absf(data.distances[i] - bridge_d) > 260.0:
				blocked = true
				break
		if blocked:
			break
		p = next
		points.append(p)
		travelled += 10.0
	return points

## Altura máxima que permite el cauce en (x, z); INF lejos de los ríos.
func _river_bound(x: float, z: float) -> float:
	if _river_segments.is_empty():
		return INF
	var reach := 140.0
	var c0 := _cell(Vector2(x - reach, z - reach), RIVER_CELL)
	var c1 := _cell(Vector2(x + reach, z + reach), RIVER_CELL)
	var bound := INF
	var p := Vector2(x, z)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var key := Vector2i(cx, cz)
			if not _river_grid.has(key):
				continue
			for s in (_river_grid[key] as PackedInt32Array):
				var ref := _river_segments[s]
				var river: Dictionary = rivers[ref.x]
				var pts: PackedVector2Array = river.points
				var bed: PackedFloat32Array = river.bed
				var a := pts[ref.y]
				var b := pts[ref.y + 1]
				var ab := b - a
				var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
				var dist := p.distance_to(a + ab * t)
				var floor_h := lerpf(bed[ref.y], bed[ref.y + 1], t)
				var bank := floor_h + maxf(0.0, dist - float(river.half_width)) * 0.55
				bound = minf(bound, bank)
	return bound

## Nivel del agua en (x, z), o -INF fuera de un cauce.
func water_level_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	for river in rivers:
		var pts: PackedVector2Array = river.points
		var bed: PackedFloat32Array = river.bed
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			if absf(a.x - x) > 40.0 and absf(b.x - x) > 40.0:
				continue
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
			if p.distance_to(a + ab * t) <= float(river.half_width):
				return lerpf(bed[i], bed[i + 1], t) + 1.0
	return -INF

# --- Plataformas -------------------------------------------------------------------

func _build_platforms() -> void:
	for spec in cfg.platforms:
		# [distancia, lado (-1 izq, 1 der), separación desde el borde, largo, fondo, nombre]
		var d := float(spec[0])
		var side := float(spec[1])
		var f := data.sample_at(d)
		var fwd := Vector2((f.forward as Vector3).x, (f.forward as Vector3).z).normalized()
		var right := Vector2(-fwd.y, fwd.x)
		var edge := float(f.width) * 0.5 + float(cfg.shoulder)
		var depth := float(spec[4])
		var offset := edge + float(spec[2]) + depth * 0.5
		var p := f.point as Vector3
		var center := Vector2(p.x, p.z) + right * side * offset
		var right_v: Vector3 = f.right
		var edge_h := p.y + right_v.y / maxf(0.001, Vector2(right_v.x, right_v.z).length()) * edge * side
		platforms.append({
			"name": str(spec[5]) if spec.size() > 5 else "plataforma",
			"center": center,
			"axis": fwd,
			"half_along": float(spec[3]) * 0.5,
			"half_across": depth * 0.5,
			"height": edge_h + 0.25,
			"distance": d,
			"side": side,
		})

func _platform_distance(pf: Dictionary, x: float, z: float) -> float:
	var rel := Vector2(x, z) - (pf.center as Vector2)
	var axis: Vector2 = pf.axis
	var along := absf(rel.dot(axis)) - float(pf.half_along)
	var across := absf(rel.dot(Vector2(-axis.y, axis.x))) - float(pf.half_across)
	return Vector2(maxf(along, 0.0), maxf(across, 0.0)).length()

# --- Altura -----------------------------------------------------------------------

## Altura del terreno en coordenadas locales de la ruta.
func height_at(x: float, z: float) -> float:
	return _resolve(x, z).height

## {height, natural, on_platform, road, edge_out, edge_height, conflict}.
## road: el punto está sobre la plataforma de una calzada (no de un edificio).
## edge_out: distancia horizontal fuera del borde de calzada más cercano (0 dentro,
## INF si no hay calzada cerca); edge_height: altura de ese borde. Sirven a las
## mallas para cubrir la unión entre calzada y terreno.
## conflict: los taludes de dos tramos no caben en el espacio disponible; ahí
## hacen falta muros (RALLY-04).
func sample(x: float, z: float) -> Dictionary:
	return _resolve(x, z)

func _resolve(x: float, z: float) -> Dictionary:
	var natural := natural_height(x, z)
	var h := minf(natural, _river_bound(x, z))
	var radius := float(cfg.influence_radius)
	var fade_start := radius * 0.6
	var shoulder := float(cfg.shoulder)
	var fill := float(cfg.fill_ratio)
	var cut := float(cfg.cut_ratio)
	var lo := -INF
	var hi := INF
	# Distancia fuera de la plataforma del tramo que fija cada límite: en un
	# conflicto manda la carretera más cercana (allí va el muro).
	var lo_out := 0.0
	var hi_out := 0.0
	var platform_d := INF
	var platform_r := 0.0
	# Borde de calzada más cercano: junto a él manda esa carretera.
	var near_out := INF
	var near_edge_h := 0.0
	var p := Vector2(x, z)
	for s in _segments_near(x, z, radius):
		var a3 := _seg_a[s]
		var b3 := _seg_b[s]
		var a := Vector2(a3.x, a3.z)
		var ab := Vector2(b3.x, b3.z) - a
		var len2 := maxf(0.0001, ab.length_squared())
		var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var q := a + ab * t
		var dist := p.distance_to(q)
		if dist > radius:
			continue
		var r := lerpf(a3.y, b3.y, t)
		var edge := _seg_half[s] + shoulder
		var flags := _seg_flags[s]
		var relax := smoothstep(fade_start, radius, dist) * 4000.0
		var outside := maxf(0.0, dist - edge)
		if flags & RallyRouteData.FLAG_BRIDGE:
			# Bajo el tablero, el valle; se abre hacia los lados.
			var b_hi := r - float(cfg.bridge_clearance) + outside * 0.9 + relax
			if b_hi < hi:
				hi = b_hi
				hi_out = outside
			continue
		if flags & RallyRouteData.FLAG_TUNNEL:
			# Sobre el túnel, la montaña; baja hacia los lados.
			var t_lo := r + float(cfg.tunnel_cover) - outside * 0.45 - relax
			if t_lo > lo:
				lo = t_lo
				lo_out = outside
			continue
		# Derecha del avance, como RallyRouteData.sample_at(): (-dz, dx).
		var lateral := (p - q).dot(Vector2(-ab.y, ab.x).normalized())
		var bank := _seg_bank[s]
		if dist <= edge:
			if dist < platform_d:
				platform_d = dist
				platform_r = r
			continue
		# Continuo también detrás de los extremos del tramo: el peralte se acota al
		# ancho y las pendientes de cada lado se mezclan según el ángulo.
		var r_edge := r + bank * clampf(lateral, -edge, edge)
		var right_w := smoothstep(-0.35, 0.35, lateral / maxf(0.001, dist))
		var wall_l := float(cfg.wall_ratio) if flags & RallyRouteData.FLAG_WALL_LEFT else cut
		var wall_r := float(cfg.wall_ratio) if flags & RallyRouteData.FLAG_WALL_RIGHT else cut
		# Precipicio o guardarraíl en ese lado: talud de escollera, más fuerte.
		var steep_l := RallyRouteData.FLAG_CLIFF_LEFT | RallyRouteData.FLAG_GUARD_LEFT
		var steep_r := RallyRouteData.FLAG_CLIFF_RIGHT | RallyRouteData.FLAG_GUARD_RIGHT
		var fill_l := float(cfg.cliff_ratio) if flags & steep_l else fill
		var fill_r := float(cfg.cliff_ratio) if flags & steep_r else fill
		var cut_s := lerpf(wall_l, wall_r, right_w)
		var fill_s := lerpf(fill_l, fill_r, right_w)
		if outside < near_out:
			near_out = outside
			near_edge_h = r_edge
		var s_lo := r_edge - outside * fill_s - relax
		var s_hi := r_edge + outside * cut_s + relax
		if s_lo > lo:
			lo = s_lo
			lo_out = outside
		if s_hi < hi:
			hi = s_hi
			hi_out = outside
	if platform_d < INF:
		var road_h := road_height(x, z, platform_r)
		return {"height": road_h, "natural": natural, "on_platform": true, "road": true,
			"edge_out": 0.0, "edge_height": road_h, "conflict": false}
	for pf in platforms:
		var pd := _platform_distance(pf, x, z)
		if pd > 80.0:
			continue
		var ph := float(pf.height)
		if pd <= 0.0:
			return {"height": ph, "natural": natural, "on_platform": true, "road": false,
				"edge_out": near_out, "edge_height": near_edge_h, "conflict": false}
		var relax := smoothstep(48.0, 80.0, pd) * 4000.0
		if ph - pd * fill - relax > lo:
			lo = ph - pd * fill - relax
			lo_out = pd
		if ph + pd * cut + relax < hi:
			hi = ph + pd * cut + relax
			hi_out = pd
	var conflict := lo > hi
	if conflict:
		h = lerpf(hi, lo, hi_out / maxf(0.001, hi_out + lo_out))
	else:
		h = clampf(h, lo, hi)
	if near_out < EDGE_BLEND:
		# La calzada prolongada hasta este punto: la misma superficie que pisa el coche.
		h = lerpf(road_height(x, z, near_edge_h), h, smoothstep(0.0, EDGE_BLEND, near_out))
	return {"height": h, "natural": natural, "on_platform": false, "road": false,
		"edge_out": near_out, "edge_height": near_edge_h, "conflict": conflict,
		"lo": lo, "hi": hi, "lo_out": lo_out, "hi_out": hi_out}

## Altura de la calzada con peralte, la misma que pisa el coche. near_y elige el
## nivel en cruces a distinto nivel.
func road_height(x: float, z: float, near_y: float) -> float:
	var d := data.closest_distance(Vector3(x, near_y, z))
	var f := data.sample_at(d)
	var right: Vector3 = f.right
	var lateral := data.lateral_offset(Vector3(x, near_y, z), d)
	return (f.point as Vector3).y + right.y / maxf(0.001, Vector2(right.x, right.z).length()) * lateral

func normal_at(x: float, z: float, step: float = 1.0) -> Vector3:
	var hx := height_at(x + step, z) - height_at(x - step, z)
	var hz := height_at(x, z + step) - height_at(x, z - step)
	return Vector3(-hx, 2.0 * step, -hz).normalized()

## Reservas para F4: puentes, túneles y plataformas, por distancia o posición.
func reservations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in data.events:
		if e.type == "bridge" or e.type == "tunnel":
			out.append({"type": e.type, "start": e.start, "end": e.end})
	for pf in platforms:
		out.append({"type": "platform", "name": pf.name, "distance": pf.distance, "side": pf.side})
	return out
