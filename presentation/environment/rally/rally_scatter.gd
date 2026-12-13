class_name RallyScatter3D
extends RefCounted
## Coloca los recursos de RallyAssetCatalog a lo largo de un segmento de la ruta
## (RALLY-08, #47): vegetación y rocas por bioma, guardarraíles, muros, señales,
## hitos, postes, público, casas del pueblo, pórticos y los edificios de cada
## plataforma del terreno.
##
## Es determinista: la misma ruta y el mismo segmento dan siempre las mismas
## posiciones. prepare() solo calcula datos y se puede llamar desde un hilo;
## make_node() crea los MultiMeshInstance3D en el hilo principal.
##
## Solo visual: no crea colisiones. Los recursos que deben frenar al coche
## (guardarraíles, muros) los añade gameplay en RALLY-04B (#43).

## Lado de celda de los grupos MultiMesh. La distancia de dibujo se mide desde el
## centro de cada celda, por eso los recursos pequeños usan celdas pequeñas.
const SMALL_CELL := 128.0
const LARGE_CELL := 256.0
const LARGE_RANGE := 600.0
const LINEAR_STEP := 4.0
const VEGETATION_STEP := 6.0
const VEGETATION_PER_SIDE := 3
const VEGETATION_REACH := 130.0
const POLE_SPACING := 50.0
const SPECTATOR_SPACING := 10.0
const HOUSE_SPACING := 15.0
const LAMP_SPACING := 25.0
## Por encima de esta altitud manda el páramo (m s. n. m.).
const PARAMO_ALTITUDE := 2150.0

## bioma -> [[id, peso], ...]
const VEGETATION := {
	"andean_town": [["pajonal", 5], ["arbusto", 3], ["platanera", 1], ["eucalipto", 1]],
	"coffee_hills": [["cafeto", 9], ["platanera", 3], ["pajonal", 3], ["eucalipto", 1], ["arbusto", 2]],
	"andean_slopes": [["eucalipto", 3], ["arbusto", 4], ["pajonal", 4], ["roca", 2], ["palma_cera", 1]],
	"paramo": [["frailejon", 8], ["pajonal", 6], ["roca", 3], ["arbusto", 1]],
	"canyon": [["roca", 4], ["arbusto", 4], ["pajonal", 3], ["roca_grande", 1], ["eucalipto", 1]],
	"cloud_forest": [["arbol_niebla", 5], ["helecho_arboreo", 4], ["palma_cera", 2], ["arbusto", 3]],
}

var route: RallyRoute
var data: RallyRouteData
var terrain: RallyTerrain
var shoulder := 1.2
var start := 0.0
var end := 0.0
var rng := RandomNumberGenerator.new()
## id -> Array[Transform3D] en coordenadas de la ruta.
var placed := {}

static func prepare(rally_route: RallyRoute, segment_index: int) -> Dictionary:
	var s := RallyScatter3D.new()
	var seg: Dictionary = rally_route.data.segments[segment_index]
	s.route = rally_route
	s.data = rally_route.data
	s.terrain = rally_route.terrain
	s.shoulder = float(s.terrain.cfg.get("shoulder", 1.2))
	s.start = float(seg.start)
	s.end = float(seg.end)
	s.rng.seed = hash([s.data.world_seed, segment_index, "rally_scatter"])
	s._run()
	return s._prepared(segment_index)

func _run() -> void:
	_linear()
	_curve_signs()
	_km_posts()
	_gantries()
	_platforms()
	_vegetation()

# --- Utilidades -----------------------------------------------------------------

## Muestra de la ruta con los vectores horizontales que usa el colocador.
func _frame(d: float) -> Dictionary:
	var f := data.sample_at(d)
	var fwd: Vector3 = f.forward
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	f.flat_forward = flat_fwd
	f.flat_right = Vector3(-flat_fwd.z, 0.0, flat_fwd.x)
	var right: Vector3 = f.right
	f.rise = right.y / maxf(0.001, Vector2(right.x, right.z).length())
	f.edge = float(f.width) * 0.5 + shoulder
	return f

static func _road_point(f: Dictionary, lateral: float) -> Vector3:
	var p: Vector3 = f.point
	var q := p + (f.flat_right as Vector3) * lateral
	q.y = p.y + float(f.rise) * lateral
	return q

static func _has(f: Dictionary, flag: int) -> bool:
	return (int(f.flags) & flag) != 0

static func _over_structure(f: Dictionary) -> bool:
	return _has(f, RallyRouteData.FLAG_BRIDGE) or _has(f, RallyRouteData.FLAG_TUNNEL)

