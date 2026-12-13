extends RefCounted
## Authored village precincts on the existing terrain platforms. Visual only.
const STONE := Color("#a5947c")
const PLASTER := Color("#e1d1b4")
const IRON := Color("#303b3d")
const WOOD := Color("#78513c")
const GREEN := Color("#355928")
const FLOWERS := [Color("#c93d62"),Color("#a16ac6"),Color("#d49d35"),Color("#5688bc")]
var route: RallyRoute
var groups := {}
var rng := RandomNumberGenerator.new()
var placed: Array[Vector3] = []
static var leaf_meshes := {}

static func build(r: RallyRoute,parent: Node3D,index: int,asset_loader: Callable) -> Dictionary:
	var builder := new()
	builder.route=r
	builder.rng.seed=112358+index
	return builder._build(parent,index,asset_loader)

func _box(p: Vector3,size: Vector3,c: Color,b:=Basis.IDENTITY,kind:="box") -> void:
	var key := kind+":"+c.to_html(false)
	if not groups.has(key):
		groups[key]=[]
	groups[key].append(Transform3D(b.scaled_local(size),p))

func _basis(f: Dictionary) -> Basis:
	var v: Vector3=f.forward
	v=Vector3(v.x,0,v.z).normalized()
	return Basis(v.cross(Vector3.UP),Vector3.UP,-v).orthonormalized()

func _ground(p: Vector3) -> Vector3:
	p.y=route.terrain_height(p)
	return p

func _clear(p: Vector3,radius: float) -> bool:
	for i in route.data.samples_near(p.x,p.z,radius+15.0):
		var q: Vector3=route.data.positions[i]
		if Vector2(p.x-q.x,p.z-q.z).length()<float(route.data.widths[i])*0.5+RallyRoute.SHOULDER+radius+0.2:
			return false
	return true

func _reserved(p: Vector3,radius: float) -> bool:
	for pf: Dictionary in route.terrain.platforms:
		if str(pf.name) not in ["parque_asistencia_salida","iglesia","plaza_principal"]:
			continue
		var delta:=Vector2(p.x,p.z)-(pf.center as Vector2)
		var axis: Vector2=pf.axis
		if absf(delta.dot(axis))<float(pf.half_along)+radius and absf(delta.dot(Vector2(-axis.y,axis.x)))<float(pf.half_across)+radius:
			return true
	return false

func _canopy(p: Vector3,b: Basis,loader: Callable,parent: Node3D,flowering: bool) -> bool:
	if not _clear(p,0.85) or _reserved(p,2.2):
		return false
	for q in placed:
		if Vector2(p.x-q.x,p.z-q.z).length()<8.5:
			return false
	var mesh: Mesh=loader.call("cloud_tree",1)
	if mesh==null:
		return false
	var tree:=MeshInstance3D.new()
	tree.mesh=mesh
	tree.transform=Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(1.18,1.05,1.18)),p)
	parent.add_child(tree)
	placed.append(p)
	# Actual leaves, not solid spheres. Shared mesh with deterministic variation.
	var leaves:=MeshInstance3D.new()
	leaves.name="CrownFoliage"
	leaves.mesh=_foliage(flowering)
	leaves.transform=Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)),p)
	parent.add_child(leaves)
	return true

static func _foliage(flowering: bool) -> Mesh:
	var key:=int(flowering)
	if leaf_meshes.has(key):
		return leaf_meshes[key]
	var random:=RandomNumberGenerator.new()
	random.seed=33791+key
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cluster in range(22):
		var a:=random.randf_range(0,TAU)
		var radius:=random.randf_range(0.5,3.9)
		var center:=Vector3(cos(a)*radius,random.randf_range(7.6,10.7),sin(a)*radius)
		for i in range(130):
			var v:=Vector3(random.randf_range(-1.2,1.2),random.randf_range(-0.65,0.65),random.randf_range(-1.2,1.2))
			if v.length()>1.25:
				continue
			var q:=center+v
			var dir:=Vector3(random.randf_range(-1,1),random.randf_range(-0.4,0.4),random.randf_range(-1,1)).normalized()
			var across:=dir.cross(Vector3.UP).normalized()*random.randf_range(0.09,0.17)
			var along:=dir*random.randf_range(0.18,0.32)
			var c:=Color("#294922").lerp(Color("#779b43"),random.randf())
			if flowering and cluster%4==0:
				c=Color("#99498f").lerp(Color("#d384bf"),random.randf())
			for vert: Vector3 in [q-along,q-across,q+along,q-along,q+along,q+across]:
				st.set_color(c)
				st.add_vertex(vert)
	st.generate_normals()
	var mesh:=st.commit()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=0.86
	mesh.surface_set_material(0,mat)
	leaf_meshes[key]=mesh
	return mesh

