class_name RallyRoadBuilder3D
extends RefCounted
## Mallas de la carretera de un tramo [start, end] de la ruta: calzada por
## superficie, arcenes, marcas viales, cunetas de transición al terreno, puentes y
## túneles. La calzada sigue exactamente la superficie que pisa el coche
## (RallyRoute.get_drivable_surface_height): mismos puntos, mismo peralte.
## Solo geometría visual: no crea colisiones.

## Bordes de la transición al terreno, en metros desde el borde del arcén.
const VERGE_OFFSETS: Array[float] = [0.0, 0.6, 1.8, 3.4, 5.0, 6.6]
## La transición queda un poco por encima del terreno para tapar la malla de terreno.
const VERGE_LIFT := 0.03
const LINE_LIFT := 0.012
const LINE_WIDTH := 0.12
const LINE_INSET := 0.25
const DASH_PERIOD := 12.0
const DASH_LENGTH := 4.5
## Repetición de la textura de la calzada a lo largo (UV.y = distancia / 5 m).
const UV_METERS := 5.0
const UV_WRAP := 1000.0
const BRIDGE_DEPTH := 1.4
const PARAPET_HEIGHT := 0.95
const PARAPET_WIDTH := 0.3
const PIER_SPACING := 36.0
const TUNNEL_WALL := 4.6
const TUNNEL_MARGIN := 0.4
const PORTAL_WIDTH := 8.0
const PORTAL_HEIGHT := 12.0
const TUNNEL_LIGHT_SPACING := 30.0

var route: RallyRoute
var data: RallyRouteData
var terrain: RallyTerrain
var frames: Array[Dictionary] = []
var batch := RallyMeshBatch3D.new()
var structures := RallyMeshBatch3D.new()
var lines := RallyMeshBatch3D.new()
var verge := RallyMeshBatch3D.new()
var lights: Array[Vector3] = []

## Nodo con las mallas del tramo: Road, Lines, Verge, Structures y luces de túnel.
static func build(rally_route: RallyRoute, start: float, end: float) -> Node3D:
	return make_node(prepare(rally_route, start, end))

## Calcula las mallas sin tocar el árbol de escena: se puede llamar desde un hilo
## (los materiales deben existir ya: RallyMaterials3D.warm_up()).
static func prepare(rally_route: RallyRoute, start: float, end: float) -> Dictionary:
	var builder := RallyRoadBuilder3D.new()
	builder.route = rally_route
	builder.data = rally_route.data
	builder.terrain = rally_route.terrain
	builder._collect(start, end)
	var anchor: Vector3 = builder.frames[0].point
	for b: RallyMeshBatch3D in [builder.batch, builder.structures, builder.lines, builder.verge]:
		b.offset = anchor
	builder._build_road()
	builder._build_lines()
	builder._build_verge()
	builder._build_bridges()
	builder._build_tunnels()
	return builder._prepared()

## Índices de muestra que cubren [start, end], ambos incluidos (las muestras de los
## extremos son compartidas con los tramos vecinos: sin costuras).
static func sample_range(rally_data: RallyRouteData, start: float, end: float) -> Vector2i:
	# Cada borde es la primera muestra en o tras su distancia: el final de un
	# segmento es exactamente el inicio del siguiente.
	var n := rally_data.sample_count()
	var i0 := clampi(rally_data.distances.bsearch(start, true), 0, n - 2)
	var i1 := clampi(rally_data.distances.bsearch(end, true), i0 + 1, n - 1)
	return Vector2i(i0, i1)

func _collect(start: float, end: float) -> void:
	var r := sample_range(data, start, end)
	for i in range(r.x, r.y + 1):
		var f := data.sample_at(data.distances[i])
		f["flags"] = data.flags[i]
		f["surface"] = data.surfaces[data.surface_ids[i]] if not data.surfaces.is_empty() else "asphalt"
		var right: Vector3 = f.right
		f["flat_right"] = Vector3(right.x, 0.0, right.z).normalized()
		f["rise"] = right.y / maxf(0.001, Vector2(right.x, right.z).length())
		f["half"] = float(f.width) * 0.5
		f["edge"] = float(f.width) * 0.5 + RallyRoute.SHOULDER
		frames.append(f)

