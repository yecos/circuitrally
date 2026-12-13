extends RefCounted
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
			st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=1.0
	mat.backlight_enabled=true
	mat.backlight=Color(0.06,0.08,0.035)
	mesh.surface_set_material(0,mat)
	meshes[key]=mesh
	return mesh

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
	return count