func _flowerbed(p: Vector3,b: Basis,width: float) -> void:
	_box(p+Vector3.UP*0.19,Vector3(width,0.38,0.9),STONE,b)
	_box(p+Vector3.UP*0.39,Vector3(width-0.10,0.12,0.8),Color("#463c2a"),b)
	for i in range(int(width*13.0)):
		var x:=rng.randf_range(-width*0.43,width*0.43)
		var z:=rng.randf_range(-0.27,0.27)
		var q:=p+b.x*x+b.z*z+Vector3.UP*0.56
		_box(q,Vector3(0.24,0.27,0.24),GREEN,b,"sphere")
		_box(q+Vector3.UP*0.14,Vector3(0.12,0.11,0.13),FLOWERS[rng.randi_range(0,3)],b,"sphere")

func _lamp(p: Vector3,b: Basis) -> void:
	_box(p+Vector3.UP*0.12,Vector3(0.35,0.24,0.35),STONE,b,"cylinder")
	_box(p+Vector3.UP*1.55,Vector3(0.09,3.1,0.09),IRON,b,"cylinder")
	_box(p+Vector3.UP*3.12,Vector3(0.28,0.39,0.28),Color("#f4d7a0"),b)
	_box(p+Vector3.UP*3.37,Vector3(0.39,0.14,0.39),IRON,b,"cone")

func _bench(p: Vector3,b: Basis) -> void:
	for x: float in [-0.72,0.72]:
		_box(p+b.x*x+Vector3.UP*0.24,Vector3(0.12,0.48,0.55),IRON,b)
		_box(p+b.x*x+b.z*0.23+Vector3.UP*0.68,Vector3(0.08,0.55,0.08),IRON,b)
	for z: float in [-0.19,0.0,0.19]:
		_box(p+b.z*z+Vector3.UP*0.48,Vector3(1.75,0.09,0.14),WOOD,b)
	for y: float in [0.73,0.90]:
		_box(p+b.z*0.25+Vector3.UP*y,Vector3(1.75,0.13,0.08),WOOD,b)

func _fountain(p: Vector3,b: Basis) -> void:
	_box(p+Vector3.UP*0.14,Vector3(5.0,0.28,5.0),STONE,b,"cylinder")
	_box(p+Vector3.UP*0.33,Vector3(4.55,0.22,4.55),PLASTER,b,"cylinder")
	_box(p+Vector3.UP*0.46,Vector3(4.05,0.06,4.05),Color("#4e8992"),b,"water")
	_box(p+Vector3.UP*0.82,Vector3(0.85,0.9,0.85),STONE,b,"cylinder")
	_box(p+Vector3.UP*1.30,Vector3(2.4,0.25,2.4),PLASTER,b,"cylinder")
	_box(p+Vector3.UP*1.44,Vector3(2.05,0.05,2.05),Color("#4e8992"),b,"water")
	_box(p+Vector3.UP*1.77,Vector3(0.45,0.7,0.45),STONE,b,"cylinder")
	_box(p+Vector3.UP*2.12,Vector3(0.30,0.30,0.30),PLASTER,b,"sphere")