## Punto de la calzada a una distancia horizontal lateral (positivo, derecha).
static func road_point(f: Dictionary, lateral: float) -> Vector3:
	var p: Vector3 = f.point
	var q := p + (f.flat_right as Vector3) * lateral
	q.y = p.y + float(f.rise) * lateral
	return q

func _v(d: float, base: float) -> float:
	return (d - base) / UV_METERS

# --- Calzada y arcenes --------------------------------------------------------

func _build_road() -> void:
	for k in range(frames.size() - 1):
		var f0 := frames[k]
		var f1 := frames[k + 1]
		var surface_name: String = f0.surface
		var base := floorf(float(f0.distance) / UV_WRAP) * UV_WRAP
		var v0 := _v(float(f0.distance), base)
		var v1 := _v(float(f1.distance), base)
		var n0: Vector3 = f0.normal
		var n1: Vector3 = f1.normal
		var h0 := float(f0.half)
		var h1 := float(f1.half)
		batch.quad("road_" + surface_name, RallyMaterials3D.surface(surface_name),
			road_point(f0, -h0), road_point(f0, h0), road_point(f1, h1), road_point(f1, -h1),
			n0, n0, n1, n1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1))
		# Arcén: grava junto al asfalto; en el pueblo, el mismo adoquín.
		var shoulder_key := "shoulder"
		var shoulder_material := RallyMaterials3D.shoulder()
		if surface_name != "asphalt" or (int(f0.flags) & (RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL)):
			shoulder_key = "road_" + surface_name
			shoulder_material = RallyMaterials3D.surface(surface_name)
		for side: float in [-1.0, 1.0]:
			var e0 := float(f0.edge)
			var e1 := float(f1.edge)
			var u_in := 0.5 + side * 0.5
			var u_out := 0.5 + side * (0.5 + RallyRoute.SHOULDER / maxf(1.0, h0 * 2.0))
			batch.quad(shoulder_key, shoulder_material,
				road_point(f0, side * h0), road_point(f0, side * e0), road_point(f1, side * e1), road_point(f1, side * h1),
				n0, n0, n1, n1, Vector2(u_in, v0), Vector2(u_out, v0), Vector2(u_out, v1), Vector2(u_in, v1))

# --- Marcas viales ------------------------------------------------------------

func _build_lines() -> void:
	var white := RallyMaterials3D.line("white")
	var yellow := RallyMaterials3D.line("yellow")
	for k in range(frames.size() - 1):
		var f0 := frames[k]
		var f1 := frames[k + 1]
		if f0.surface != "asphalt" or f1.surface != "asphalt":
			continue
		for side: float in [-1.0, 1.0]:
			var l0 := side * (float(f0.half) - LINE_INSET)
			var l1 := side * (float(f1.half) - LINE_INSET)
			_line_strip("line_white", white, f0, f1, l0, l1)
		# Línea central amarilla: discontinua donde se puede adelantar, doble continua
		# en el resto (norma colombiana en carretera de montaña).
		if int(f0.flags) & RallyRouteData.FLAG_OVERTAKE:
			var mid := fmod((float(f0.distance) + float(f1.distance)) * 0.5, DASH_PERIOD)
			if mid < DASH_LENGTH:
				_line_strip("line_yellow", yellow, f0, f1, 0.0, 0.0)
		else:
			for offset: float in [-0.085, 0.085]:
				_line_strip("line_yellow", yellow, f0, f1, offset, offset, 0.075)

func _line_strip(key: String, material: Material, f0: Dictionary, f1: Dictionary, l0: float, l1: float, width := LINE_WIDTH) -> void:
	var n0: Vector3 = f0.normal
	var n1: Vector3 = f1.normal
	var w := width * 0.5
	lines.quad(key, material,
		road_point(f0, l0 - w) + n0 * LINE_LIFT, road_point(f0, l0 + w) + n0 * LINE_LIFT,
		road_point(f1, l1 + w) + n1 * LINE_LIFT, road_point(f1, l1 - w) + n1 * LINE_LIFT,
		n0, n0, n1, n1)

