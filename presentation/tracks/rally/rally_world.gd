class_name RallyWorld3D
extends Node3D
## Aspecto de una ruta de rally: terreno por teselas, carretera por segmentos de
## ~500 m y ríos. build_base() construye lo que se ve siempre (terreno lejano, poco
## detalle cerca de la ruta y ríos). build_segment() añade la carretera y el terreno
## detallado de un segmento; free_segment() los retira. La carga por distancia es
## de RALLY-05 (#44): aquí solo están las piezas.
##
## Solo visual. Lee la ruta (RallyRoute) y no crea colisiones.

## La carretera se deja de dibujar más allá de esta distancia.
const ROAD_RANGE := 2500.0
const LINES_RANGE := 450.0
const RANGE_MARGIN := 40.0

var route: RallyRoute
## Coloca los recursos del catálogo (RALLY-08) en cada segmento.
var with_props := true
var tiles: RallyTerrainTiles3D
var _segments := {}
var _low := {}
var stats := {"base_ms": 0.0, "far_blocks": 0, "low_tiles": 0, "base_triangles": 0, "segments": {}}

static func attach(rally_route: RallyRoute) -> RallyWorld3D:
	var world := RallyWorld3D.new()
	world.name = "RallyWorld"
	world.route = rally_route
	world.tiles = RallyTerrainTiles3D.create(rally_route)
	rally_route.add_child(world)
	return world

func _exit_tree() -> void:
	RallyMaterials3D.clear()
	RallyAssetCatalog.clear()

func segment_count() -> int:
	return route.data.segments.size()

func is_segment_built(index: int) -> bool:
	return _segments.has(index)

# --- Base ---------------------------------------------------------------------

func build_base() -> void:
	for ground: ShaderMaterial in [RallyMaterials3D.terrain(), RallyMaterials3D.verge(), RallyMaterials3D.shoulder()]:
		ground.set_shader_parameter("base_altitude", route.data.base_altitude)
	var started := Time.get_ticks_usec()
	var terrain_root := Node3D.new()
	terrain_root.name = "Terrain"
	add_child(terrain_root)
	var triangles := 0
	var blocks := tiles.far_blocks()
	for b: Vector2i in blocks:
		var batch := RallyMeshBatch3D.new()
		for t: Vector2i in blocks[b]:
			tiles.add_tile(batch, t, RallyTerrainTiles3D.FAR_STEP)
		triangles += batch.triangles
		terrain_root.add_child(_instance("Far_%d_%d" % [b.x, b.y], batch.commit()))
	var horizon := RallyMeshBatch3D.new()
	tiles.add_horizon(horizon)
	triangles += horizon.triangles
	var horizon_mi := _instance("Horizon", horizon.commit())
	horizon_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(horizon_mi)
	for t in tiles.near_tiles():
		var batch := RallyMeshBatch3D.new()
		batch.offset = tiles.tile_center(t)
		tiles.add_tile(batch, t, RallyTerrainTiles3D.LOW_STEP)
		triangles += batch.triangles
		var mi := _instance("Low_%d_%d" % [t.x, t.y], batch.commit(), batch.offset)
		terrain_root.add_child(mi)
		_low[t] = mi
	var water := _build_rivers()
	if water:
		add_child(water)
	stats.base_ms = (Time.get_ticks_usec() - started) / 1000.0
	stats.far_blocks = blocks.size()
	stats.low_tiles = _low.size()
	stats.base_triangles = triangles

func _build_rivers() -> MeshInstance3D:
	var batch := RallyMeshBatch3D.new()
	var material := RallyMaterials3D.water()
	for river in route.terrain.rivers:
		var pts: PackedVector2Array = river.points
		var bed: PackedFloat32Array = river.bed
		var half := float(river.half_width) + 2.0
		for i in range(pts.size() - 1):
			var dir0 := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var dir1 := (pts[mini(i + 2, pts.size() - 1)] - pts[i]).normalized()
			var side0 := Vector2(-dir0.y, dir0.x) * half
			var side1 := Vector2(-dir1.y, dir1.x) * half
			var y0 := bed[i] + 1.0
			var y1 := bed[i + 1] + 1.0
			batch.flat_quad("water", material,
				Vector3(pts[i].x - side0.x, y0, pts[i].y - side0.y), Vector3(pts[i].x + side0.x, y0, pts[i].y + side0.y),
				Vector3(pts[i + 1].x + side1.x, y1, pts[i + 1].y + side1.y), Vector3(pts[i + 1].x - side1.x, y1, pts[i + 1].y - side1.y),
				Vector3.UP)
	if batch.is_empty():
		return null
	var mi := _instance("Rivers", batch.commit())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# --- Segmentos ----------------------------------------------------------------