## Coloca un recurso con -Z mirando hacia `facing` (horizontal).
func _place(id: String, at: Vector3, facing: Vector3, scale := 1.0, yaw := 0.0) -> void:
	var dir := Vector3(facing.x, 0.0, facing.z)
	if dir.length() < 0.001:
		dir = Vector3.FORWARD
	var basis := Basis.looking_at(dir.normalized(), Vector3.UP)
	if yaw != 0.0:
		basis = Basis(Vector3.UP, yaw) * basis
	if not placed.has(id):
		placed[id] = []
	(placed[id] as Array).append(Transform3D(basis.scaled(Vector3.ONE * scale), at))

## Punto libre del terreno (no es calzada, plataforma ni río) para un recurso de
## radio `clearance`. Devuelve la muestra o un diccionario vacío.
func _free_ground(x: float, z: float, clearance: float) -> Dictionary:
	var g := terrain.sample(x, z)
	if bool(g.road) or bool(g.on_platform):
		return {}
	if float(g.edge_out) < clearance:
		return {}
	if terrain.water_level_at(x, z) > -INF:
		return {}
	return g

# --- Elementos a lo largo de la calzada ---------------------------------------------

func _linear() -> void:
	var d := ceilf(start / LINEAR_STEP) * LINEAR_STEP
	while d < end:
		var f := _frame(d + LINEAR_STEP * 0.5)
		var structure := _over_structure(f)
		for side: float in [-1.0, 1.0]:
			var left := side < 0.0
			var toward_road: Vector3 = -(f.flat_right as Vector3) * side
			var guard := RallyRouteData.FLAG_GUARD_LEFT if left else RallyRouteData.FLAG_GUARD_RIGHT
			var wall := RallyRouteData.FLAG_WALL_LEFT if left else RallyRouteData.FLAG_WALL_RIGHT
			if not structure and _has(f, guard):
				_place("guardarrail", _road_point(f, side * (float(f.edge) - 0.25)), toward_road)
			elif not structure and _has(f, wall):
				_place("muro_piedra", _road_point(f, side * (float(f.edge) + 0.35)), toward_road)
		if not structure:
			_roadside_every(d, f)
		d += LINEAR_STEP

## Lo que va cada cierta distancia: postes, público, casas y faroles.
func _roadside_every(d: float, f: Dictionary) -> void:
	var urban := _has(f, RallyRouteData.FLAG_URBAN)
	var edge := float(f.edge)
	if fmod(d, POLE_SPACING) < LINEAR_STEP and not urban:
		var blocked := _has(f, RallyRouteData.FLAG_WALL_LEFT) or _has(f, RallyRouteData.FLAG_CLIFF_LEFT) \
			or _has(f, RallyRouteData.FLAG_GUARD_LEFT)
		if not blocked:
			_ground_item("poste_electrico", f, -1.0, edge + 4.0, 0.8)
	if _has(f, RallyRouteData.FLAG_SPECTATORS) and fmod(d, SPECTATOR_SPACING) < LINEAR_STEP:
		for side: float in [-1.0, 1.0]:
			_ground_item("grupo_publico", f, side, edge + 3.5 + rng.randf() * 3.0, 1.0, rng.randf_range(-0.25, 0.25))
	if urban:
		if fmod(d, LAMP_SPACING) < LINEAR_STEP:
			for side: float in [-1.0, 1.0]:
				_ground_item("farol", f, side, edge + 1.0, 0.3)
		if fmod(d, HOUSE_SPACING) < LINEAR_STEP:
			var depth := RallyAssetCatalog.size("casa_colonial").z
			for side: float in [-1.0, 1.0]:
				_ground_item("casa_colonial", f, side, edge + 3.0 + depth * 0.5, depth * 0.5, 0.0, 0.6)

## Recurso de suelo a un lado de la calzada, mirando hacia ella.
func _ground_item(id: String, f: Dictionary, side: float, lateral: float, clearance: float, yaw := 0.0, sink := 0.05) -> bool:
	var p := _road_point(f, side * lateral)
	var g := _free_ground(p.x, p.z, clearance)
	if g.is_empty():
		return false
	p.y = float(g.height) - sink
	_place(id, p, -(f.flat_right as Vector3) * side, 1.0, yaw)
	return true

