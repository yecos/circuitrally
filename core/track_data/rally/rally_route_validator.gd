class_name RallyRouteValidator
extends RefCounted
## Comprueba que una RallyRouteData es conducible y cumple su diseño.
##
## Errores: la ruta no debe usarse. Avisos: revisar con Rally Track Studio.

const DEFAULT_LIMITS := {
	"length_tolerance": 1.0,
	"max_grade": 0.14,
	"warn_grade": 0.12,
	"max_bank_deg": 8.5,
	"min_radius": 9.0,
	"min_width": 6.5,
	"max_width": 11.0,
	"max_step_altitude": 0.4,
	"max_step_heading_deg": 14.0,
	"min_clearance": 6.0,
	"min_vertical_separation": 7.0,
	"curves_min": 100,
	"curves_max": 140,
}

## Devuelve {valid, errors, warnings, stats}.
static func validate(data: RallyRouteData, design: Dictionary, limits: Dictionary = {}) -> Dictionary:
	var lim := DEFAULT_LIMITS.duplicate()
	lim.merge(limits, true)
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var stats := {}
	if data == null or data.sample_count() < 10:
		return {"valid": false, "errors": ["no_data"], "warnings": [], "stats": {}}

	# Longitud real: suma de tramos 3D hasta la meta.
	var measured := data.measured_length(0.0, data.finish_distance)
	var target := float(design.get("finish_distance", data.finish_distance))
	stats.length_3d = measured
	stats.length_target = target
	stats.total_with_runout = data.total_length()
	if absf(measured - target) > float(lim.length_tolerance):
		errors.append("length %.2f m != %.0f m" % [measured, target])
	for i in range(data.sectors.size()):
		var s: Dictionary = data.sectors[i]
		var want := float(design.sectors[i].length)
		var got := data.measured_length(float(s.start), float(s.end))
		if absf(got - want) > float(lim.length_tolerance):
			errors.append("sector %d length %.2f m != %.0f m" % [int(s.id), got, want])

	# Altitudes.
	var max_alt := -INF
	var max_alt_d := 0.0
	var min_alt := INF
	var max_grade := 0.0
	var max_grade_d := 0.0
	var steep := 0.0
	var max_bank := 0.0
	var min_w := INF
	var max_w := 0.0
	var discontinuities := 0
	var n := data.sample_count()
	for i in range(n):
		var d := data.distances[i]
		if d > data.finish_distance:
			break
		var alt := data.positions[i].y + data.base_altitude
		if alt > max_alt:
			max_alt = alt
			max_alt_d = d
		min_alt = minf(min_alt, alt)
		var g := absf(data.grades[i])
		if g > max_grade:
			max_grade = g
			max_grade_d = d
		if g > float(lim.warn_grade):
			steep += data.sample_step
		max_bank = maxf(max_bank, absf(data.banks[i]))
		min_w = minf(min_w, data.widths[i])
		max_w = maxf(max_w, data.widths[i])
		if i > 0:
			var step := data.positions[i].distance_to(data.positions[i - 1])
			var dy := absf(data.positions[i].y - data.positions[i - 1].y)
			var dh := rad_to_deg(absf(data.headings[i] - data.headings[i - 1]))
			if step > data.sample_step * 1.05 or step < 0.01 or dy > float(lim.max_step_altitude) or dh > float(lim.max_step_heading_deg):
				discontinuities += 1
	var start_alt := data.altitude_at(0.0)
	var finish_alt := data.altitude_at(data.finish_distance)
	stats.altitude_start = start_alt
	stats.altitude_max = max_alt
	stats.altitude_max_at = max_alt_d
	stats.altitude_min = min_alt
	stats.altitude_finish = finish_alt
	stats.max_grade = max_grade
	stats.max_grade_at = max_grade_d
	stats.steep_length = steep
	stats.max_bank_deg = max_bank
	stats.width_min = min_w
	stats.width_max = max_w
	stats.discontinuities = discontinuities
	var alt_cfg: Dictionary = design.get("altitude_targets", {})
	for key in ["start", "max", "finish"]:
		if alt_cfg.has(key):
			var got := float({"start": start_alt, "max": max_alt, "finish": finish_alt}[key])
			if absf(got - float(alt_cfg[key])) > 3.0:
				errors.append("altitude %s %.1f m != %.0f m" % [key, got, float(alt_cfg[key])])
	if max_grade > float(lim.max_grade):
		errors.append("grade %.1f %% at %.0f m" % [max_grade * 100.0, max_grade_d])
	elif max_grade > float(lim.warn_grade):
		warnings.append("grade %.1f %% at %.0f m (%.0f m above %.0f %%)" % [max_grade * 100.0, max_grade_d, steep, float(lim.warn_grade) * 100.0])
	if max_bank > float(lim.max_bank_deg):
		errors.append("bank %.1f deg" % max_bank)
	if min_w < float(lim.min_width) - 0.01 or max_w > float(lim.max_width) + 0.01:
		errors.append("width %.2f..%.2f m" % [min_w, max_w])
	if discontinuities > 0:
		errors.append("%d discontinuities" % discontinuities)

	# Curvas.
	var counts := {"hairpin": 0, "slow": 0, "medium": 0, "fast": 0}
	var stage_curves := 0
	var min_radius := INF
	for c in data.curves:
		if not bool(c.in_stage):
			continue
		stage_curves += 1
		counts[c.kind] = int(counts[c.kind]) + 1
		min_radius = minf(min_radius, float(c.min_radius))
	stats.curves = stage_curves
	stats.curve_kinds = counts
	stats.min_radius = min_radius
	if stage_curves < int(lim.curves_min) or stage_curves > int(lim.curves_max):
		warnings.append("%d curves (expected %d..%d)" % [stage_curves, int(lim.curves_min), int(lim.curves_max)])
	if min_radius < float(lim.min_radius):
		errors.append("radius %.1f m" % min_radius)

	# Intersecciones no intencionadas: dos tramos lejanos en el recorrido que se
	# tocan en planta sin separación vertical ni puente/túnel.
	var crossings: Array[Dictionary] = []
	var allowed := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL
	var i2 := 0
	while i2 < n:
		var p := data.positions[i2]
		var near := data.samples_near(p.x, p.z, data.widths[i2] * 0.5 + 5.5 + float(lim.min_clearance))
		for j in near:
			if j <= i2 or absf(data.distances[j] - data.distances[i2]) < 80.0:
				continue
			var q := data.positions[j]
			var flat := Vector2(p.x - q.x, p.z - q.z).length()
			var needed := (data.widths[i2] + data.widths[j]) * 0.5 + float(lim.min_clearance)
			if flat >= needed:
				continue
			var vertical := absf(p.y - q.y)
			var engineered := ((data.flags[i2] | data.flags[j]) & allowed) != 0
			if vertical >= float(lim.min_vertical_separation) and engineered:
				continue
			crossings.append({"a": data.distances[i2], "b": data.distances[j], "flat": flat, "vertical": vertical})
			break
		i2 += 2
	stats.crossings = crossings.size()
	if not crossings.is_empty():
		var c0: Dictionary = crossings[0]
		errors.append("%d unintended crossings (first %.0f m / %.0f m, %.1f m apart, %.1f m vertical)" % [crossings.size(), float(c0.a), float(c0.b), float(c0.flat), float(c0.vertical)])
	stats.crossing_list = crossings

	stats.estimated_time = estimate_time(data)
	return {"valid": errors.is_empty(), "errors": errors, "warnings": warnings, "stats": stats}