# --- Transición al terreno ------------------------------------------------------

## Franja que baja del borde del arcén al terreno exacto. Tapa la unión entre la
## calzada y la malla de terreno, cuyos vértices bajo la calzada se hunden.
func _build_verge() -> void:
	var material := RallyMaterials3D.verge()
	var skip := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		var valid: Array[PackedByteArray] = []
		for f in frames:
			var row := PackedVector3Array()
			var ok := PackedByteArray()
			var on_structure := (int(f.flags) & skip) != 0
			for c in range(VERGE_OFFSETS.size()):
				var lateral := side * (float(f.edge) + VERGE_OFFSETS[c])
				if c == 0:
					row.append(road_point(f, lateral))
					ok.append(0 if on_structure else 1)
					continue
				var q := (f.point as Vector3) + (f.flat_right as Vector3) * lateral
				var s := terrain.sample(q.x, q.z)
				q.y = float(s.height) + VERGE_LIFT
				row.append(q)
				ok.append(0 if on_structure or bool(s.road) else 1)
			rows.append(row)
			valid.append(ok)
		for k in range(rows.size() - 1):
			for c in range(VERGE_OFFSETS.size() - 1):
				if not (valid[k][c] and valid[k][c + 1] and valid[k + 1][c] and valid[k + 1][c + 1]):
					continue
				var u0 := Vector2(VERGE_OFFSETS[c], 0.0)
				var u1 := Vector2(VERGE_OFFSETS[c + 1], 0.0)
				verge.quad("verge", material, rows[k][c], rows[k][c + 1], rows[k + 1][c + 1], rows[k + 1][c],
					_row_normal(rows, k, c), _row_normal(rows, k, c + 1),
					_row_normal(rows, k + 1, c + 1), _row_normal(rows, k + 1, c), u0, u1, u1, u0)

## Normal suave de un vértice de la franja, a partir de sus vecinos.
static func _row_normal(rows: Array[PackedVector3Array], k: int, c: int) -> Vector3:
	var along := rows[mini(k + 1, rows.size() - 1)][c] - rows[maxi(k - 1, 0)][c]
	var across := rows[k][mini(c + 1, rows[k].size() - 1)] - rows[k][maxi(c - 1, 0)]
	var n := across.cross(along)
	if n.length_squared() < 1e-8:
		return Vector3.UP
	n = n.normalized()
	return n if n.y >= 0.0 else -n

# --- Puentes ----------------------------------------------------------------------

func _build_bridges() -> void:
	var concrete := RallyMaterials3D.concrete()
	var next_pier := -INF
	for k in range(frames.size() - 1):
		var f0 := frames[k]
		var f1 := frames[k + 1]
		if not (int(f0.flags) & RallyRouteData.FLAG_BRIDGE and int(f1.flags) & RallyRouteData.FLAG_BRIDGE):
			continue
		var down0 := -(f0.normal as Vector3) * BRIDGE_DEPTH
		var down1 := -(f1.normal as Vector3) * BRIDGE_DEPTH
		var e0 := float(f0.edge)
		var e1 := float(f1.edge)
		# Losa: canto a cada lado y cara inferior.
		var l0 := road_point(f0, -e0)
		var r0 := road_point(f0, e0)
		var l1 := road_point(f1, -e1)
		var r1 := road_point(f1, e1)
		structures.flat_quad("concrete", concrete, l0 + down0, r0 + down0, r1 + down1, l1 + down1, -(f0.normal as Vector3))
		for side: float in [-1.0, 1.0]:
			var out0 := (f0.flat_right as Vector3) * side
			var out1 := (f1.flat_right as Vector3) * side
			var a := road_point(f0, side * e0)
			var b := road_point(f1, side * e1)
			structures.flat_quad("concrete", concrete, a + down0, a, b, b + down1, out0)
			# Pretil de hormigón: cara interior, superior y exterior.
			var up0 := (f0.normal as Vector3) * PARAPET_HEIGHT
			var up1 := (f1.normal as Vector3) * PARAPET_HEIGHT
			var a_in := road_point(f0, side * (e0 - PARAPET_WIDTH))
			var b_in := road_point(f1, side * (e1 - PARAPET_WIDTH))
			structures.flat_quad("concrete", concrete, a_in, a_in + up0, b_in + up1, b_in, -out0)
			structures.flat_quad("concrete", concrete, a_in + up0, a + up0, b + up1, b_in + up1, Vector3.UP)
			structures.flat_quad("concrete", concrete, a + up0, a + down0, b + down1, b + up1, out0)
		# Pilas hasta el fondo del valle.
		var d := float(f0.distance)
		if next_pier == -INF:
			next_pier = d + PIER_SPACING * 0.5
		if d >= next_pier:
			next_pier = d + PIER_SPACING
			_pier(f0, concrete)