func _platform(pf: Dictionary,asset_loader: Callable,parent: Node3D) -> bool:
	var xy: Vector2=pf.center
	var p:=Vector3(xy.x,float(pf.height),xy.y)
	var f:=route.data.sample_at(float(pf.distance))
	var b:=_basis(f)
	var is_church:=str(pf.name)=="iglesia"
	var w:=float(pf.half_across)*2.0-3.0
	var l:=float(pf.half_along)*2.0-3.0
	# The platforms already exist in the terrain. Only dress safe tiles.
	for x in range(-int(w/2),int(w/2),2):
		for z in range(-int(l/2),int(l/2),2):
			var q:=p+b.x*(x+1.0)+b.z*(z+1.0)
			if _clear(q,1.45):
				_box(q+Vector3.UP*0.06,Vector3(1.98,0.12,1.98),STONE.lerp(PLASTER,rng.randf_range(0.25,0.65)),b,"pavers")
	if is_church:
		var side:=float(pf.side)
		var center:=p+b.x*side*3.0
		if not _clear(center,8.0):
			return false
		var mesh: Mesh=asset_loader.call("town_church",0)
		if mesh!=null:
			var church:=MeshInstance3D.new()
			church.name="PuebloChurch"
			church.mesh=mesh
			var toward: Vector3=-b.x*side
			church.transform=Transform3D(Basis(Vector3.UP,atan2(-toward.x,-toward.z)),center+Vector3.UP*0.45)
			parent.add_child(church)
			_box(center+Vector3.UP*0.24,Vector3(12.0,0.48,15.0),STONE,b)
		for i in range(3):
			_box(center-b.x*side*(6.6+i*0.65)+Vector3.UP*(0.18-i*0.04),Vector3(0.75,0.36-i*0.08,8.0),STONE,b)
	else:
		if _clear(p,3.0):
			_fountain(p-b.x*float(pf.side)*5.0+Vector3.UP*0.13,b)
	for z: float in [-16.0,-10.0,10.0,16.0]:
		for x: float in [-7.0,7.0]:
			var q:=p+b.x*x+b.z*z+Vector3.UP*0.13
			if _clear(q,2.0):
				_flowerbed(q,b,2.4)
				_lamp(q+b.z*1.4,b)
				if not is_church:
					_bench(q+b.z*(-1.5),b)
	return true

func _build(parent: Node3D,index: int,asset_loader: Callable) -> Dictionary:
	var seg: Dictionary=route.data.segments[index]
	var start:=float(seg.start)
	var end:=float(seg.end)
	var count:=0
	var trees:=0
	var node:=Node3D.new()
	node.name="TownArt"
	parent.add_child(node)
	# Paved sidewalks follow the existing verge, with each section matching terrain height.
	var d:=maxf(3.0,ceilf(start/3.0)*3.0)
	while d<minf(end,1200.0)-2.0:
		var f:=route.data.sample_at(d)
		if int(f.flags)&RallyRouteData.FLAG_URBAN and absf(d-22.0)>3.0:
			var b:=_basis(f)
			for side: float in [-1.0,1.0]:
				var p: Vector3=f.point
				p=_ground(p+b.x*side*(float(f.width)*0.5+RallyRoute.SHOULDER+1.5))
				if _clear(p,1.05):
					var slope:=absf(route.terrain_height(p+b.z*1.4)-route.terrain_height(p-b.z*1.4))
					if slope<0.65:
						_box(p-Vector3.UP*0.23,Vector3(1.9,0.86,2.98),STONE,b,"pavers")
						_box(p-b.x*side*0.93-Vector3.UP*0.14,Vector3(0.16,0.95,2.98),STONE,b,"pavers")
						count+=1
					if int(d)%21==0:
						var q:=_ground(p+b.x*side*1.8)
						if _clear(q,0.65):
							_lamp(q,b)
					if int(d)%12==0 and d>35.0 and not int(f.flags)&RallyRouteData.FLAG_SPECTATORS:
						var q:=_ground(p+b.x*side*1.55)
						if _clear(q,1.4) and not _reserved(q,1.4):
							_flowerbed(q,b*Basis(Vector3.UP,PI/2),2.8)
					if int(d)%36==0 and d>30.0 and not int(f.flags)&RallyRouteData.FLAG_SPECTATORS:
						var q:=_ground(p+b.x*side*2.0)
						if _canopy(q,b,asset_loader,node,int(d)%72==0):
							trees+=1
		d+=3.0
	if start < 500.0:
		_festival(node, start, end)
	var precincts:=0
	for pf: Dictionary in route.terrain.platforms:
		var at:=float(pf.distance)
		if at>=start and at<end and str(pf.name) in ["iglesia","plaza_principal"]:
			if _platform(pf,asset_loader,node):
				precincts+=1
	for key: String in groups:
		var parts:=key.split(":")
		var mesh: PrimitiveMesh
		match parts[0]:
			"sphere":
				var m:=SphereMesh.new()
				m.radius=0.5
				m.height=1.0
				m.radial_segments=8
				m.rings=4
				mesh=m
			"cylinder","water","cone":
				var m:=CylinderMesh.new()
				m.top_radius=0.0 if parts[0]=="cone" else 0.5
				m.bottom_radius=0.5
				m.height=1.0
				m.radial_segments=24
				mesh=m
			_:
				var m:=BoxMesh.new()
				m.size=Vector3.ONE
				mesh=m
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("#"+parts[1])
		mat.roughness=0.24 if parts[0]=="water" else 0.89
		if parts[0]=="water":
			var water_shader:=Shader.new()
			water_shader.code="""shader_type spatial;
			void fragment(){
				float r=length(UV-vec2(0.5));
				float wave=sin(r*100.0-TIME*3.0)*0.5+0.5;
				ALBEDO=mix(vec3(0.035,0.13,0.17),vec3(0.12,0.32,0.36),wave*0.45);
				ROUGHNESS=0.20;
				METALLIC=0.15;
			}"""
			var water_mat:=ShaderMaterial.new()
			water_mat.shader=water_shader
			mesh.material=water_mat
		elif parts[0]=="pavers":
			var shader:=Shader.new()
			shader.code="""shader_type spatial;
			uniform vec4 stone : source_color;
			varying vec3 wp;
			void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
			float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
			void fragment(){
				vec3 normal_world=abs((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
				vec2 g=(normal_world.y>0.5?wp.xz:vec2(normal_world.x>normal_world.z?wp.z:wp.x,wp.y))/vec2(0.32,0.22);
				g.x+=mod(floor(g.y),2.0)*0.5;
				vec2 f=fract(g);
				float edge=min(min(f.x,1.0-f.x),min(f.y,1.0-f.y));
				float joint=1.0-smoothstep(0.025,0.065,edge);
				joint*=1.0-smoothstep(0.2,0.6,max(fwidth(g.x),fwidth(g.y)));
				float tone=0.72+0.30*h(floor(g));
				ALBEDO=mix(stone.rgb*tone,vec3(0.18,0.14,0.10),joint*0.7);
				ROUGHNESS=0.92;
			}"""
			var pavement:=ShaderMaterial.new()
			pavement.shader=shader
			pavement.set_shader_parameter("stone",Color("#9b8d78"))
			mesh.material=pavement
		else:
			mesh.material=mat
		var ts: Array=groups[key]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=ts.size()
		for i in range(ts.size()):
			mm.set_instance_transform(i,ts[i])
		var mi:=MultiMeshInstance3D.new()
		mi.multimesh=mm
		node.add_child(mi)
	print("VALLE_TOWN ",index," sidewalks=",count," precincts=",precincts," trees=",trees)
	return {"sidewalks":count,"precincts":precincts,"trees":trees}

