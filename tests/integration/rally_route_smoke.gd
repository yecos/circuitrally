extends SceneTree
## Valle Andino Rally: longitud real, sectores, altitudes, continuidad, consultas
## de RallyRoute y conducción con la física actual en subida y en bajada.

const DESIGN := "res://core/track_data/rally/valle_andino.json"
const SECTOR_LENGTHS := [3500.0, 4500.0, 5000.0, 4000.0, 4500.0, 3500.0]

func _init() -> void:
	# --- Datos -----------------------------------------------------------------
	var design := RallyRouteBuilder.load_design(DESIGN)
	var builder := RallyRouteBuilder.new()
	var started := Time.get_ticks_usec()
	var data := builder.build(design)
	var build_ms := (Time.get_ticks_usec() - started) / 1000.0
	assert(data != null, "la ruta no se construye")
	assert(builder.errors.is_empty(), "errores del generador: %s" % [builder.errors])

	var report := RallyRouteValidator.validate(data, design)
	assert(report.valid, "ruta no válida: %s" % [report.errors])
	var stats: Dictionary = report.stats

	# Longitud medida sobre la polilínea 3D, no sobre puntos de control.
	var length_3d := data.measured_length(0.0, data.finish_distance)
	assert(absf(length_3d - 25000.0) <= 1.0, "longitud 3D %.2f" % length_3d)
	# Comprobación independiente: suma directa de tramos entre muestras.
	var direct := 0.0
	for i in range(1, data.sample_count()):
		direct += data.positions[i].distance_to(data.positions[i - 1])
	assert(absf(direct - data.total_length()) < 0.05, "distancias acumuladas incoherentes")
	assert(data.total_length() > data.finish_distance + 200.0, "falta la zona de desaceleración")

	assert(data.sectors.size() == 6)
	for i in range(6):
		var s: Dictionary = data.sectors[i]
		var got := data.measured_length(float(s.start), float(s.end))
		assert(absf(got - SECTOR_LENGTHS[i]) <= 1.0, "sector %d mide %.2f" % [i + 1, got])
		if i > 0:
			assert(is_equal_approx(float(s.start), float(data.sectors[i - 1].end)), "hueco entre sectores")

	assert(absf(float(stats.altitude_start) - 1450.0) < 2.0)
	assert(absf(float(stats.altitude_max) - 2300.0) < 3.0)
	assert(absf(float(stats.altitude_finish) - 1480.0) < 2.0)
	assert(int(stats.curves) >= 110 and int(stats.curves) <= 130, "curvas: %d" % int(stats.curves))
	assert(int(stats.curve_kinds.hairpin) >= 6, "faltan horquillas")
	assert(float(stats.width_min) >= 6.5 and float(stats.width_max) <= 11.0)
	assert(int(stats.crossings) == 0 and int(stats.discontinuities) == 0)
	var types := {}
	for e in data.events:
		types[e.type] = true
	for needed in ["bridge", "tunnel", "overtake", "spectators", "viewpoint"]:
		assert(types.has(needed), "falta el evento %s" % needed)
	assert(data.segments.size() == 50, "segmentos: %d" % data.segments.size())
	for s in range(1, data.segments.size()):
		assert(is_equal_approx(float(data.segments[s].start), float(data.segments[s - 1].end)))

	# Determinismo: misma ruta en dos construcciones y altitudes fijas por km.
	var again := RallyRouteBuilder.new().build(design)
	assert(again.fingerprint() == data.fingerprint(), "la ruta no es determinista")
	for km in [0.0, 8000.0, 13000.0, 21500.0, 25000.0]:
		assert(absf(again.altitude_at(km) - data.altitude_at(km)) < 0.001)

	# --- RallyRoute (interfaz de TrackSpline) ----------------------------------
	var world := Node3D.new()
	world.name = "RallyRouteTest"
	get_root().add_child(world)
	current_scene = world
	var route := RallyRoute.new()
	route.name = "ValleAndino"
	world.add_child(route)
	await process_frame
	await physics_frame
	assert(route.data != null)
	assert(absf(route.get_length() - data.finish_distance) < 0.01)
	# Curve3D de apoyo: otra medida de la longitud, independiente de las muestras.
	var curve_length := route.curve.get_baked_length()
	assert(absf(curve_length - data.total_length()) / data.total_length() < 0.002, "Curve3D %.1f" % curve_length)

	var max_error := 0.0
	started = Time.get_ticks_usec()
	var queries := 0
	var d := 1.0
	while d < data.finish_distance:
		var frame := route.frame_at_distance(d)
		var p: Vector3 = frame.point
		var probe := p + (frame.right as Vector3) * 1.5 + Vector3.UP * 0.4
		var found := route.distance_at(probe)
		max_error = maxf(max_error, absf(found - d))
		assert(route.is_on_track(probe), "fuera de la calzada en %.0f m" % d)
		var height := route.get_drivable_surface_height(probe)
		var expected := p.y + ((frame.right as Vector3).y / Vector2((frame.right as Vector3).x, (frame.right as Vector3).z).length()) * 1.5
		assert(absf(height - expected) < 0.05, "altura incoherente en %.0f m" % d)
		queries += 1
		d += 25.0
	var query_us := float(Time.get_ticks_usec() - started) / float(queries)
	assert(max_error < 1.0, "distance_at se desvía %.2f m" % max_error)
	# Ruta abierta: sin vuelta al principio.
	assert(route.get_world_transform_at_ratio(1.4).origin.is_equal_approx(route.get_world_transform_at_ratio(1.0).origin))
	assert(route.get_world_transform_at_ratio(-0.2).origin.is_equal_approx(route.get_world_transform_at_ratio(0.0).origin))
	var past_finish := route.frame_at_distance(data.finish_distance + 150.0).point as Vector3
	assert(is_equal_approx(route.get_progress_ratio(past_finish), 1.0))
	assert(route.get_progress_ratio(route.frame_at_distance(3.0).point) < 0.001)
	assert(not route.set_control_point(0, 0.0, 0.0, 0.0), "la ruta se edita por diseño")

	# --- Conducción con la física actual ---------------------------------------
	var climb := await _drive(world, route, 8600.0, 25.0)
	var descent := await _drive(world, route, 17100.0, 20.0)
	for run in [climb, descent]:
		assert(float(run.progress) > 250.0, "el coche no avanza: %s" % [run])
		assert(float(run.max_height_error) < 0.05, "el coche no sigue la calzada: %s" % [run])
		assert(float(run.max_step) < 2.0, "salto de altura: %s" % [run])

	print("HGE_RALLY_ROUTE_SMOKE_OK length=", snappedf(length_3d, 0.01),
		" curves=", stats.curves, " hairpins=", stats.curve_kinds.hairpin,
		" alt=", snappedf(float(stats.altitude_max), 0.1),
		" max_grade=", snappedf(float(stats.max_grade) * 100.0, 0.1), "%",
		" build_ms=", snappedf(build_ms, 1.0),
		" query_us=", snappedf(query_us, 0.1),
		" fingerprint=", data.fingerprint(),
		" climb=", climb, " descent=", descent)
	world.queue_free()
	await process_frame
	quit(0)

