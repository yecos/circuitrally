extends RefCounted
const WIND = preload("res://presentation/tracks/rally/valle_wind.gd")
## Lightweight, original vertex-coloured botanical clumps along road edges.
## No textures, collisions or changes to the terrain contract.
static var meshes := {}
static func _mesh(paramo: bool) -> Mesh:
	var key := int(paramo)
	if meshes.has(key):
		return meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed=8812+key
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(22):
		var a := rng.randf_range(0,TAU)
		var v := Vector3(cos(a),0,sin(a))
		var n := Vector3(-v.z,0,v.x)
		var base := v*rng.randf_range(0.02,0.21)
		var tip := base+v*rng.randf_range(0.12,0.38)+Vector3.UP*rng.randf_range(0.15,0.48)
		var mid := base.lerp(tip,0.53)+Vector3.UP*0.06
		var w := rng.randf_range(0.024,0.045)
		var c := Color("#776b35").lerp(Color("#a59a60"),rng.randf()) if paramo else Color("#264719").lerp(Color("#71883c"),rng.randf())
		for p: Vector3 in [base-n*w,mid+n*w,mid-n*w,base-n*w,base+n*w,mid+n*w,mid-n*w,mid+n*w,tip]:
			# Dark roots and sunlit tips, with vertex colours.
			var t := clampf(p.y / tip.y, 0.0, 1.0)
			st.set_color(c.darkened(0.35 * (1.0 - t)).lerp(Color("#c9b965"), 0.14*t*t))
			st.set_uv(Vector2(t*t,0.0))
			st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0,WIND.material(0.105,65.0))
	meshes[key]=mesh
	return mesh

## Piedra facetada: una esfera de pocas caras deformada con semilla fija.
static func _rock() -> Mesh:
	if meshes.has(2):
		return meshes[2]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	var rings: Array = []
	for i in range(5):
		var lat := -PI * 0.5 + PI * float(i) / 4.0
		var ring := PackedVector3Array()
		var jitter := rng.randf_range(0.72, 1.2)
		for k in range(7):
			var a := TAU * float(k) / 7.0
			var r := jitter if i == 0 or i == 4 else rng.randf_range(0.7, 1.25)
			ring.append(Vector3(cos(a) * cos(lat), sin(lat) * 0.68, sin(a) * cos(lat)) * r * 0.5)
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(4):
		for k in range(7):
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % 7]
			var c: Vector3 = rings[i + 1][(k + 1) % 7]
			var d: Vector3 = rings[i + 1][k]
			for tri: Array in [[a, b, c], [a, c, d]]:
				var tone := Color("#5d564a").lerp(Color("#8d877a"), rng.randf())
				for p: Vector3 in tri:
					st.set_color(tone.darkened(clampf(-p.y * 1.4, 0.0, 0.4)))
					st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	meshes[2] = mesh
	return mesh