# One double-sided fabric mesh per block. Cables follow the slope between posts.
func _festival(parent: Node3D, start: float, end: float) -> void:
	var fabric := SurfaceTool.new()
	fabric.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors := [Color("#ffc341"), Color("#147c89"), Color("#df4735"), Color("#ffeed0")]
	var rows := 0
	for d in [29.0, 38.0, 57.0, 111.0, 137.0, 260.0, 286.0, 417.0, 438.0]:
		if d < start or d >= end:
			continue
		var f := route.data.sample_at(d)
		if not (int(f.flags) & RallyRouteData.FLAG_URBAN):
			continue
		var b := _basis(f)
		var span := float(f.width)*0.5 + RallyRoute.SHOULDER + 1.75
		var a := _ground(f.point - b.x*span)
		var z := _ground(f.point + b.x*span)
		if not _clear(a,0.16) or not _clear(z,0.16):
			continue
		for foot: Vector3 in [a,z]:
			_box(foot + Vector3.UP*3.0, Vector3(0.085,6.0,0.085), WOOD,b)
		var last := a + Vector3.UP*5.9
		for j in range(1,29):
			var t := j/28.0
			var pt := a.lerp(z,t) + Vector3.UP*(5.9 - 3.6*t*(1.0-t))
			var delta := pt-last
			var slope := b * Basis(Vector3.BACK,atan2(delta.y,delta.dot(b.x)))
			_box((last+pt)*0.5,Vector3(delta.length(),0.025,0.025),IRON,slope)
			var tip := (last+pt)*0.5 - Vector3.UP*0.52 + b.z*(0.10+0.09*sin(j*1.7))
			fabric.set_color(colors[(j+rows)%4])
			for v: Vector3 in [last+delta*0.06,pt-delta*0.06,tip]:
				fabric.add_vertex(v)
			last = pt
		rows += 1
	if rows == 0:
		return
	fabric.generate_normals()
	var flags := MeshInstance3D.new()
	flags.name = "FestivalPennants"
	flags.mesh = fabric.commit()
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.backlight_enabled = true
	mat.backlight = Color(0.32,0.28,0.22)
	flags.material_override = mat
	flags.visibility_range_end = 240.0
	parent.add_child(flags)