func _curve_signs() -> void:
	for c in data.curves:
		if not bool(c.get("in_stage", true)) or not (str(c.kind) in ["hairpin", "slow"]):
			continue
		var mid := (float(c.start) + float(c.end)) * 0.5
		if mid < start or mid >= end:
			continue
		var count := 5 if c.kind == "hairpin" else 3
		var outside := -1.0 if c.direction == "right" else 1.0
		for i in count:
			var d := mid + (i - (count - 1) * 0.5) * 9.0
			var f := _frame(d)
			if _over_structure(f):
				continue
			var p := _road_point(f, outside * (float(f.edge) + 1.2))
			var g := terrain.sample(p.x, p.z)
			if bool(g.road) and float(g.edge_out) <= 0.0 and absf(float(g.height) - p.y) > 1.0:
				continue
			p.y = minf(float(g.height), p.y + 0.3) - 0.05
			_place("senal_curva", p, -(f.flat_forward as Vector3))

func _km_posts() -> void:
	var k := int(ceilf(start / 1000.0))
	while k * 1000.0 < end:
		if k > 0:
			var f := _frame(k * 1000.0)
			if not _over_structure(f):
				_ground_item("hito_km", f, 1.0, float(f.edge) + 0.6, 0.2, PI * 0.5)
		k += 1

func _gantries() -> void:
	var at: Array[float] = []
	for s in data.sectors:
		at.append(float(s.start))
	at.append(data.finish_distance)
	for d in at:
		if d < start or d >= end:
			continue
		var f := _frame(maxf(d, 1.0))
		if _over_structure(f):
			continue
		var p: Vector3 = f.point
		_place("portico", p, -(f.flat_forward as Vector3))

# --- Plataformas: pueblo, fincas, miradores y parques ---------------------------------

func _platforms() -> void:
	for pf in terrain.platforms:
		var d := float(pf.distance)
		if d < start or d >= end:
			continue
		var name: String = pf.name
		var axis: Vector2 = pf.axis
		var across := Vector2(-axis.y, axis.x) * float(pf.side)
		var to_road := Vector3(-across.x, 0.0, -across.y)
		var along := Vector3(axis.x, 0.0, axis.y)
		var center := Vector3((pf.center as Vector2).x, float(pf.height), (pf.center as Vector2).y)
		var half_along := float(pf.half_along)
		var half_across := float(pf.half_across)
		var back := -to_road
		if name.begins_with("iglesia"):
			_place("iglesia_colonial", center + back * maxf(0.0, half_across - 14.0), to_road)
		elif name.begins_with("plaza"):
			_place("kiosko_plaza", center, to_road)
			for i in 4:
				var a := TAU * i / 4.0 + PI * 0.25
				var offset := along * cos(a) * 7.0 + back * sin(a) * 7.0
				_place("banca", center + offset, -offset)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					_place("farol", center + along * sx * (half_along - 2.0) + back * sz * (half_across - 2.0), to_road)
			for i in 3:
				_place("casa_colonial", center + back * (half_across - 5.0) + along * (i - 1) * 13.0, to_road)
		elif name.begins_with("casas"):
			var count := int(half_along * 2.0 / 13.0)
			for i in count:
				_place("casa_colonial", center + along * (-half_along + 6.5 + i * 13.0), to_road, 1.0, 0.0)
		elif name.begins_with("finca"):
			_place("casa_finca", center + back * (half_across - 6.0), to_road)
			_place("secadero_cafe", center + back * (half_across - 6.0) + along * (half_along - 7.0), to_road)
			# Cafetal en hileras delante de la casa.
			var rows := int(half_across)
			for r in rows:
				for c in int(half_along * 2.0 / 1.8):
					var p := center - back * (half_across - 2.0 - r * 1.6) + along * (-half_along + 1.0 + c * 1.8)
					if r % 2 == 1:
						p += along * 0.9
					if (p - center).dot(back) > half_across - 14.0:
						continue
					_place("cafeto", p, to_road, rng.randf_range(0.8, 1.15), rng.randf() * TAU)
		elif name.begins_with("mirador"):
			for i in 3:
				_place("banca", center + along * (i - 1) * 3.0 - back * (half_across - 2.0), back)
			_place("farol", center + along * (half_along - 1.5), to_road)
			_place("farol", center - along * (half_along - 1.5), to_road)
			_place("grupo_publico", center + back * 2.0, to_road)
		elif name.begins_with("parque"):
			var count := int(half_along * 2.0 / 9.0)
			for i in count:
				_place("carpa_servicio", center + back * (half_across - 4.0) + along * (-half_along + 4.5 + i * 9.0), to_road)
			_place("grupo_publico", center - back * (half_across - 2.0), back)

# --- Vegetación y rocas ----------------------------------------------------------------