## Piedras caídas y matorral sobre los desmontes, para romper la línea del talud.
## Solo donde el terreno sube respecto a la calzada y a más de 2 m del arcén.
static func _banks(route: RallyRoute, parent: Node3D, index: int) -> int:
	var seg: Dictionary = route.data.segments[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 90173 + index
	var skip := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL | RallyRouteData.FLAG_URBAN
	var groups := {}
	var d := float(seg.start) + 3.0
	while d < float(seg.end) - 3.0:
		var f := route.data.sample_at(d)
		if not (int(f.flags) & skip) and d > 60.0 and d < route.stage_length() - 60.0:
			var right: Vector3 = f.right
			right = Vector3(right.x, 0, right.z).normalized()
			for side: float in [-1.0, 1.0]:
				for attempt in range(3):
					var off := rng.randf_range(2.0, 15.0)
					var p: Vector3 = f.point
					p += (f.forward as Vector3) * rng.randf_range(-1.8, 1.8)
					p += right * side * (float(f.width) * 0.5 + RallyRoute.SHOULDER + off)
					var sample := route.terrain.sample(p.x, p.z)
					var rise := float(sample.height) - (f.point as Vector3).y
					if bool(sample.road) or bool(sample.on_platform) or float(sample.edge_out) < 1.8 or rise < 0.7:
						continue
					# Rachas: tramos cargados y tramos limpios.
					if rng.randf() > 0.5 + 0.45 * sin(d * 0.085 + side * 1.7):
						continue
					var rock := rng.randf() < 0.42
					var size := rng.randf_range(0.3, 1.0)
					if rock and off > 5.0 and rng.randf() < 0.15:
						size = rng.randf_range(1.3, 2.3)
					var basis := Basis(Vector3.UP, rng.randf_range(0, TAU))
					if rock:
						basis = basis * Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4))
						basis = basis.scaled(Vector3(size, size * rng.randf_range(0.6, 1.1), size))
						p.y = float(sample.height) + size * 0.08
					else:
						basis = basis.scaled(Vector3.ONE * rng.randf_range(1.5, 3.0))
						p.y = float(sample.height) - 0.05
					var paramo := int(int(f.sector) == 4)
					var key := "rock:%d" % int(d / 80.0) if rock else "bush%d:%d" % [paramo, int(d / 80.0)]
					if not groups.has(key):
						groups[key] = []
					groups[key].append(Transform3D(basis, p))
		d += rng.randf_range(2.2, 4.4)
	var count := 0
	for key: String in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _rock() if key.begins_with("rock") else _mesh(key.begins_with("bush1"))
		var ts: Array = groups[key]
		mm.instance_count = ts.size()
		for i in range(ts.size()):
			mm.set_instance_transform(i, ts[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = "BankArt_" + key.replace(":", "_")
		mi.multimesh = mm
		if not key.begins_with("rock"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 260.0
		mi.visibility_range_end_margin = 20.0
		parent.add_child(mi)
		count += ts.size()
	print("VALLE_BANKS ", index, " props=", count)
	return count

static func _foliage_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

static func _blade(st: SurfaceTool, base: Vector3, tip: Vector3, width: float, color: Color, up: Vector3) -> void:
	var side := (tip - base).cross(Vector3.UP).normalized() * width
	var mid := base.lerp(tip, 0.45) + up
	for v: Vector3 in [base, mid - side, mid + side, mid - side, tip, mid + side]:
		st.set_normal(Vector3.UP)
		st.set_color(color if v != base else color.darkened(0.35))
		st.add_vertex(v)

## Matorral de hojas sueltas: silueta rota, para la cresta de los desmontes.
static func _shrub() -> Mesh:
	if meshes.has(3):
		return meshes[3]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7719
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(150):
		var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		if v.length_squared() > 1.0:
			v = v.normalized()
		var p := Vector3(v.x * 0.75, 0.55 + v.y * 0.55, v.z * 0.75)
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 1), rng.randf_range(-1, 1)).normalized()
		var color := Color("#2c4420").lerp(Color("#7c8c42"), clampf(0.5 + v.y * 0.4 + rng.randf_range(-0.25, 0.25), 0, 1))
		_blade(st, p, p + dir * rng.randf_range(0.2, 0.36), 0.085, color, Vector3.UP * 0.03)
	var mesh := st.commit()
	mesh.surface_set_material(0, _foliage_material())
	meshes[3] = mesh
	return mesh

## Frailejón: tronco con falda de hojas secas y roseta plateada con flores.
static func _frailejon() -> Mesh:
	if meshes.has(4):
		return meshes[4]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3307
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(46):
		var a := k * 2.39996
		var y := 0.05 + 0.85 * float(k) / 46.0
		var out := Vector3(cos(a), 0, sin(a))
		var base := out * 0.07 + Vector3.UP * y
		_blade(st, base, base + out * 0.11 + Vector3.DOWN * 0.22, 0.07,
			Color("#4a3c28").lerp(Color("#7d6a44"), rng.randf()), Vector3.ZERO)
	for k in range(38):
		var a := k * 2.39996
		var t := float(k) / 38.0
		var out := Vector3(cos(a), 0, sin(a))
		var base := Vector3.UP * (0.86 + t * 0.12)
		var tip := base + out * lerpf(0.74, 0.18, t) + Vector3.UP * lerpf(0.08, 0.60, t)
		_blade(st, base, tip, 0.14, Color("#b4bd94").lerp(Color("#eceed2"), t * 0.8 + rng.randf() * 0.2), Vector3.UP * 0.07)
	for k in range(7):
		var a := k * 0.9
		var tip := Vector3(cos(a) * 0.36, 1.42 + rng.randf() * 0.14, sin(a) * 0.36)
		_blade(st, Vector3.UP * 0.98, tip, 0.012, Color("#77713f"), Vector3.UP * 0.05)
		for j in range(4):
			var d := Vector3(cos(j * PI * 0.5), 0.2, sin(j * PI * 0.5)) * 0.055
			_blade(st, tip, tip + d, 0.025, Color("#d9b63c"), Vector3.ZERO)
	var mesh := st.commit()
	mesh.surface_set_material(0, _foliage_material())
	meshes[4] = mesh
	return mesh

## Frailejones en grupos sobre el páramo, a ambos lados.
static func _paramo(route: RallyRoute, parent: Node3D, index: int) -> int:
	var seg: Dictionary = route.data.segments[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 55109 + index
	var skip := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL | RallyRouteData.FLAG_URBAN
	var groups := {}
	var d := float(seg.start) + 4.0
	while d < float(seg.end) - 4.0:
		var f := route.data.sample_at(d)
		if int(f.sector) == 4 and not (int(f.flags) & skip):
			var right: Vector3 = f.right
			right = Vector3(right.x, 0, right.z).normalized()
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var off := 2.5 + 34.0 * pow(rng.randf(), 1.7)
			var centre: Vector3 = f.point
			centre += right * side * (float(f.width) * 0.5 + RallyRoute.SHOULDER + off)
			for k in range(rng.randi_range(3, 11)):
				var p := centre + Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-3.5, 3.5))
				var sample := route.terrain.sample(p.x, p.z)
				if bool(sample.road) or bool(sample.on_platform) or float(sample.edge_out) < 2.5:
					continue
				p.y = float(sample.height) - 0.04
				var key := "Frail_%d" % int(d / 80.0)
				if not groups.has(key):
					groups[key] = []
				groups[key].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.9, 2.0)), p))
		d += rng.randf_range(4.0, 8.0)
	return _spawn(parent, groups, _frailejon(), 320.0)

