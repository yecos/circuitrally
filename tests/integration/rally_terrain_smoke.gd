extends SceneTree
## Terreno de Valle Andino: coherente con la carretera, continuo, determinista y
## el mismo para la física (RallyRoute) que para las mallas (RallyTerrain).

func _init() -> void:
	var design := RallyRouteBuilder.load_design(RallyRoute.DEFAULT_DESIGN)
	var data := RallyRouteBuilder.new().build(design)
	var terrain := RallyTerrain.create(data, design)

	# Calzada, bordes, puentes, túneles, continuidad, plataformas y ríos.
	var checks := RallyTerrainChecks.run(data, terrain)
	assert(checks.issues.is_empty(), "terreno: %s" % [checks.issues])
	assert(terrain.rivers.size() == 3, "un cauce bajo cada puente")
	assert(terrain.platforms.size() >= 8)
	assert(float(checks.conflict_ratio) < 0.03, "demasiadas zonas de muro: %s" % checks.conflict_ratio)

	# Hay relieve de verdad: montañas lejos de la carretera, no un plano.
	var box := data.bounds()
	var lo := INF
	var hi := -INF
	for ix in range(12):
		for iz in range(12):
			var h := terrain.height_at(box.position.x + box.size.x * ix / 11.0, box.position.z + box.size.z * iz / 11.0)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	assert(hi - lo > 500.0, "relieve plano: %.0f m" % (hi - lo))

	# Determinismo: misma semilla, mismas alturas.
	var again := RallyTerrain.create(RallyRouteBuilder.new().build(design), design)
	for i in range(0, data.sample_count(), 97):
		var p := data.positions[i]
		for offset: float in [-60.0, 25.0, 180.0]:
			assert(terrain.height_at(p.x + offset, p.z - offset * 0.5) == again.height_at(p.x + offset, p.z - offset * 0.5), "terreno no determinista")

	# La física usa el mismo terreno y no hay escalón al salir de la calzada.
	var world := Node3D.new()
	get_root().add_child(world)
	current_scene = world
	var route := RallyRoute.new()
	world.add_child(route)
	await process_frame
	var worst_edge := 0.0
	var d := 50.0
	while d < route.stage_length():
		var f := route.frame_at_distance(d)
		if (int(f.flags) & (RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL)) == 0:
			var p: Vector3 = f.point
			var right := Vector3((f.right as Vector3).x, 0.0, (f.right as Vector3).z).normalized()
			var edge := float(f.width) * 0.5 + RallyRoute.SHOULDER
			for side: float in [-1.0, 1.0]:
				var inner := route.get_drivable_surface_height(p + right * side * (edge - 0.02) + Vector3.UP)
				var outer := route.get_drivable_surface_height(p + right * side * (edge + 0.02) + Vector3.UP)
				worst_edge = maxf(worst_edge, absf(outer - inner))
			var far := p + right * 40.0
			# Lejos de cualquier calzada (en una escalera, a 40 m puede haber otra pata).
			var nearest := route.frame_at_distance(route.distance_at(far))
			var away := Vector2(far.x - (nearest.point as Vector3).x, far.z - (nearest.point as Vector3).z).length()
			if away > float(nearest.width) * 0.5 + RallyRoute.SHOULDER + 1.0:
				assert(is_equal_approx(route.get_drivable_surface_height(far), route.terrain_height(far)))
		d += 100.0
	assert(worst_edge < 0.05, "escalón al salir de la calzada: %.3f m" % worst_edge)

	print("HGE_RALLY_TERRAIN_SMOKE_OK build_ms=", snappedf(terrain.build_ms, 1.0),
		" query_us=", checks.query_us, " relief=", snappedf(hi - lo, 1.0),
		" bridge_clearance=", checks.bridge_min_clearance_m, " tunnel_cover=", checks.tunnel_min_cover_m,
		" conflict_ratio=", checks.conflict_ratio, " edge_step=", snappedf(worst_edge, 0.001))
	world.queue_free()
	await process_frame
	quit(0)
