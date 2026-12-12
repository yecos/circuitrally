extends SceneTree
## Mallas de Valle Andino (RALLY-04A): la calzada dibujada es la que pisa el coche,
## sin costuras entre segmentos ni entre teselas, con materiales por superficie y
## dentro del presupuesto de geometría.

const ROAD_TOLERANCE := 0.03
const MAX_ROAD_TRIANGLES := 20000
const MAX_TERRAIN_TRIANGLES := 160000

func _init() -> void:
	var scene := Node3D.new()
	get_root().add_child(scene)
	current_scene = scene
	var route := RallyRoute.new()
	scene.add_child(route)
	await process_frame
	var world := RallyWorld3D.attach(route)
	var data := route.data
	assert(world.tiles.near_tiles().size() > 100)
	for t in world.tiles.near_tiles():
		assert(int(world.tiles.near_owner[t]) >= 0 and int(world.tiles.near_owner[t]) < data.segments.size())

	world.build_base()
	assert(world.stats.base_triangles > 0 and world.has_node("Rivers"))

	# Pueblo (adoquín), dos segmentos seguidos, túnel y puente.
	var tunnel_seg := _segment_at(data, 13600.0)
	var bridge_seg := _segment_at(data, 17560.0)
	for s in [0, 1, tunnel_seg, bridge_seg]:
		world.build_segment(s)
	await process_frame

	# Materiales por superficie y estructuras.
	var seg0 := _surfaces(world.build_segment(0).get_node("Road/Road") as MeshInstance3D)
	var seg1 := _surfaces(world.build_segment(1).get_node("Road/Road") as MeshInstance3D)
	assert("road_cobblestone" in seg0 or "road_cobblestone" in seg1, "falta el adoquín del pueblo")
	assert("road_asphalt" in seg0 and "shoulder" in seg0)
	assert(world.build_segment(bridge_seg).has_node("Road/Structures"), "falta el puente")
	var tunnel := world.build_segment(tunnel_seg)
	assert(tunnel.has_node("Road/Structures") and tunnel.get_node("Road").get_child_count() > 4, "falta el túnel o sus luces")

	# La calzada dibujada coincide con la que pisa el coche.
	var worst := 0.0
	var checked := 0
	for s in [0, 1, tunnel_seg, bridge_seg]:
		var mi := world.build_segment(s).get_node("Road/Road") as MeshInstance3D
		for surface in range(mi.mesh.get_surface_count()):
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for k in range(0, idx.size(), 3):
				var c := (verts[idx[k]] + verts[idx[k + 1]] + verts[idx[k + 2]]) / 3.0 + mi.global_position
				var h := route.get_drivable_surface_height(c + Vector3.UP * 0.5)
				worst = maxf(worst, absf(h - c.y))
				checked += 1
	assert(checked > 500)
	assert(worst < ROAD_TOLERANCE, "la calzada dibujada se separa de la física: %.3f m" % worst)

	# Sin costura entre segmentos: los vértices del arranque del segmento 1 están en el 0.
	var r0 := RallyRoadBuilder3D.sample_range(data, float(data.segments[0].start), float(data.segments[0].end))
	var r1 := RallyRoadBuilder3D.sample_range(data, float(data.segments[1].start), float(data.segments[1].end))
	assert(r0.y == r1.x, "los segmentos no comparten la muestra del borde")
	var boundary := data.positions[r1.x]
	var along := (data.positions[r1.x + 1] - boundary).normalized()
	var end0 := _global_vertices(world.build_segment(0), boundary, along)
	var start1 := _global_vertices(world.build_segment(1), boundary, along)
	assert(start1.size() >= 4, "%d" % start1.size())
	for v in start1:
		var found := false
		for w in end0:
			if v.distance_to(w) < 0.001:
				found = true
				break
		assert(found, "costura entre segmentos en %s" % v)

	# Sin costura entre teselas: el borde común tiene las mismas alturas.
	var tiles := world.tiles
	var a_tile: Vector2i = tiles.tiles_of_segment(0)[0]
	var b_tile := a_tile + Vector2i(1, 0)
	var edge_x := float(b_tile.x) * RallyTerrainTiles3D.TILE
	var a_edge := _edge_heights(tiles.build_tile(a_tile, RallyTerrainTiles3D.HIGH_STEP), edge_x)
	var b_edge := _edge_heights(tiles.build_tile(b_tile, RallyTerrainTiles3D.HIGH_STEP), edge_x)
	assert(a_edge.size() >= 60 and a_edge.size() == b_edge.size(), "%d %d" % [a_edge.size(), b_edge.size()])
	for z: float in a_edge:
		assert(b_edge.has(z) and absf(float(a_edge[z]) - float(b_edge[z])) < 0.0001, "costura entre teselas en z=%s" % z)

	# Bajo la calzada, el terreno queda por debajo (no la atraviesa).
	for d in range(20, 1000, 40):
		var p: Vector3 = data.sample_at(float(d)).point
		assert(tiles.mesh_height(p.x, p.z, RallyTerrainTiles3D.ROAD_DROP) < p.y - 0.3)

	# Presupuesto por segmento y LOD medido desde cada pieza.
	for s: int in world.stats.segments:
		var st: Dictionary = world.stats.segments[s]
		assert(int(st.road_triangles) < MAX_ROAD_TRIANGLES, "segmento %d: %s" % [s, st])
		assert(int(st.terrain_triangles) < MAX_TERRAIN_TRIANGLES, "segmento %d: %s" % [s, st])
	for child in world.build_segment(0).get_children():
		if child.name.begins_with("High_"):
			assert(not (child as Node3D).position.is_zero_approx())

	# Liberar un segmento devuelve el terreno de poco detalle.
	world.free_segment(1)
	await process_frame
	assert(not world.is_segment_built(1))
	for t in tiles.tiles_of_segment(1):
		assert((world.get_node("Terrain/Low_%d_%d" % [t.x, t.y]) as MeshInstance3D).visibility_range_begin == 0.0)

	var s0: Dictionary = world.stats.segments[0]
	print("HGE_RALLY_WORLD_SMOKE_OK base_ms=", snappedf(world.stats.base_ms, 1.0),
		" base_triangles=", world.stats.base_triangles, " near_tiles=", tiles.near_tiles().size(),
		" seg0_ms=", snappedf(float(s0.ms), 1.0), " seg0_road=", s0.road_triangles, " seg0_terrain=", s0.terrain_triangles,
		" road_error=", snappedf(worst, 0.001), " checked=", checked)
	scene.queue_free()
	await process_frame
	quit(0)

