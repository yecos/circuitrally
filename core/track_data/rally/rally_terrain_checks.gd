class_name RallyTerrainChecks
extends RefCounted
## Comprobaciones del terreno de una ruta. Las usan la prueba de integración y
## tools/dev/rally_terrain_report.gd. Devuelve estadísticas y una lista de problemas.

## El coche elige el punto de calzada más cercano en 3D con su propia altura;
## a unos centímetros de altura, en pendiente, el punto elegido cambia un poco.
const ROAD_TOLERANCE := 0.03
const MAX_STEP_PER_METER := 7.0

static func run(data: RallyRouteData, terrain: RallyTerrain) -> Dictionary:
	var issues: Array[String] = []
	var cfg := terrain.cfg
	var shoulder := float(cfg.shoulder)
	var skip := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL

	# 1. La calzada nunca queda enterrada ni suspendida: el terreno coincide con
	#    ella (con peralte) en toda la plataforma y continúa sin salto al salir.
	var road_checked := 0
	var road_worst := 0.0
	var edge_worst := 0.0
	var edge_steep := 0.0
	var edge_worst_at := 0.0
	var d := 5.0
	while d < data.total_length() - 5.0:
		var f := data.sample_at(d)
		if (int(f.flags) & skip) == 0 and not _near_engineered(data, d, 12.0):
			var p := f.point as Vector3
			var right: Vector3 = f.right
			var flat_right := Vector2(right.x, right.z).normalized()
			var slope := right.y / maxf(0.001, Vector2(right.x, right.z).length())
			var edge := float(f.width) * 0.5 + shoulder
			for lateral: float in [0.0, -(edge - 0.3), edge - 0.3]:
				var x := p.x + flat_right.x * lateral
				var z := p.z + flat_right.y * lateral
				var s := terrain.sample(x, z)
				if not s.on_platform:
					issues.append("sin plataforma bajo la calzada en el m %.0f" % d)
				# Misma superficie que pisa el coche (RallyRoute usa esta función).
				var err := absf(float(s.height) - terrain.road_height(x, z, p.y + slope * lateral))
				road_worst = maxf(road_worst, err)
				road_checked += 1
			for side: float in [-1.0, 1.0]:
				var inside := terrain.height_at(p.x + flat_right.x * (edge - 0.05) * side, p.z + flat_right.y * (edge - 0.05) * side)
				var outside := terrain.height_at(p.x + flat_right.x * (edge + 0.45) * side, p.z + flat_right.y * (edge + 0.45) * side)
				edge_steep = maxf(edge_steep, absf(outside - inside))
				if absf(outside - inside) > 2.0:
					# ¿Muro continuo o salto? Se mide ese medio metro cada 5 mm.
					var fine := _finest_step(terrain, p, flat_right * side, edge - 0.55)
					if fine > edge_worst:
						edge_worst = fine
						edge_worst_at = d * side
		d += 10.0
	if road_worst > ROAD_TOLERANCE:
		issues.append("terreno separado de la calzada %.3f m" % road_worst)
	if edge_worst > 0.25:
		issues.append("salto de %.2f m en el borde de la calzada" % edge_worst)

	# 2. Puentes y túneles.
	var bridge_min_clearance := INF
	var tunnel_min_cover := INF
	for e in data.events:
		if e.type != "bridge" and e.type != "tunnel":
			continue
		var x0 := float(e.start) + 15.0
		while x0 < float(e.end) - 15.0:
			var p := data.sample_at(x0).point as Vector3
			var h := terrain.height_at(p.x, p.z)
			if e.type == "bridge":
				bridge_min_clearance = minf(bridge_min_clearance, p.y - h)
			else:
				tunnel_min_cover = minf(tunnel_min_cover, h - p.y)
			x0 += 10.0
	if bridge_min_clearance < float(cfg.bridge_clearance) - 0.5:
		issues.append("puente con %.1f m libres" % bridge_min_clearance)
	if tunnel_min_cover < float(cfg.tunnel_cover) * 0.5:
		issues.append("túnel con %.1f m de montaña encima" % tunnel_min_cover)

	# 3. Continuidad: perfiles transversales cada 50 m, de -150 a 150 m, paso 1 m.
	#    Un cambio fuerte en 1 m puede ser un muro (continuo pero casi vertical) o
	#    un salto. Se distingue midiendo ese metro cada 5 mm. Los saltos dentro de
	#    zonas de conflicto (dos taludes que no caben) son muros que RALLY-04 debe
	#    construir; fuera de ellas son un error.
	var worst_step := 0.0
	var worst_at := 0.0
	var conflicts := 0
	var probes := 0
	var walls := 0
	var jumps := 0
	var worst_jump := 0.0
	var worst_jump_at := 0.0
	d = 25.0
	while d < data.total_length():
		var f := data.sample_at(d)
		var p := f.point as Vector3
		var fr: Vector3 = f.right
		var flat_right := Vector2(fr.x, fr.z).normalized()
		var previous := terrain.height_at(p.x - flat_right.x * 150.0, p.z - flat_right.y * 150.0)
		for i in range(-149, 151):
			var s := terrain.sample(p.x + flat_right.x * i, p.z + flat_right.y * i)
			probes += 1
			if s.conflict:
				conflicts += 1
			var step := absf(float(s.height) - previous)
			if step > worst_step:
				worst_step = step
				worst_at = d
			if step > MAX_STEP_PER_METER * 0.5:
				walls += 1
				var fine := _finest_step(terrain, p, flat_right, float(i - 1))
				if fine > 0.25 and not s.conflict and not terrain.sample(p.x + flat_right.x * (i - 1), p.z + flat_right.y * (i - 1)).conflict:
					jumps += 1
					if fine > worst_jump:
						worst_jump = fine
						worst_jump_at = d
			previous = float(s.height)
		d += 50.0
	if jumps > 0:
		issues.append("%d saltos fuera de zonas de muro (%.2f m en 5 mm cerca del m %.0f)" % [jumps, worst_jump, worst_jump_at])

	# 4. Plataformas fuera de cualquier calzada.
	for pf in terrain.platforms:
		var c: Vector2 = pf.center
		var reach := float(pf.half_along) + float(pf.half_across) + 20.0
		for i in data.samples_near(c.x, c.y, reach):
			var p := data.positions[i]
			var gap := terrain._platform_distance(pf, p.x, p.z)
			# Hace falta sitio para el talud entre la plataforma y la calzada.
			var needed := data.widths[i] * 0.5 + shoulder + 0.5 + absf(float(pf.height) - p.y) / float(cfg.cliff_ratio)
			if gap < needed:
				issues.append("la plataforma %s invade la calzada en el m %.0f" % [pf.name, data.distances[i]])
				break

	# 5. Ríos bajo sus puentes.
	for r in terrain.rivers:
		var pts: PackedVector2Array = r.points
		if pts.size() < 20:
			issues.append("%s demasiado corto (%d puntos)" % [r.name, pts.size()])
		var bridge := data.sample_at(float(r.bridge_distance)).point as Vector3
		if terrain.water_level_at(bridge.x, bridge.z) == -INF:
			issues.append("%s no pasa bajo su puente" % r.name)

	# 6. Rendimiento.
	var started := Time.get_ticks_usec()
	var box := data.bounds()
	var count := 0
	for i in range(0, data.sample_count(), 25):
		var p := data.positions[i]
		terrain.height_at(p.x + 37.0, p.z - 21.0)
		count += 1
	var query_us := float(Time.get_ticks_usec() - started) / float(count)

	return {
		"road_checked": road_checked,
		"road_worst_m": snappedf(road_worst, 0.0001),
		"edge_wall_max_m": snappedf(edge_steep, 0.01),
		"edge_jump_m": snappedf(edge_worst, 0.001),
		"edge_jump_at_m": edge_worst_at,
		"bridge_min_clearance_m": snappedf(bridge_min_clearance, 0.1),
		"tunnel_min_cover_m": snappedf(tunnel_min_cover, 0.1),
		"max_step_per_m": snappedf(worst_step, 0.01),
		"max_step_at_m": worst_at,
		"steep_steps": walls,
		"jumps_outside_walls": jumps,
		"conflict_ratio": snappedf(float(conflicts) / maxf(1.0, float(probes)), 0.0001),
		"query_us": snappedf(query_us, 0.1),
		"bounds": box,
		"issues": issues,
	}

static func _finest_step(terrain: RallyTerrain, p: Vector3, dir: Vector2, from_lateral: float) -> float:
	var worst := 0.0
	var previous := terrain.height_at(p.x + dir.x * from_lateral, p.z + dir.y * from_lateral)
	for k in range(1, 201):
		var l := from_lateral + k * 0.005
		var h := terrain.height_at(p.x + dir.x * l, p.z + dir.y * l)
		worst = maxf(worst, absf(h - previous))
		previous = h
	return worst

static func _near_engineered(data: RallyRouteData, distance: float, margin: float) -> bool:
	var skip := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL
	return (int(data.sample_at(distance - margin).flags) & skip) != 0 or (int(data.sample_at(distance + margin).flags) & skip) != 0