func _vegetation() -> void:
	var d := ceilf(start / VEGETATION_STEP) * VEGETATION_STEP
	var sector := data.sector_at(start)
	while d < end:
		if d >= float(sector.end):
			sector = data.sector_at(d)
		var f := _frame(d)
		var tunnel := _has(f, RallyRouteData.FLAG_TUNNEL)
		var altitude := (f.point as Vector3).y + data.base_altitude
		var mix: Array = VEGETATION["paramo"] if altitude > PARAMO_ALTITUDE else VEGETATION.get(str(sector.biome), VEGETATION["andean_slopes"])
		for side: float in [-1.0, 1.0]:
			for k in VEGETATION_PER_SIDE:
				var lateral := float(f.edge) + 3.0 + VEGETATION_REACH * pow(rng.randf(), 1.7)
				var along := rng.randf_range(-VEGETATION_STEP, VEGETATION_STEP) * 0.5
				var id := _pick(mix)
				var scale := rng.randf_range(0.75, 1.3)
				var yaw := rng.randf() * TAU
				# Sobre un túnel la vegetación va encima de la montaña, no en la boca.
				if tunnel and lateral < float(f.edge) + 20.0:
					continue
				var base := _road_point(f, side * lateral) + (f.flat_forward as Vector3) * along
				var radius := RallyAssetCatalog.size(id).x * 0.5 * scale
				var g := _free_ground(base.x, base.z, radius + 0.5)
				if g.is_empty():
					continue
				# Sin árboles en los taludes y muros de corte: más del 100 % de pendiente.
				var edge_out := float(g.edge_out)
				if edge_out < 30.0 and absf(float(g.height) - float(g.edge_height)) > edge_out * 1.0 + 1.0:
					continue
				base.y = float(g.height) - 0.12 * scale
				_place(id, base, Vector3(cos(yaw), 0.0, sin(yaw)), scale)
		d += VEGETATION_STEP

func _pick(mix: Array) -> String:
	var total := 0
	for entry: Array in mix:
		total += int(entry[1])
	var roll := rng.randi_range(1, total)
	for entry: Array in mix:
		roll -= int(entry[1])
		if roll <= 0:
			return entry[0]
	return mix[0][0]

# --- Salida ----------------------------------------------------------------------------

## Agrupa por recurso y celda. Cada grupo lleva su centro y un búfer MultiMesh
## (12 floats por instancia) relativo a ese centro.
func _prepared(segment_index: int) -> Dictionary:
	var groups: Array = []
	var count := 0
	var ids := placed.keys()
	ids.sort()
	for id: String in ids:
		var cell := LARGE_CELL if RallyAssetCatalog.draw_distance(id) >= LARGE_RANGE else SMALL_CELL
		var cells := {}
		for t: Transform3D in placed[id]:
			var key := Vector2i(floori(t.origin.x / cell), floori(t.origin.z / cell))
			if not cells.has(key):
				cells[key] = []
			(cells[key] as Array).append(t)
		var keys := cells.keys()
		keys.sort()
		for key: Vector2i in keys:
			var list: Array = cells[key]
			var center := Vector3.ZERO
			for t: Transform3D in list:
				center += t.origin
			center /= list.size()
			var buffer := PackedFloat32Array()
			buffer.resize(list.size() * 12)
			var i := 0
			for t: Transform3D in list:
				var b := t.basis
				var o := t.origin - center
				buffer[i] = b.x.x; buffer[i + 1] = b.y.x; buffer[i + 2] = b.z.x; buffer[i + 3] = o.x
				buffer[i + 4] = b.x.y; buffer[i + 5] = b.y.y; buffer[i + 6] = b.z.y; buffer[i + 7] = o.y
				buffer[i + 8] = b.x.z; buffer[i + 9] = b.y.z; buffer[i + 10] = b.z.z; buffer[i + 11] = o.z
				i += 12
			groups.append({"id": id, "center": center, "count": list.size(), "buffer": buffer, "cell": cell})
			count += list.size()
	return {"segment": segment_index, "groups": groups, "instances": count}

## Crea los nodos de un segmento preparado. Hilo principal.
static func make_node(prepared: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Props"
	for group: Dictionary in prepared.groups:
		var id: String = group.id
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = RallyAssetCatalog.mesh(id)
		mm.instance_count = int(group.count)
		mm.buffer = group.buffer
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [id, root.get_child_count()]
		mmi.multimesh = mm
		mmi.position = group.center
		var margin := float(group.cell) * 0.75
		mmi.visibility_range_end = RallyAssetCatalog.draw_distance(id) + margin
		mmi.visibility_range_end_margin = minf(40.0, margin)
		if not RallyAssetCatalog.casts_shadow(id):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	return root