func _segment_at(data: RallyRouteData, d: float) -> int:
	for s in data.segments:
		if d <= float(s.end):
			return int(s.index)
	return data.segments.size() - 1

func _surfaces(mi: MeshInstance3D) -> Array[String]:
	var out: Array[String] = []
	for i in range(mi.mesh.get_surface_count()):
		out.append(mi.mesh.surface_get_name(i))
	return out

## Vértices de la calzada en la sección transversal que pasa por `at`.
func _global_vertices(segment: Node3D, at: Vector3, along: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var mi := segment.get_node("Road/Road") as MeshInstance3D
	for surface in range(mi.mesh.get_surface_count()):
		for v: Vector3 in mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var g := v + mi.global_position
			if absf((g - at).dot(along)) < 0.05 and g.distance_to(at) < 12.0:
				out.append(g)
	return out

## Alturas de los vértices de la superficie (sin faldones) sobre la línea x = edge_x.
func _edge_heights(mesh: ArrayMesh, edge_x: float) -> Dictionary:
	var out := {}
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(verts.size()):
		# Las mallas sueltas de build_tile no llevan desplazamiento.
		if absf(verts[i].x - edge_x) < 0.001 and normals[i].y > 0.05:
			var z := snappedf(verts[i].z, 0.01)
			if not out.has(z) or verts[i].y > float(out[z]):
				out[z] = verts[i].y
	return out
