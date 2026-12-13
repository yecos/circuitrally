class_name RallyTerrainTiles3D
extends RefCounted
## Teselas de terreno alineadas con el mundo. Dos teselas vecinas del mismo detalle
## calculan las mismas alturas y normales en su borde común: no hay costuras. Entre
## detalles distintos, un faldón vertical tapa las grietas.
##
## - Cercanas (a menos de NEAR_RADIUS de la ruta): detalle alto, 4 m, se construyen
##   con su segmento; y detalle bajo, 32 m, que se ve de lejos.
## - Lejanas: 64 m, agrupadas en bloques, siempre visibles.

const TILE := 256.0
const HIGH_STEP := 4.0
const LOW_STEP := 32.0
const FAR_STEP := 64.0
const FAR_BLOCK := 4
const NEAR_RADIUS := 300.0
const MARGIN := 1500.0
## Bajo la calzada el terreno se hunde para que no la atraviese entre vértices.
const ROAD_DROP := 0.6
## Ancho de la franja de transición que cubre la unión (RallyRoadBuilder3D.VERGE_OFFSETS).
const VERGE_REACH := 6.6
const SKIRT_HIGH := 6.0
const SKIRT_LOW := 30.0
## Distancia a la que se pasa del detalle alto al bajo (rango de visibilidad).
const HIGH_RANGE := 900.0
const HORIZON_EXTENT := 6144.0
const HORIZON_PATCH := 2048.0
const HORIZON_STEP := 128.0

var route: RallyRoute
var data: RallyRouteData
var terrain: RallyTerrain
var origin := Vector2i.ZERO
var count := Vector2i.ZERO
## Tesela cercana -> segmento al que pertenece.
var near_owner := {}
var portals: Array[Dictionary] = []
var relief_noise := FastNoiseLite.new()
var range_noise := FastNoiseLite.new()
var ridge_noise := FastNoiseLite.new()

static func create(rally_route: RallyRoute) -> RallyTerrainTiles3D:
	var tiles := RallyTerrainTiles3D.new()
	tiles.route = rally_route
	tiles.data = rally_route.data
	tiles.terrain = rally_route.terrain
	tiles.relief_noise.seed = rally_route.data.world_seed+91
	tiles.relief_noise.frequency = 0.12
	tiles.range_noise.seed = rally_route.data.world_seed+149
	tiles.range_noise.frequency = 0.00065
	tiles.range_noise.fractal_octaves = 4
	tiles.ridge_noise.seed = rally_route.data.world_seed+251
	# La malla lejana tiene un vértice cada 64-128 m: más detalle haría agujas.
	tiles.ridge_noise.frequency = 0.0011
	tiles.ridge_noise.fractal_octaves = 2
	tiles.ridge_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	tiles._layout()
	return tiles

func _layout() -> void:
	var box := data.bounds()
	origin = Vector2i(floori((box.position.x - MARGIN) / TILE), floori((box.position.z - MARGIN) / TILE))
	var last := Vector2i(ceili((box.end.x + MARGIN) / TILE), ceili((box.end.z + MARGIN) / TILE))
	count = last - origin
	# Teselas cercanas: alguna muestra de la ruta a menos de NEAR_RADIUS de la tesela.
	var best := {}
	for i in range(0, data.sample_count(), 4):
		var p := data.positions[i]
		var t0 := Vector2i(floori((p.x - NEAR_RADIUS) / TILE), floori((p.z - NEAR_RADIUS) / TILE))
		var t1 := Vector2i(floori((p.x + NEAR_RADIUS) / TILE), floori((p.z + NEAR_RADIUS) / TILE))
		for tx in range(t0.x, t1.x + 1):
			for tz in range(t0.y, t1.y + 1):
				var t := Vector2i(tx, tz)
				var rect := Rect2(Vector2(tx, tz) * TILE, Vector2.ONE * TILE)
				var dist := _rect_distance(rect, Vector2(p.x, p.z))
				if dist > NEAR_RADIUS:
					continue
				# Dueña: el segmento cuya ruta pasa más cerca del centro de la tesela.
				var center_d := Vector2(p.x, p.z).distance_to(rect.get_center())
				if not best.has(t) or center_d < float(best[t].x):
					best[t] = Vector2(center_d, data.distances[i])
	for t: Vector2i in best:
		near_owner[t] = _segment_at(float(best[t].y))
	# Bocas de túnel: la malla de terreno se abre delante de ellas.
	for e in data.events:
		if e.type != "tunnel":
			continue
		for end_info: Array in [[float(e.start), 1.0], [float(e.end), -1.0]]:
			var f := data.sample_at(end_info[0])
			var fwd := Vector3((f.forward as Vector3).x, 0.0, (f.forward as Vector3).z).normalized()
			portals.append({"point": f.point, "inward": fwd * float(end_info[1]),
				"right": Vector3(-fwd.z, 0.0, fwd.x), "half": float(f.width) * 0.5 + RallyRoute.SHOULDER + 1.5})