static func _spawn(parent: Node3D, groups: Dictionary, mesh: Mesh, reach: float) -> int:
	var count := 0
	for key: String in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var ts: Array = groups[key]
		mm.instance_count = ts.size()
		for i in range(ts.size()):
			mm.set_instance_transform(i, ts[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = key
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = reach
		mi.visibility_range_end_margin = 20.0
		parent.add_child(mi)
		count += ts.size()
	return count

## Matas que muerden el borde del arcén, piedras sueltas al pie de los desmontes y
## matorral en la cresta. Todo decorativo y bajo en la zona por donde pasa el coche.
static func _edges(route: RallyRoute, parent: Node3D, index: int) -> int:
	var seg: Dictionary = route.data.segments[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 33071 + index
	var skip := RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL | RallyRouteData.FLAG_URBAN
	var tufts := {}
	var pebbles := {}
	var crest := {}
	var d := float(seg.start) + 2.0
	var next_crest := d
	while d < float(seg.end) - 2.0:
		var f := route.data.sample_at(d)
		if not (int(f.flags) & skip) and d > 40.0 and d < route.stage_length() - 40.0:
			var right: Vector3 = f.right
			var flat := Vector3(right.x, 0, right.z).normalized()
			var rise_rate := right.y / maxf(0.001, Vector2(right.x, right.z).length())
			var half := float(f.width) * 0.5
			# En el páramo no hay matorral alto en las crestas.
			var probe_crest := d >= next_crest and int(f.sector) != 4
			for side: float in [-1.0, 1.0]:
				# Arcén: manojos bajos a ras de la calzada.
				if rng.randf() < 0.55 + 0.4 * sin(d * 0.31 + side):
					var lateral := side * (half + RallyRoute.SHOULDER + rng.randf_range(-0.45, 0.35))
					var p: Vector3 = f.point + flat * lateral
					p.y = (f.point as Vector3).y + rise_rate * lateral
					var key := "Tuft%d_%d" % [int(int(f.sector) == 4), int(d / 40.0)]
					if not tufts.has(key):
						tufts[key] = []
					tufts[key].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.22, 0.55)), p))
				# Pie del talud: piedras pequeñas donde el terreno empieza a subir.
				if rng.randf() < 0.5:
					var p: Vector3 = f.point
					p += flat * side * (half + RallyRoute.SHOULDER + rng.randf_range(0.7, 2.4))
					var sample := route.terrain.sample(p.x, p.z)
					if not bool(sample.road) and not bool(sample.on_platform) and float(sample.height) - (f.point as Vector3).y > 0.35:
						var size := rng.randf_range(0.1, 0.34)
						p.y = float(sample.height) + size * 0.1
						var key := "Pebble_%d" % int(d / 40.0)
						if not pebbles.has(key):
							pebbles[key] = []
						pebbles[key].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * size), p))
				# Cresta: donde el desmonte deja de subir.
				if probe_crest:
					var last := (f.point as Vector3).y
					var climbed := 0.0
					var off := 3.0
					while off <= 33.0:
						var q: Vector3 = f.point
						q += flat * side * (half + RallyRoute.SHOULDER + off)
						var sample := route.terrain.sample(q.x, q.z)
						var h := float(sample.height)
						if bool(sample.road) or bool(sample.on_platform):
							break
						if climbed > 2.5 and h - last < 0.9:
							for k in range(rng.randi_range(2, 5)):
								var p := q + Vector3(rng.randf_range(-2.2, 2.2), 0, rng.randf_range(-2.2, 2.2))
								var near := route.terrain.sample(p.x, p.z)
								if bool(near.road) or float(near.edge_out) < 3.0:
									continue
								p.y = float(near.height) - 0.15
								var key := "Crest_%d" % int(d / 80.0)
								if not crest.has(key):
									crest[key] = []
								var size := rng.randf_range(0.8, 2.3)
								crest[key].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(size, size * rng.randf_range(0.7, 1.3), size)), p))
							break
						climbed += maxf(0.0, h - last)
						last = h
						off += 3.0
			if probe_crest:
				next_crest = d + rng.randf_range(4.0, 8.0)
		d += rng.randf_range(0.9, 1.9)
	var count := 0
	for key: String in tufts:
		count += _spawn(parent, {key: tufts[key]}, _mesh(key.begins_with("Tuft1")), 90.0)
	count += _spawn(parent, pebbles, _rock(), 110.0)
	return count + _spawn(parent, crest, _shrub(), 420.0)