func _pier(f: Dictionary, material: Material) -> void:
	var p: Vector3 = f.point
	var top := p.y - BRIDGE_DEPTH
	var ground := terrain.height_at(p.x, p.z) - 1.5
	if top - ground < 2.0:
		return
	var fwd := Vector3((f.forward as Vector3).x, 0.0, (f.forward as Vector3).z).normalized()
	var right: Vector3 = f.flat_right
	var hw := float(f.half) * 0.55
	var hd := 1.0
	var corners: Array[Vector3] = [
		p - right * hw - fwd * hd, p + right * hw - fwd * hd, p + right * hw + fwd * hd, p - right * hw + fwd * hd]
	for c in range(4):
		var a := corners[c]
		var b := corners[(c + 1) % 4]
		var out := ((a + b) * 0.5 - p)
		out.y = 0.0
		structures.flat_quad("concrete", material,
			Vector3(a.x, ground, a.z), Vector3(b.x, ground, b.z), Vector3(b.x, top, b.z), Vector3(a.x, top, a.z), out.normalized())

# --- Túneles ----------------------------------------------------------------------

## Perfil del túnel (lateral, altura) de un hastial al otro, pasando por la clave.
static func tunnel_profile(edge: float) -> PackedVector2Array:
	var half := edge + TUNNEL_MARGIN
	var crown := half * 0.6
	var out := PackedVector2Array([Vector2(-half, -0.3), Vector2(-half, TUNNEL_WALL)])
	for i in range(1, 8):
		var a := PI * (1.0 - float(i) / 8.0)
		out.append(Vector2(cos(a) * half, TUNNEL_WALL + sin(a) * crown))
	out.append(Vector2(half, TUNNEL_WALL))
	out.append(Vector2(half, -0.3))
	return out

func _tunnel_point(f: Dictionary, q: Vector2) -> Vector3:
	var base := road_point(f, clampf(q.x, -float(f.edge), float(f.edge)))
	var p := (f.point as Vector3) + (f.flat_right as Vector3) * q.x
	p.y = base.y + q.y
	return p