## Conduce un rival con piloto automático desde una distancia y devuelve métricas.
func _drive(world: Node3D, route: RallyRoute, from_distance: float, seconds: float) -> Dictionary:
	var ai := AIRacer3D.new()
	ai.name = "RallyDriver"
	ai.track = route
	ai.progress_ratio = from_distance / route.get_length()
	ai.speed_mps = 30.0
	world.add_child(ai)
	var spawn := route.spawn_transform(from_distance, ai.ride_height)
	ai.global_transform = spawn
	ai.reset_dynamics()
	var start := route.distance_at(ai.global_position)
	var max_height_error := 0.0
	var max_step := 0.0
	var max_speed := 0.0
	var offroad := 0
	var samples := 0
	var last_y := ai.global_position.y
	var altitude_start := ai.global_position.y
	for frame in range(int(60.0 * seconds)):
		await physics_frame
		var y := ai.global_position.y
		max_step = maxf(max_step, absf(y - last_y))
		last_y = y
		max_speed = maxf(max_speed, ai.speed_kmh)
		if frame % 6 == 0:
			samples += 1
			if ai.is_offroad:
				offroad += 1
			else:
				var surface := route.get_drivable_surface_height(ai.global_position)
				max_height_error = maxf(max_height_error, absf(y - ai.ride_height - surface))
	var progress := route.distance_at(ai.global_position) - start
	var result := {
		"from": from_distance,
		"progress": snappedf(progress, 0.1),
		"climb": snappedf(ai.global_position.y - altitude_start, 0.1),
		"vmax": snappedf(max_speed, 0.1),
		"offroad": snappedf(float(offroad) / maxf(1.0, float(samples)), 0.01),
		"max_height_error": snappedf(max_height_error, 0.001),
		"max_step": snappedf(max_step, 0.001),
		"recoveries": ai.autopilot_recoveries,
	}
	ai.queue_free()
	await process_frame
	return result
