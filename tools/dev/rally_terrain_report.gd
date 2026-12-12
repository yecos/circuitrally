extends SceneTree
## Informe del terreno de una ruta de rally: tiempos, comprobaciones y relieve.
##
##   godot --headless --path . --script tools/dev/rally_terrain_report.gd -- [diseño.json] [carpeta_imágenes]
##
## Con carpeta, escribe terrain_overview.png (toda la ruta) y terrain_detail_*.png
## (escalera de horquillas, puente y túnel) con relieve sombreado.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else RallyRoute.DEFAULT_DESIGN
	var out_dir := args[1] if args.size() > 1 else ""
	var design := RallyRouteBuilder.load_design(path)
	var data := RallyRouteBuilder.new().build(design)
	var terrain := RallyTerrain.create(data, design)
	print("terrain build_ms=%.0f segments=%d rivers=%d platforms=%d" % [terrain.build_ms, terrain._seg_a.size(), terrain.rivers.size(), terrain.platforms.size()])
	for r in terrain.rivers:
		print("  %s (%s) puntos=%d ancho=%.0f m puente km %.2f" % [r.name, r.kind, (r.points as PackedVector2Array).size(), float(r.half_width) * 2.0, float(r.bridge_distance) / 1000.0])
	var checks := RallyTerrainChecks.run(data, terrain)
	for key in checks:
		if key != "issues":
			print("  ", key, "=", checks[key])
	for issue in checks.issues:
		print("  ! ", issue)
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
		var box := data.bounds()
		var center := Vector2(box.position.x + box.size.x * 0.5, box.position.z + box.size.z * 0.5)
		_render(data, terrain, center, maxf(box.size.x, box.size.z) * 1.25, 420, out_dir.path_join("terrain_overview.png"))
		var stack := _first_event_center(data, "hairpin_stack")
		_render(data, terrain, stack, 900.0, 450, out_dir.path_join("terrain_detail_hairpins.png"))
		_render(data, terrain, _first_event_center(data, "bridge", 1), 700.0, 350, out_dir.path_join("terrain_detail_bridge.png"))
		_render(data, terrain, _first_event_center(data, "tunnel"), 700.0, 350, out_dir.path_join("terrain_detail_tunnel.png"))
		print("images=", out_dir)
	print("RALLY_TERRAIN_REPORT_DONE ok=", checks.issues.is_empty())
	quit(0 if checks.issues.is_empty() else 2)

func _first_event_center(data: RallyRouteData, type: String, index: int = 0) -> Vector2:
	if type == "hairpin_stack":
		for c in data.curves:
			if c.kind == "hairpin":
				var p := data.sample_at(float(c.start) + 400.0).point as Vector3
				return Vector2(p.x, p.z)
	var found := 0
	for e in data.events:
		if e.type == type:
			if found == index:
				var p := data.sample_at((float(e.start) + float(e.end)) * 0.5).point as Vector3
				return Vector2(p.x, p.z)
			found += 1
	return Vector2.ZERO

func _render(data: RallyRouteData, terrain: RallyTerrain, center: Vector2, extent: float, size: int, path: String) -> void:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var step := extent / float(size)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var lo := INF
	var hi := -INF
	for py in range(size):
		for px in range(size):
			var x := center.x + (px - size * 0.5) * step
			var z := center.y + (py - size * 0.5) * step
			var h := terrain.height_at(x, z)
			heights[py * size + px] = h
			lo = minf(lo, h)
			hi = maxf(hi, h)
	var light := Vector3(-1.0, 1.4, -0.8).normalized()
	for py in range(size):
		for px in range(size):
			var h := heights[py * size + px]
			var hx := heights[py * size + mini(px + 1, size - 1)] - heights[py * size + maxi(px - 1, 0)]
			var hz := heights[mini(py + 1, size - 1) * size + px] - heights[maxi(py - 1, 0) * size + px]
			var n := Vector3(-hx, 4.0 * step, -hz).normalized()
			var shade := clampf(n.dot(light), 0.0, 1.0)
			var t := (h - lo) / maxf(1.0, hi - lo)
			var base := Color(0.25, 0.45, 0.22).lerp(Color(0.55, 0.50, 0.40), t).lerp(Color(0.9, 0.9, 0.92), smoothstep(0.85, 1.0, t))
			var x := center.x + (px - size * 0.5) * step
			var z := center.y + (py - size * 0.5) * step
			if terrain.water_level_at(x, z) > -INF:
				base = Color(0.2, 0.4, 0.75)
			img.set_pixel(px, py, base * (0.35 + 0.75 * shade))
	for i in range(0, data.sample_count(), 2):
		var p := data.positions[i]
		var px := int((p.x - center.x) / step + size * 0.5)
		var py := int((p.z - center.y) / step + size * 0.5)
		if px >= 0 and py >= 0 and px < size and py < size:
			var c := Color(0.15, 0.15, 0.15)
			if data.flags[i] & RallyRouteData.FLAG_BRIDGE:
				c = Color(1, 1, 1)
			elif data.flags[i] & RallyRouteData.FLAG_TUNNEL:
				c = Color(1, 0.3, 0.1)
			img.set_pixel(px, py, c)
	for pf in terrain.platforms:
		var c: Vector2 = pf.center
		var px := int((c.x - center.x) / step + size * 0.5)
		var py := int((c.y - center.y) / step + size * 0.5)
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				if px + dx >= 0 and py + dy >= 0 and px + dx < size and py + dy < size:
					img.set_pixel(px + dx, py + dy, Color(1, 0.85, 0.2))
	img.save_png(path)
