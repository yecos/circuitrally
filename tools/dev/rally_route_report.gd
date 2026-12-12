extends SceneTree
## Informe de una ruta de rally: validación, estadísticas, vista cenital y perfil.
##
##   godot --headless --path . --script tools/dev/rally_route_report.gd -- [diseño.json] [salida.png]
##
## Sin argumentos usa Valle Andino y no escribe imagen.

const SECTOR_COLORS := [
	Color(0.95, 0.75, 0.25), Color(0.35, 0.75, 0.30), Color(0.85, 0.45, 0.20),
	Color(0.70, 0.75, 0.85), Color(0.30, 0.55, 0.90), Color(0.15, 0.55, 0.35),
]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else RallyRoute.DEFAULT_DESIGN
	var image_path := args[1] if args.size() > 1 else ""
	var started := Time.get_ticks_msec()
	var design := RallyRouteBuilder.load_design(path)
	var builder := RallyRouteBuilder.new()
	var data := builder.build(design)
	var build_ms := Time.get_ticks_msec() - started
	if data == null:
		print("RALLY_REPORT_FAILED ", builder.errors)
		quit(1)
		return
	var report := RallyRouteValidator.validate(data, design)
	var stats: Dictionary = report.stats
	print("== %s (%s)" % [data.display_name, data.fingerprint()])
	print("build_ms=%d samples=%d builder_errors=%s" % [build_ms, data.sample_count(), builder.errors])
	print("length_3d=%.2f target=%.0f with_runout=%.1f" % [stats.length_3d, stats.length_target, stats.total_with_runout])
	for s in data.sectors:
		print("  S%02d %-22s %7.1f..%7.1f  len=%.2f  alt %.0f→%.0f" % [int(s.id), s.name, float(s.start), float(s.end), data.measured_length(float(s.start), float(s.end)), data.altitude_at(float(s.start)), data.altitude_at(float(s.end))])
	print("trim=", data.sector_trim)
	print("altitude start=%.1f max=%.1f@%.0f finish=%.1f" % [stats.altitude_start, stats.altitude_max, stats.altitude_max_at, stats.altitude_finish])
	print("grade max=%.1f%%@%.0f steep_len=%.0f  bank_max=%.1f  width %.2f..%.2f" % [float(stats.max_grade) * 100.0, stats.max_grade_at, stats.steep_length, stats.max_bank_deg, stats.width_min, stats.width_max])
	print("curves=%d kinds=%s min_radius=%.1f" % [stats.curves, stats.curve_kinds, stats.min_radius])
	print("crossings=%d discontinuities=%d" % [stats.crossings, stats.discontinuities])
	var et: Dictionary = stats.estimated_time
	print("estimated_time fast=%s slow=%s" % [_clock(et.fast), _clock(et.slow)])
	var counts := {}
	for e in data.events:
		counts[e.type] = int(counts.get(e.type, 0)) + 1
	print("events=", counts, " segments=", data.segments.size(), " spawns=", data.spawn_points.size())
	print("bounds=", data.bounds())
	print("errors=", report.errors)
	print("warnings=", report.warnings)
	if not image_path.is_empty():
		_render(data, stats, image_path)
		print("image=", image_path)
	print("RALLY_REPORT_DONE valid=", report.valid)
	quit(0 if report.valid else 2)

func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds / 60.0), int(seconds) % 60]

func _render(data: RallyRouteData, stats: Dictionary, path: String) -> void:
	var size := 1600
	var profile_h := 420
	var img := Image.create(size, size + profile_h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.08, 0.09, 0.10))
	var box := data.bounds()
	var extent := maxf(box.size.x, box.size.z) * 1.06
	var center := Vector2(box.position.x + box.size.x * 0.5, box.position.z + box.size.z * 0.5)
	var scale := float(size) / extent
	var to_px := func(p: Vector3) -> Vector2:
		return Vector2((p.x - center.x) * scale + size * 0.5, (p.z - center.y) * scale + size * 0.5)
	# Rejilla de 1 km.
	var km := 1000.0
	var gx: float = floor((center.x - extent * 0.5) / km) * km
	while gx < center.x + extent * 0.5:
		var px := int((gx - center.x) * scale + size * 0.5)
		if px >= 0 and px < size:
			for y in range(size):
				img.set_pixel(px, y, Color(0.14, 0.15, 0.17))
		gx += km
	var gz: float = floor((center.y - extent * 0.5) / km) * km
	while gz < center.y + extent * 0.5:
		var py := int((gz - center.y) * scale + size * 0.5)
		if py >= 0 and py < size:
			for x in range(size):
				img.set_pixel(x, py, Color(0.14, 0.15, 0.17))
		gz += km
	for i in range(1, data.sample_count()):
		var color: Color = SECTOR_COLORS[(data.sector_ids[i] - 1) % SECTOR_COLORS.size()]
		if data.distances[i] > data.finish_distance:
			color = Color(0.5, 0.5, 0.5)
		if data.flags[i] & RallyRouteData.FLAG_TUNNEL:
			color = Color(0.2, 0.2, 0.2)
		if data.flags[i] & RallyRouteData.FLAG_BRIDGE:
			color = Color(1, 1, 1)
		_line(img, to_px.call(data.positions[i - 1]), to_px.call(data.positions[i]), color, 2)
	for c in stats.get("crossing_list", []):
		_disc(img, to_px.call(data.sample_at(float(c.a)).point), 9, Color(1, 0, 0))
	_disc(img, to_px.call(data.positions[0]), 8, Color(0, 1, 0))
	_disc(img, to_px.call(data.sample_at(data.finish_distance).point), 8, Color(1, 0.1, 0.6))
	var k := 1000.0
	while k < data.finish_distance:
		_disc(img, to_px.call(data.sample_at(k).point), 3, Color(1, 1, 1))
		k += 1000.0
	# Perfil.
	var top := size + 20
	var h := profile_h - 40
	var amin := 1400.0
	var amax := 2350.0
	for alt in [1500, 1750, 2000, 2250]:
		var y := top + int((1.0 - (alt - amin) / (amax - amin)) * h)
		for x in range(size):
			img.set_pixel(x, y, Color(0.16, 0.17, 0.19))
	var prev := Vector2.ZERO
	for x in range(size):
		var d := float(x) / float(size - 1) * data.total_length()
		var f := data.sample_at(d)
		var alt := (f.point as Vector3).y + data.base_altitude
		var pt := Vector2(x, top + (1.0 - (alt - amin) / (amax - amin)) * h)
		var color: Color = SECTOR_COLORS[(int(f.sector) - 1) % SECTOR_COLORS.size()]
		if absf(float(f.grade)) > 0.12:
			color = Color(1, 0.2, 0.2)
		if x > 0:
			_line(img, prev, pt, color, 1)
		prev = pt
	img.save_png(path)

func _line(img: Image, a: Vector2, b: Vector2, color: Color, radius: int) -> void:
	var steps := int(maxf(1.0, a.distance_to(b)))
	for s in range(steps + 1):
		var p := a.lerp(b, float(s) / float(steps))
		_disc(img, p, radius, color)

func _disc(img: Image, p: Vector2, radius: int, color: Color) -> void:
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			if dx * dx + dy * dy > radius * radius:
				continue
			var x := int(p.x) + dx
			var y := int(p.y) + dy
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, color)