static func build(route: RallyRoute,parent: Node3D,index: int) -> int:
	var seg: Dictionary=route.data.segments[index]
	var rng := RandomNumberGenerator.new()
	rng.seed=61917+index
	var groups := {}
	var d := float(seg.start)+2.0
	while d<float(seg.end)-2.0:
		var f := route.data.sample_at(d)
		var flags := int(f.flags)
		if not (flags&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL|RallyRouteData.FLAG_URBAN)):
			var right: Vector3=f.right
			right=Vector3(right.x,0,right.z).normalized()
			for side: float in [-1.0,1.0]:
				var cliff := RallyRouteData.FLAG_CLIFF_LEFT if side<0.0 else RallyRouteData.FLAG_CLIFF_RIGHT
				if flags&cliff:
					continue
				# Shift and thin each bank independently in patches.
				var density := 0.69 + 0.24*sin(d*0.48 + side*2.1) + 0.07*sin(d*1.2)
				for off: float in [1.15,1.7,2.55,3.8]:
					if rng.randf() > density:
						continue
					var p: Vector3=f.point
					p += (f.forward as Vector3) * rng.randf_range(-0.62,0.62)
					p+=right*side*(float(f.width)*0.5+RallyRoute.SHOULDER+off+rng.randf_range(-0.24,0.24))
					var sample := route.terrain.sample(p.x,p.z)
					if bool(sample.road) or bool(sample.on_platform) or float(sample.edge_out)<0.65:
						continue
					p.y=float(sample.height)+0.025
					# Preserve the designated crowd areas, gate feet and safety assets.
					var reserved := false
					for ev: Dictionary in route.data.events:
						if str(ev.type)=="spectators" and d>=float(ev.start)-3 and d<=float(ev.end)+3 and off>2.5:
							reserved=true
							break
					if reserved or absf(d-22.0)<3.0 or absf(d-(route.stage_length()-12.0))<3.0:
						continue
					var key := "%d:%d" % [int(int(f.sector)==4),int(d/40.0)]
					if not groups.has(key):
						groups[key]=[]
					var scale := rng.randf_range(0.45,1.22)
					groups[key].append(Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*scale),p))
		d+=rng.randf_range(1.25,2.55)
	var count := 0
	for key: String in groups:
		var mm := MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=_mesh(key.begins_with("1:"))
		var ts: Array=groups[key]
		mm.instance_count=ts.size()
		for i in range(ts.size()):
			mm.set_instance_transform(i,ts[i])
		var mi := MultiMeshInstance3D.new()
		mi.name="VergeArt_"+key.replace(":","_")
		mi.multimesh=mm
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end=110.0
		mi.visibility_range_end_margin=15.0
		parent.add_child(mi)
		count+=ts.size()
	print("VALLE_VERGE ",index," clumps=",count)
	return count + _banks(route,parent,index) + _edges(route,parent,index) + _paramo(route,parent,index)