static func _rect_distance(rect: Rect2, p: Vector2) -> float:
	var q := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
	return q.distance_to(p)

func _segment_at(distance: float) -> int:
	for s in data.segments:
		if distance <= float(s.end):
			return int(s.index)
	return int(data.segments.back().index)

## Teselas cercanas de un segmento.
func tiles_of_segment(segment: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: Vector2i in near_owner:
		if int(near_owner[t]) == segment:
			out.append(t)
	out.sort()
	return out

## Centro de una tesela a la altura del terreno (posición del nodo de su malla).
func tile_center(tile: Vector2i) -> Vector3:
	var x := (float(tile.x) + 0.5) * TILE
	var z := (float(tile.y) + 0.5) * TILE
	return Vector3(x, terrain.height_at(x, z), z)

func near_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(near_owner.keys())
	out.sort()
	return out

## Bloques de teselas lejanas (esquina de bloque -> lista de teselas).
func far_blocks() -> Dictionary:
	var blocks := {}
	for tx in range(origin.x, origin.x + count.x):
		for tz in range(origin.y, origin.y + count.y):
			var t := Vector2i(tx, tz)
			if near_owner.has(t):
				continue
			var b := Vector2i(floori(float(tx) / FAR_BLOCK), floori(float(tz) / FAR_BLOCK))
			if not blocks.has(b):
				blocks[b] = []
			blocks[b].append(t)
	return blocks

# --- Alturas ------------------------------------------------------------------

## Altura de la malla: el terreno, hundido bajo cualquier calzada y, junto a ella,
## rebajado hasta el nivel del borde. Así ningún triángulo de 4 m asoma por encima
## del arcén ni de la franja de transición (RallyRoadBuilder3D), que dibujan el
## terreno exacto en esa banda.
func mesh_height(x: float, z: float, drop: float) -> float:
	var s := terrain.sample(x, z)
	var h := float(s.height)
	if bool(s.road):
		return h - drop
	if float(s.edge_out) < VERGE_REACH:
		return minf(h, float(s.edge_height) - drop)
	if not bool(s.on_platform) and float(s.edge_out)>VERGE_REACH+4.0:
		var blend := smoothstep(VERGE_REACH+4.0,VERGE_REACH+18.0,float(s.edge_out))
		h += relief_noise.get_noise_2d(x,z)*0.95*blend
	# Distant silhouette only. Fade from the route's conservative distance grid;
	# use the same function on every LOD to preserve shared vertices.
	if not bool(s.on_platform):
		var remote := terrain._field(terrain._road_distance,x,z)
		var blend_far := smoothstep(550.0,1650.0,remote)
		if blend_far>0.0:
			blend_far*=smoothstep(-25.0,-1.0,h-float(s.natural))
			var mass := smoothstep(-0.22,0.54,range_noise.get_noise_2d(x,z))
			var ridge := clampf((ridge_noise.get_noise_2d(x,z)+1.0)*0.5,0.0,1.0)
			h += blend_far*(mass*mass*330.0 + mass*ridge*ridge*150.0)
	return h

## Rejilla de alturas de un parche cuadrado con un anillo extra para las normales.
func _heights(x0: float, z0: float, n: int, step: float, drop: float) -> PackedFloat32Array:
	var side := n + 3
	var out := PackedFloat32Array()
	out.resize(side * side)
	for iz in range(side):
		for ix in range(side):
			out[iz * side + ix] = mesh_height(x0 + (ix - 1) * step, z0 + (iz - 1) * step, drop)
	return out

# --- Mallas -------------------------------------------------------------------

func build_tile(tile: Vector2i, step: float) -> ArrayMesh:
	var batch := RallyMeshBatch3D.new()
	add_tile(batch, tile, step)
	return batch.commit()

func add_tile(batch: RallyMeshBatch3D, tile: Vector2i, step: float) -> void:
	var high := step <= HIGH_STEP
	add_patch(batch, float(tile.x) * TILE, float(tile.y) * TILE, TILE, step,
		ROAD_DROP if high else ROAD_DROP * 2.5, SKIRT_HIGH if high else SKIRT_LOW,
		high and not portals.is_empty() and _near_portal(tile))

## Horizonte: anillo de montañas de poco detalle alrededor del mapa, hasta
## HORIZON_EXTENT más allá de las teselas.
func add_horizon(batch: RallyMeshBatch3D) -> void:
	var inner := Rect2(Vector2(origin) * TILE, Vector2(count) * TILE)
	var outer := inner.grow(HORIZON_EXTENT)
	var x := outer.position.x
	while x < outer.end.x:
		var z := outer.position.y
		while z < outer.end.y:
			var patch := Rect2(x, z, HORIZON_PATCH, HORIZON_PATCH)
			if not patch.intersects(inner):
				add_patch(batch, x, z, HORIZON_PATCH, HORIZON_STEP, 0.0, SKIRT_LOW * 3.0, false)
			elif not inner.encloses(patch):
				# Borde del mapa: parches de una tesela para no solaparse con el terreno.
				for sx in range(int(HORIZON_PATCH / TILE)):
					for sz in range(int(HORIZON_PATCH / TILE)):
						var small := Rect2(x + sx * TILE, z + sz * TILE, TILE, TILE)
						if not small.intersects(inner):
							add_patch(batch, small.position.x, small.position.y, TILE, TILE * 0.5, 0.0, SKIRT_LOW * 3.0, false)
			z += HORIZON_PATCH
		x += HORIZON_PATCH

func add_patch(batch: RallyMeshBatch3D, x0: float, z0: float, size: float, step: float,
		drop: float, skirt: float, check_portals: bool) -> void:
	var n := int(size / step)
	var side := n + 3
	var heights := _heights(x0, z0, n, step, drop)
	var material := RallyMaterials3D.terrain()
	var pos := func(ix: int, iz: int) -> Vector3:
		return Vector3(x0 + ix * step, heights[(iz + 1) * side + ix + 1], z0 + iz * step)
	var nor := func(ix: int, iz: int) -> Vector3:
		var hx: float = heights[(iz + 1) * side + ix + 2] - heights[(iz + 1) * side + ix]
		var hz: float = heights[(iz + 2) * side + ix + 1] - heights[iz * side + ix + 1]
		return Vector3(-hx, 2.0 * step, -hz).normalized()
	for iz in range(n):
		for ix in range(n):
			var a: Vector3 = pos.call(ix, iz)
			var b: Vector3 = pos.call(ix + 1, iz)
			var c: Vector3 = pos.call(ix + 1, iz + 1)
			var d: Vector3 = pos.call(ix, iz + 1)
			if check_portals and _in_portal((a + c) * 0.5):
				continue
			batch.quad("terrain", material, a, b, c, d,
				nor.call(ix, iz), nor.call(ix + 1, iz), nor.call(ix + 1, iz + 1), nor.call(ix, iz + 1),
				Vector2(a.x, a.z) * 0.01, Vector2(b.x, b.z) * 0.01, Vector2(c.x, c.z) * 0.01, Vector2(d.x, d.z) * 0.01)
	# Faldones en los cuatro bordes, hacia fuera.
	for k in range(n):
		_skirt(batch, material, pos.call(k, 0), pos.call(k + 1, 0), Vector3.FORWARD, skirt)
		_skirt(batch, material, pos.call(k, n), pos.call(k + 1, n), Vector3.BACK, skirt)
		_skirt(batch, material, pos.call(0, k), pos.call(0, k + 1), Vector3.LEFT, skirt)
		_skirt(batch, material, pos.call(n, k), pos.call(n, k + 1), Vector3.RIGHT, skirt)

func _skirt(batch: RallyMeshBatch3D, material: Material, a: Vector3, b: Vector3, out: Vector3, depth: float) -> void:
	batch.flat_quad("terrain", material, a, b, b + Vector3.DOWN * depth, a + Vector3.DOWN * depth, out)

func _near_portal(tile: Vector2i) -> bool:
	var rect := Rect2(Vector2(tile) * TILE, Vector2.ONE * TILE).grow(20.0)
	for p in portals:
		var q: Vector3 = p.point
		if rect.has_point(Vector2(q.x, q.z)):
			return true
	return false

func _in_portal(c: Vector3) -> bool:
	for p in portals:
		var rel := c - (p.point as Vector3)
		rel.y = 0.0
		var along := rel.dot(p.inward)
		if along < -4.0 or along > 6.0:
			continue
		if absf(rel.dot(p.right)) <= float(p.half):
			return true
	return false