func build_segment(index: int) -> Node3D:
	if _segments.has(index):
		return _segments[index]
	return commit_segment(prepare_segment(index))

## Calcula las mallas de un segmento sin tocar el árbol de escena. Se puede llamar
## desde un hilo después de prepare_threads().
func prepare_segment(index: int) -> Dictionary:
	var started := Time.get_ticks_usec()
	var seg: Dictionary = route.data.segments[index]
	var road := RallyRoadBuilder3D.prepare(route, float(seg.start), float(seg.end))
	var road_ms := (Time.get_ticks_usec() - started) / 1000.0
	var tile_meshes: Array = []
	var terrain_triangles := 0
	for t in tiles.tiles_of_segment(index):
		var batch := RallyMeshBatch3D.new()
		batch.offset = tiles.tile_center(t)
		tiles.add_tile(batch, t, RallyTerrainTiles3D.HIGH_STEP)
		terrain_triangles += batch.triangles
		tile_meshes.append([t, batch.commit(), batch.offset])
	var props_started := Time.get_ticks_usec()
	var props := RallyScatter3D.prepare(route, index) if with_props else {}
	var props_ms := (Time.get_ticks_usec() - props_started) / 1000.0
	return {"index": index, "road": road, "tiles": tile_meshes, "road_ms": road_ms,
		"props": props, "props_ms": props_ms,
		"ms": (Time.get_ticks_usec() - started) / 1000.0, "terrain_triangles": terrain_triangles}

## Deja listo lo que comparten los hilos: materiales e índice espacial de la ruta.
func prepare_threads() -> void:
	RallyMaterials3D.warm_up()
	RallyAssetCatalog.warm_up()
	route.data.closest_distance(route.data.positions[0])

## Monta en el árbol un segmento preparado (hilo principal). Rápido: solo crea nodos.
func commit_segment(prepared: Dictionary) -> Node3D:
	var index := int(prepared.index)
	if _segments.has(index):
		return _segments[index]
	var started := Time.get_ticks_usec()
	var node := Node3D.new()
	node.name = "Segment_%02d" % index
	var road := RallyRoadBuilder3D.make_node(prepared.road)
	road.name = "Road"
	for child in road.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).visibility_range_end = LINES_RANGE if child.name == "Lines" else ROAD_RANGE
	node.add_child(road)
	for entry: Array in prepared.tiles:
		var t: Vector2i = entry[0]
		var mi := _instance("High_%d_%d" % [t.x, t.y], entry[1], entry[2])
		mi.visibility_range_end = RallyTerrainTiles3D.HIGH_RANGE + RANGE_MARGIN
		mi.visibility_range_end_margin = RANGE_MARGIN
		node.add_child(mi)
		if _low.has(t):
			var low: MeshInstance3D = _low[t]
			low.visibility_range_begin = RallyTerrainTiles3D.HIGH_RANGE
			low.visibility_range_begin_margin = RANGE_MARGIN
	if not (prepared.props as Dictionary).is_empty():
		node.add_child(RallyScatter3D.make_node(prepared.props))
	add_child(node)
	_segments[index] = node
	stats.segments[index] = {
		"ms": float(prepared.ms),
		"road_ms": float(prepared.road_ms),
		"commit_ms": (Time.get_ticks_usec() - started) / 1000.0,
		"road_triangles": int(prepared.road.triangles),
		"terrain_tiles": prepared.tiles.size(),
		"terrain_triangles": int(prepared.terrain_triangles),
		"props_ms": float(prepared.props_ms),
		"props": int((prepared.props as Dictionary).get("instances", 0)),
	}
	return node

func free_segment(index: int) -> void:
	if not _segments.has(index):
		return
	for t in tiles.tiles_of_segment(index):
		if _low.has(t):
			(_low[t] as MeshInstance3D).visibility_range_begin = 0.0
	(_segments[index] as Node3D).queue_free()
	_segments.erase(index)

func _instance(node_name: String, mesh: ArrayMesh, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = at
	mi.mesh = mesh
	return mi
