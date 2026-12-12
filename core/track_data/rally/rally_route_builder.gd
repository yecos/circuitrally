class_name RallyRouteBuilder
extends RefCounted
## Construye una RallyRouteData a partir de un diseño parametrizable.
##
## El diseño (JSON) describe la carretera como en un proyecto de trazado real:
## rectas, curvas circulares con clotoides de transición, un perfil de altitud por
## puntos clave y, por sector, ancho, superficie, bioma y marcas. No hay azar: el
## mismo diseño produce siempre la misma ruta.
##
## Elementos de un sector:
##   ["S", longitud, {opciones}]                 recta
##   ["L" | "R", radio, ángulo_grados, {opciones}] curva a izquierda o derecha
## Opciones: w (ancho), surface, flags ([...] de RallyRouteData.FLAG_NAMES),
##   spiral (longitud de cada clotoide), fixed (la recta no se ajusta).
##
## La longitud de cada sector se cuadra ajustando sus rectas no fijas y se mide
## sobre la polilínea 3D final, no sobre los puntos de control.

const INTEGRATION_STEP := 0.5
const LENGTH_PASSES := 4

var errors: Array[String] = []
var _boundaries: Dictionary = {}

static func load_design(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("RallyRouteBuilder: no se pudo leer %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("RallyRouteBuilder: %s no es un diseño válido" % path)
		return {}
	return parsed

static func build_from_file(path: String) -> RallyRouteData:
	var builder := RallyRouteBuilder.new()
	return builder.build(load_design(path))

func build(design: Dictionary) -> RallyRouteData:
	errors.clear()
	if design.is_empty() or not design.has("sectors"):
		errors.append("design_empty")
		return null
	var sector_count: int = (design.sectors as Array).size()
	var trim: Array[float] = []
	for i in range(sector_count):
		trim.append(1.0)
	var data: RallyRouteData = null
	for pass_index in range(LENGTH_PASSES):
		var pieces := _expand(design, trim)
		if pieces.is_empty():
			return null
		data = _integrate(design, pieces, trim)
		var converged := true
		for s in range(sector_count):
			var target := float(design.sectors[s].length)
			var sector: Dictionary = data.sectors[s]
			var measured := float(sector.end) - float(sector.start)
			var straight := _straight_length(design.sectors[s], trim[s])
			if straight <= 0.0:
				errors.append("sector_%d_without_adjustable_straights" % (s + 1))
				return data
			var error := target - measured
			if absf(error) > 0.05:
				converged = false
			trim[s] = trim[s] * (straight + error) / straight
		if converged:
			break
	for s in range(sector_count):
		if trim[s] < 0.6 or trim[s] > 1.6:
			errors.append("sector_%d_trim_%.2f" % [s + 1, trim[s]])
	data.sector_trim = trim
	return data

# --- Expansión de elementos ---------------------------------------------------

func _straight_length(sector: Dictionary, trim_factor: float) -> float:
	var total := 0.0
	for e in sector.elements:
		if str(e[0]) == "S" and not _opts(e).get("fixed", false):
			total += float(e[1]) * trim_factor
	return total

func _opts(e: Array) -> Dictionary:
	var last: Variant = e[e.size() - 1]
	return last if typeof(last) == TYPE_DICTIONARY else {}

## Lista de piezas {length, k0, k1, sector, element, opts} recorridas en orden.
func _expand(design: Dictionary, trim: Array[float]) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	var element_index := 0
	var groups: Array = []
	for s in range(design.sectors.size()):
		groups.append({"sector": s, "elements": design.sectors[s].elements, "trim": trim[s]})
	if design.has("runout"):
		groups.append({"sector": design.sectors.size() - 1, "elements": design.runout.elements, "trim": 1.0, "runout": true})
	for g in groups:
		for e in g.elements:
			var kind := str(e[0])
			var opts := _opts(e)
			var base := {"sector": g.sector, "element": element_index, "opts": opts, "runout": g.get("runout", false)}
			if kind == "S":
				var length := float(e[1]) * (1.0 if opts.get("fixed", false) else float(g.trim))
				pieces.append(_piece(base, length, 0.0, 0.0))
			elif kind == "L" or kind == "R":
				var radius := float(e[1])
				var angle := deg_to_rad(float(e[2]))
				if radius < 5.0 or angle <= 0.0:
					errors.append("element_%d_invalid_curve" % element_index)
					return []
				var turn_sign := 1.0 if kind == "R" else -1.0
				var k := turn_sign / radius
				# Clotoide: cada una gira L/(2R). Se limita para dejar arco circular.
				var spiral := float(opts.get("spiral", clampf(radius * 0.55, 6.0, 70.0)))
				spiral = minf(spiral, angle * radius * 0.42)
				var arc := angle * radius - spiral
				pieces.append(_piece(base, spiral, 0.0, k))
				pieces.append(_piece(base, maxf(0.01, arc), k, k))
				pieces.append(_piece(base, spiral, k, 0.0))
			else:
				errors.append("element_%d_unknown_type_%s" % [element_index, kind])
				return []
			element_index += 1
	return pieces

func _piece(base: Dictionary, length: float, k0: float, k1: float) -> Dictionary:
	var p := base.duplicate()
	p.length = length
	p.k0 = k0
	p.k1 = k1
	return p

# --- Perfil de altitud ---------------------------------------------------------

## Interpolación cúbica monótona (Fritsch-Carlson): sin rebotes entre puntos.
func _monotone(points: Array, x: float) -> float:
	var n := points.size()
	if x <= float(points[0][0]):
		return float(points[0][1])
	if x >= float(points[n - 1][0]):
		return float(points[n - 1][1])
	var k := 0
	while k < n - 2 and x > float(points[k + 1][0]):
		k += 1
	var m := _tangents(points)
	var x0 := float(points[k][0])
	var x1 := float(points[k + 1][0])
	var h := x1 - x0
	var t := (x - x0) / h
	var y0 := float(points[k][1])
	var y1 := float(points[k + 1][1])
	var t2 := t * t
	var t3 := t2 * t
	return (2*t3 - 3*t2 + 1) * y0 + (t3 - 2*t2 + t) * h * m[k] + (-2*t3 + 3*t2) * y1 + (t3 - t2) * h * m[k + 1]

var _tangent_cache: Array = []
var _tangent_source: Array = []

func _tangents(points: Array) -> Array:
	if _tangent_source == points and not _tangent_cache.is_empty():
		return _tangent_cache
	var n := points.size()
	var delta: Array[float] = []
	for i in range(n - 1):
		delta.append((float(points[i + 1][1]) - float(points[i][1])) / (float(points[i + 1][0]) - float(points[i][0])))
	var m: Array[float] = []
	m.append(delta[0])
	for i in range(1, n - 1):
		m.append(0.0 if delta[i - 1] * delta[i] <= 0.0 else (delta[i - 1] + delta[i]) * 0.5)
	m.append(delta[n - 2])
	for i in range(n - 1):
		if delta[i] == 0.0:
			m[i] = 0.0
			m[i + 1] = 0.0
			continue
		var a := m[i] / delta[i]
		var b := m[i + 1] / delta[i]
		var s := a * a + b * b
		if s > 9.0:
			var tau := 3.0 / sqrt(s)
			m[i] = tau * a * delta[i]
			m[i + 1] = tau * b * delta[i]
	_tangent_source = points
	_tangent_cache = m
	return m

func _raw_altitude(design: Dictionary, d: float) -> float:
	var profile: Dictionary = design.elevation
	var h := _monotone(profile.points, d)
	for c in profile.get("crests", []):
		var center := float(c[0])
		var width := float(c[2]) * 0.6
		var x := (d - center) / width
		if absf(x) < 4.0:
			h += float(c[1]) * exp(-x * x)
	return h

## Altitud a lo largo de la distancia de diseño, con las curvas cerradas
## aplanadas y la diferencia recuperada en el resto del sector.
func _altitude_table(design: Dictionary, pieces: Array[Dictionary], total: float) -> PackedFloat64Array:
	var step := 1.0
	var count := int(ceil(total / step)) + 2
	var k_abs := PackedFloat64Array()
	k_abs.resize(count)
	var sector_of := PackedInt32Array()
	sector_of.resize(count)
	var d := 0.0
	var piece_i := 0
	var local := 0.0
	for i in range(count):
		while piece_i < pieces.size() - 1 and local > float(pieces[piece_i].length):
			local -= float(pieces[piece_i].length)
			piece_i += 1
		var p: Dictionary = pieces[piece_i]
		var t := clampf(local / maxf(0.001, float(p.length)), 0.0, 1.0)
		k_abs[i] = absf(lerpf(float(p.k0), float(p.k1), t))
		sector_of[i] = int(p.sector)
		local += step
		d += step
	var flatten := float(design.elevation.get("hairpin_grade_factor", 0.45))
	var weight := PackedFloat64Array()
	weight.resize(count)
	for i in range(count):
		weight[i] = lerpf(1.0, flatten, smoothstep(1.0 / 70.0, 1.0 / 18.0, k_abs[i]))
	weight = _smooth(weight, 25)
	var grade0 := PackedFloat64Array()
	grade0.resize(count)
	for i in range(count):
		grade0[i] = _raw_altitude(design, (i + 1) * step) - _raw_altitude(design, i * step)
	# Reparto por sector: misma subida total, menos pendiente en horquillas.
	var heights := PackedFloat64Array()
	heights.resize(count)
	heights[0] = _raw_altitude(design, 0.0)
	var start := 0
	while start < count - 1:
		var end := start
		while end < count - 1 and sector_of[end] == sector_of[start]:
			end += 1
		var raw_sum := 0.0
		var weighted := 0.0
		for i in range(start, end):
			raw_sum += grade0[i]
			weighted += grade0[i] * weight[i]
		var scale := raw_sum / weighted if absf(weighted) > 0.001 else 1.0
		scale = clampf(scale, 0.5, 2.0)
		for i in range(start, end):
			var g := grade0[i] * weight[i] * scale
			heights[i + 1] = heights[i] + g
		start = end
	return heights

func _smooth(values: PackedFloat64Array, radius: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(values.size())
	var acc := 0.0
	var n := values.size()
	var prefix := PackedFloat64Array()
	prefix.resize(n + 1)
	for i in range(n):
		acc += values[i]
		prefix[i + 1] = acc
	for i in range(n):
		var a := maxi(0, i - radius)
		var b := mini(n, i + radius + 1)
		out[i] = (prefix[b] - prefix[a]) / float(b - a)
	return out

# --- Integración ---------------------------------------------------------------

func _integrate(design: Dictionary, pieces: Array[Dictionary], trim: Array[float]) -> RallyRouteData:
	var data := RallyRouteData.new()
	data.route_id = str(design.get("id", "rally"))
	data.display_name = str(design.get("name", data.route_id))
	data.world_seed = int(design.get("seed", 0))
	data.base_altitude = float(design.get("base_altitude", 0.0))
	data.sample_step = float(design.get("sample_step", 2.0))
	for s in design.get("surfaces", ["asphalt"]):
		data.surfaces.append(str(s))

	var total_design := 0.0
	for p in pieces:
		total_design += float(p.length)
	var altitude := _altitude_table(design, pieces, total_design)

	var heading := deg_to_rad(float(design.get("start_heading_deg", 0.0)))
	var pos := Vector3(0.0, altitude[0] - data.base_altitude, 0.0)
	var record_every := maxi(1, int(round(data.sample_step / INTEGRATION_STEP)))
	var step_index := 0
	var design_d := 0.0
	var measured := 0.0
	var last_recorded := pos

	var raw_widths := PackedFloat64Array()
	var raw_k := PackedFloat64Array()

	var stage_end_measured := -1.0
	_boundaries.clear()
	var previous_sector := -1
	for piece_i in range(pieces.size()):
		var p: Dictionary = pieces[piece_i]
		if not bool(p.runout) and int(p.sector) != previous_sector:
			_boundaries[int(p.sector)] = 0.0 if data.positions.is_empty() else measured + last_recorded.distance_to(pos)
			previous_sector = int(p.sector)
		var length := float(p.length)
		var steps := maxi(1, int(ceil(length / INTEGRATION_STEP)))
		var ds := length / float(steps)
		var sector: Dictionary = design.sectors[int(p.sector)]
		if bool(p.runout) and stage_end_measured < 0.0:
			stage_end_measured = measured + last_recorded.distance_to(pos)
		for s in range(steps):
			if step_index % record_every == 0:
				if data.positions.is_empty():
					measured = 0.0
				else:
					measured += last_recorded.distance_to(pos)
				last_recorded = pos
				_record(data, design, p, sector, pos, heading, lerpf(float(p.k0), float(p.k1), float(s) / float(steps)), measured, raw_widths, raw_k)
			var t_mid := (float(s) + 0.5) / float(steps)
			var k := lerpf(float(p.k0), float(p.k1), t_mid)
			var h0 := _altitude_lookup(altitude, design_d)
			var h1 := _altitude_lookup(altitude, design_d + ds)
			var dz := h1 - h0
			var horizontal := sqrt(maxf(0.0, ds * ds - dz * dz))
			var mid_heading := heading + k * horizontal * 0.5
			pos += Vector3(sin(mid_heading) * horizontal, dz, -cos(mid_heading) * horizontal)
			heading += k * horizontal
			design_d += ds
			step_index += 1
	# Última muestra.
	measured += last_recorded.distance_to(pos)
	var last_piece: Dictionary = pieces[pieces.size() - 1]
	_record(data, design, last_piece, design.sectors[int(last_piece.sector)], pos, heading, float(last_piece.k1), measured, raw_widths, raw_k)
	if stage_end_measured < 0.0:
		stage_end_measured = measured
	data.finish_distance = stage_end_measured

	_finish_profiles(data, design, raw_widths, raw_k)
	_collect_sectors(data, design)
	_collect_curves(data, design, pieces)
	_collect_events(data)
	_collect_spawns(data)
	_collect_segments(data, design)
	data.build_spatial_index()
	return data

func _altitude_lookup(table: PackedFloat64Array, d: float) -> float:
	var i := clampi(int(floor(d)), 0, table.size() - 2)
	return lerpf(table[i], table[i + 1], clampf(d - float(i), 0.0, 1.0))

func _record(data: RallyRouteData, design: Dictionary, piece: Dictionary, sector: Dictionary,
		pos: Vector3, heading: float, k: float, measured: float,
		raw_widths: PackedFloat64Array, raw_k: PackedFloat64Array) -> void:
	var opts: Dictionary = piece.opts
	data.positions.append(pos)
	data.distances.append(measured)
	data.headings.append(heading)
	data.curvatures.append(k)
	raw_k.append(k)
	raw_widths.append(float(opts.get("w", sector.get("width", 8.0))))
	var surface := str(opts.get("surface", sector.get("surface", "asphalt")))
	data.surface_ids.append(maxi(0, data.surfaces.find(surface)))
	data.sector_ids.append(int(sector.get("id", int(piece.sector) + 1)))
	var mask := 0
	for name in sector.get("flags", []):
		mask |= int(RallyRouteData.FLAG_NAMES.get(str(name), 0))
	for name in opts.get("flags", []):
		mask |= int(RallyRouteData.FLAG_NAMES.get(str(name), 0))
	data.flags.append(mask)
	data.element_ids.append(int(piece.element))

func _finish_profiles(data: RallyRouteData, design: Dictionary, raw_widths: PackedFloat64Array, raw_k: PackedFloat64Array) -> void:
	var n := data.positions.size()
	# Transiciones de ancho de unos 40 m.
	var w := _smooth(raw_widths, int(20.0 / data.sample_step))
	var bank_cfg: Dictionary = design.get("bank", {})
	var max_bank := float(bank_cfg.get("max_deg", 6.0))
	var hairpin_bank := float(bank_cfg.get("hairpin_max_deg", 8.0))
	var gain := float(bank_cfg.get("deg_per_curvature", 280.0))
	var raw_bank := PackedFloat64Array()
	raw_bank.resize(n)
	for i in range(n):
		var k := raw_k[i]
		var cap := hairpin_bank if absf(k) > 1.0 / 25.0 else max_bank
		# Peralte hacia el interior: en curva a la derecha baja el lado derecho.
		raw_bank[i] = -signf(k) * minf(cap, absf(k) * gain)
	var bank := _smooth(raw_bank, int(15.0 / data.sample_step))
	for i in range(n):
		data.widths.append(w[i])
		data.banks.append(bank[i])
	# Pendiente (tangente) sobre ±10 m y cambios de rasante.
	var window := maxi(1, int(10.0 / data.sample_step))
	for i in range(n):
		var a := maxi(0, i - window)
		var b := mini(n - 1, i + window)
		var pa := data.positions[a]
		var pb := data.positions[b]
		var flat := Vector2(pb.x - pa.x, pb.z - pa.z).length()
		data.grades.append((pb.y - pa.y) / maxf(0.01, flat))
	var crest_window := maxi(1, int(30.0 / data.sample_step))
	for i in range(crest_window, n - crest_window):
		var before := data.grades[i - crest_window]
		var after := data.grades[i + crest_window]
		if before - after > 0.06 and data.positions[i].y >= data.positions[i - crest_window].y and data.positions[i].y >= data.positions[i + crest_window].y:
			data.flags[i] = data.flags[i] | RallyRouteData.FLAG_CREST

func _collect_sectors(data: RallyRouteData, design: Dictionary) -> void:
	var n := data.positions.size()
	for s in range(design.sectors.size()):
		var info: Dictionary = design.sectors[s]
		var id := int(info.get("id", s + 1))
		var first := -1
		var last := -1
		for i in range(n):
			if data.sector_ids[i] == id and data.distances[i] <= data.finish_distance + 0.01:
				if first < 0:
					first = i
				last = i
		var start := data.distances[first] if first >= 0 else 0.0
		var end := data.distances[mini(last + 1, n - 1)] if last >= 0 else 0.0
		data.sectors.append({
			"id": id,
			"name": str(info.get("name", "Sector %d" % id)),
			"biome": str(info.get("biome", "")),
			"start": start,
			"end": minf(end, data.finish_distance),
			"default_width": float(info.get("width", 8.0)),
		})
	# Fronteras exactas, medidas en el punto en que cambia el sector.
	for s in range(data.sectors.size()):
		data.sectors[s].start = float(_boundaries.get(s, data.sectors[s].start))
		if s > 0:
			data.sectors[s - 1].end = data.sectors[s].start
	data.sectors[0].start = 0.0
	data.sectors[data.sectors.size() - 1].end = data.finish_distance

func _collect_curves(data: RallyRouteData, design: Dictionary, pieces: Array[Dictionary]) -> void:
	var meta := {}
	for p in pieces:
		if float(p.k0) == 0.0 and float(p.k1) == 0.0:
			continue
		var e := int(p.element)
		if not meta.has(e):
			meta[e] = {"radius": absf(1.0 / maxf(0.0001, maxf(absf(float(p.k0)), absf(float(p.k1))))), "sign": signf(float(p.k0) + float(p.k1))}
		else:
			var r := 1.0 / maxf(0.0001, maxf(absf(float(p.k0)), absf(float(p.k1))))
			meta[e].radius = minf(float(meta[e].radius), r)
	var n := data.positions.size()
	var i := 0
	while i < n:
		var e := data.element_ids[i]
		if not meta.has(e):
			i += 1
			continue
		var j := i
		while j < n - 1 and data.element_ids[j + 1] == e:
			j += 1
		var radius := float(meta[e].radius)
		var angle := rad_to_deg(absf(data.headings[j] - data.headings[i]))
		var kind := "fast"
		if radius <= 25.0 and angle >= 120.0:
			kind = "hairpin"
			for k in range(i, j + 1):
				data.flags[k] = data.flags[k] | RallyRouteData.FLAG_HAIRPIN
		elif radius < 50.0:
			kind = "slow"
		elif radius < 120.0:
			kind = "medium"
		data.curves.append({
			"index": data.curves.size(),
			"start": data.distances[i],
			"end": data.distances[j],
			"sector": int(data.sector_ids[i]),
			"kind": kind,
			"direction": "right" if float(meta[e].sign) > 0.0 else "left",
			"min_radius": radius,
			"angle_deg": angle,
			"in_stage": data.distances[i] < data.finish_distance,
		})
		i = j + 1

func _collect_events(data: RallyRouteData) -> void:
	var tracked := {
		"bridge": RallyRouteData.FLAG_BRIDGE, "tunnel": RallyRouteData.FLAG_TUNNEL,
		"spectators": RallyRouteData.FLAG_SPECTATORS, "overtake": RallyRouteData.FLAG_OVERTAKE,
		"viewpoint": RallyRouteData.FLAG_VIEWPOINT, "crest": RallyRouteData.FLAG_CREST,
	}
	var n := data.positions.size()
	for type in tracked:
		var flag: int = tracked[type]
		var i := 0
		while i < n:
			if (data.flags[i] & flag) == 0:
				i += 1
				continue
			var j := i
			while j < n - 1 and (data.flags[j + 1] & flag) != 0:
				j += 1
			data.events.append({"type": type, "start": data.distances[i], "end": data.distances[j]})
			i = j + 1
	data.events.sort_custom(func(a, b): return float(a.start) < float(b.start))

func _collect_spawns(data: RallyRouteData) -> void:
	data.spawn_points.append({"distance": 5.0, "label": "Salida"})
	for s in data.sectors:
		if float(s.start) > 0.0:
			data.spawn_points.append({"distance": float(s.start) + 5.0, "label": "S%02d %s" % [int(s.id), s.name]})
	var km := 1000.0
	while km < data.finish_distance:
		data.spawn_points.append({"distance": km, "label": "km %d" % int(km / 1000.0)})
		km += 1000.0
	data.spawn_points.sort_custom(func(a, b): return float(a.distance) < float(b.distance))

func _collect_segments(data: RallyRouteData, design: Dictionary) -> void:
	var length := float(design.get("segment_length", 500.0))
	var count := maxi(1, int(round(data.finish_distance / length)))
	var actual := data.finish_distance / float(count)
	for s in range(count):
		var start := actual * s
		var end := actual * (s + 1) if s < count - 1 else data.total_length()
		var box := AABB(data.sample_at(start).point, Vector3.ZERO)
		var d := start
		while d <= end:
			var f := data.sample_at(d)
			var half := float(f.width) * 0.5 + 40.0
			box = box.expand(f.point + Vector3(half, 0, half))
			box = box.expand(f.point - Vector3(half, 0, half))
			d += 10.0
		data.segments.append({"index": s, "start": start, "end": end, "aabb": box.grow(5.0)})