## Tiempo orientativo con un modelo de masa puntual (no sustituye a la física).
## Devuelve {fast, slow} en segundos con dos niveles de adherencia.
static func estimate_time(data: RallyRouteData) -> Dictionary:
	return {
		"fast": _lap_time(data, 1.05, 200.0, 5.0, 9.0),
		"slow": _lap_time(data, 0.75, 170.0, 3.2, 7.0),
	}

static func _lap_time(data: RallyRouteData, lateral_g: float, vmax_kmh: float, accel: float, brake: float) -> float:
	var step := 5.0
	var count := int(data.finish_distance / step) + 1
	var limit := PackedFloat64Array()
	limit.resize(count)
	var vmax := vmax_kmh / 3.6
	for i in range(count):
		var f := data.sample_at(i * step)
		var k := absf(float(f.curvature))
		var v := vmax if k < 0.0001 else sqrt(lateral_g * 9.81 / k)
		# En subida se acelera menos y en bajada se frena peor.
		limit[i] = minf(vmax, v)
	var v_fwd := PackedFloat64Array()
	v_fwd.resize(count)
	v_fwd[0] = 0.0
	for i in range(1, count):
		var g := float(data.sample_at(i * step).grade)
		var a := maxf(0.5, accel - g * 9.81)
		v_fwd[i] = minf(limit[i], sqrt(v_fwd[i - 1] * v_fwd[i - 1] + 2.0 * a * step))
	for i in range(count - 2, -1, -1):
		var g := float(data.sample_at(i * step).grade)
		var b := maxf(2.0, brake + g * 9.81)
		v_fwd[i] = minf(v_fwd[i], sqrt(v_fwd[i + 1] * v_fwd[i + 1] + 2.0 * b * step))
	var t := 0.0
	for i in range(1, count):
		t += step / maxf(1.0, (v_fwd[i] + v_fwd[i - 1]) * 0.5)
	return t