func _build_tunnels() -> void:
	var concrete := RallyMaterials3D.concrete()
	var light_material := RallyMaterials3D.tunnel_light()
	var next_light := -INF
	for k in range(frames.size() - 1):
		var f0 := frames[k]
		var f1 := frames[k + 1]
		var in0 := (int(f0.flags) & RallyRouteData.FLAG_TUNNEL) != 0
		var in1 := (int(f1.flags) & RallyRouteData.FLAG_TUNNEL) != 0
		if in0 and not in1:
			_portal(f0, 1.0, concrete)
		if in1 and not in0:
			_portal(f1, -1.0, concrete)
		if not (in0 and in1):
			continue
		var p0 := tunnel_profile(float(f0.edge))
		var p1 := tunnel_profile(float(f1.edge))
		for j in range(p0.size() - 1):
			var a := _tunnel_point(f0, p0[j])
			var b := _tunnel_point(f0, p0[j + 1])
			var c := _tunnel_point(f1, p1[j + 1])
			var d := _tunnel_point(f1, p1[j])
			# Hacia dentro del túnel.
			var mid := (p0[j] + p0[j + 1]) * 0.5
			var inward := -((f0.flat_right as Vector3) * mid.x + Vector3.UP * (mid.y - TUNNEL_WALL * 0.5)).normalized()
			structures.flat_quad("concrete", concrete, a, b, c, d, inward)
		# Banda de luz en la clave y luces cada 30 m.
		var top0 := _tunnel_point(f0, Vector2(0.0, TUNNEL_WALL + (float(f0.edge) + TUNNEL_MARGIN) * 0.6 - 0.05))
		var top1 := _tunnel_point(f1, Vector2(0.0, TUNNEL_WALL + (float(f1.edge) + TUNNEL_MARGIN) * 0.6 - 0.05))
		var r0 := (f0.flat_right as Vector3) * 0.18
		var r1 := (f1.flat_right as Vector3) * 0.18
		structures.flat_quad("tunnel_light", light_material, top0 - r0, top0 + r0, top1 + r1, top1 - r1, Vector3.DOWN)
		var d := float(f0.distance)
		if next_light == -INF:
			next_light = d + 6.0
		if d >= next_light:
			next_light = d + TUNNEL_LIGHT_SPACING
			lights.append(top0 + Vector3.DOWN * 0.6)

## Fachada de la boca: muro de hormigón con el hueco del perfil. outward: +1 si la
## boca mira hacia delante (salida del túnel), -1 si mira hacia atrás (entrada).
func _portal(f: Dictionary, outward: float, material: Material) -> void:
	var profile := tunnel_profile(float(f.edge))
	var half := float(f.edge) + PORTAL_WIDTH
	var fwd := Vector3((f.forward as Vector3).x, 0.0, (f.forward as Vector3).z).normalized()
	var facing := fwd * outward
	# Contorno exterior recorrido en el mismo sentido que el perfil.
	var outer := PackedVector2Array()
	var total := 2.0 * PORTAL_HEIGHT + 2.0 * half
	var count := profile.size()
	for i in range(count):
		var s := total * float(i) / float(count - 1)
		if s <= PORTAL_HEIGHT:
			outer.append(Vector2(-half, -1.0 + s))
		elif s <= PORTAL_HEIGHT + 2.0 * half:
			outer.append(Vector2(-half + (s - PORTAL_HEIGHT), PORTAL_HEIGHT - 1.0))
		else:
			outer.append(Vector2(half, PORTAL_HEIGHT - 1.0 - (s - PORTAL_HEIGHT - 2.0 * half)))
	for j in range(count - 1):
		structures.flat_quad("concrete", material,
			_tunnel_point(f, profile[j]), _tunnel_point(f, outer[j]),
			_tunnel_point(f, outer[j + 1]), _tunnel_point(f, profile[j + 1]), facing)

func _prepared() -> Dictionary:
	var meshes: Array = []
	for pair: Array in [["Road", batch], ["Lines", lines], ["Verge", verge], ["Structures", structures]]:
		var b: RallyMeshBatch3D = pair[1]
		if not b.is_empty():
			meshes.append([pair[0], b.commit()])
	var local_lights := PackedVector3Array()
	for l in lights:
		local_lights.append(l - batch.offset)
	return {"anchor": batch.offset, "meshes": meshes, "lights": local_lights,
		"triangles": batch.triangles + lines.triangles + verge.triangles + structures.triangles}

## Monta los nodos de unas mallas preparadas (hilo principal).
static func make_node(prepared: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = prepared.anchor
	for pair: Array in prepared.meshes:
		var mi := MeshInstance3D.new()
		mi.name = pair[0]
		mi.mesh = pair[1]
		if pair[0] == "Lines":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	var lights: PackedVector3Array = prepared.lights
	for i in range(lights.size()):
		var light := OmniLight3D.new()
		light.name = "TunnelLight%d" % i
		light.position = lights[i]
		light.light_color = Color("#ffd9a0")
		light.light_energy = 1.6
		light.omni_range = 16.0
		light.shadow_enabled = false
		node.add_child(light)
	node.set_meta("triangles", prepared.triangles)
	return node
