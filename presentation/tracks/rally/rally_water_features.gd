extends RefCounted
## Original visual water features: no collision, no alteration of physical terrain.
## Select genuine downhill terrain profiles rather than floating water planes.
const NATURE = preload("res://presentation/tracks/rally/rally_nature_models.gd")
static var flow_mat: ShaderMaterial
static var mist_mat: ShaderMaterial

static func _water() -> ShaderMaterial:
	if flow_mat != null:
		return flow_mat
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
float n(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void fragment(){
	vec2 p=UV;
	float streak=sin(p.x*83.0+sin(p.y*3.0-TIME*2.2)*2.8);
	float ripple=sin(p.y*17.0-TIME*12.0+streak*1.9);
	float whitewater=smoothstep(0.10,0.85,streak*0.6+ripple*0.4);
	float edge=smoothstep(0.0,0.11,p.x)*(1.0-smoothstep(0.89,1.0,p.x));
	ALBEDO=mix(vec3(0.055,0.22,0.23),vec3(0.68,0.85,0.85),whitewater*0.86+0.12);
	ROUGHNESS=mix(0.22,0.55,whitewater);
	SPECULAR=0.65;
	ALPHA=0.72+edge*0.26;
}
"""
	flow_mat=ShaderMaterial.new()
	flow_mat.shader=shader
	return flow_mat

static func _mist() -> ShaderMaterial:
	if mist_mat!=null:
		return mist_mat
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
void fragment(){
	vec2 p=(UV-vec2(0.5))*2.0;
	float r=length(p);
	float a=pow(max(0.0,1.0-r),2.3);
	a*=0.80+0.20*sin(UV.x*9.0+TIME*1.5);
	ALBEDO=vec3(0.78,0.87,0.85);
	ALPHA=a*0.27;
}
"""
	mist_mat=ShaderMaterial.new()
	mist_mat.shader=shader
	return mist_mat

static func _safe(route: RallyRoute,p: Vector3,radius: float) -> bool:
	var sample: Dictionary=route.terrain.sample(p.x,p.z)
	if bool(sample.road) or bool(sample.on_platform):
		return false
	for i in route.data.samples_near(p.x,p.z,radius+16.0):
		var q: Vector3=route.data.positions[i]
		if Vector2(p.x-q.x,p.z-q.z).length()<float(route.data.widths[i])*0.5+RallyRoute.SHOULDER+radius+6.0:
			return false
	return true

static func _path(route: RallyRoute,d: float,side: float) -> PackedVector3Array:
	var f: Dictionary=route.data.sample_at(d)
	if int(f.flags)&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL):
		return PackedVector3Array()
	var right: Vector3=f.right
	right=Vector3(right.x,0,right.z).normalized()*side
	var forward: Vector3=f.forward
	forward=Vector3(forward.x,0,forward.z).normalized()
	var path:=PackedVector3Array()
	for i in range(12):
		var p: Vector3=f.point
		p+=right*(float(f.width)*0.5+RallyRoute.SHOULDER+14.0+float(i)*3.0)
		p+=forward*sin(float(i)*0.65)*1.9
		if not _safe(route,p,2.2):
			return PackedVector3Array()
		p.y=route.terrain_height(p)+0.25
		path.append(p)
	if path[0].y<path[-1].y:
		path.reverse()
	# Reject disconnected/uphill channels.
	var drop:=path[0].y-path[-1].y
	if drop<2.0:
		return PackedVector3Array()
	for i in range(1,path.size()):
		if path[i].y>path[i-1].y+0.55:
			return PackedVector3Array()
	return path

static func _ribbon(route: RallyRoute,path: PackedVector3Array,parent: Node3D,waterfall: bool) -> void:
	var batch:=RallyMeshBatch3D.new()
	batch.offset=path[0]
	var run:=0.0
	for i in range(path.size()-1):
		var a:=path[i]
		var b:=path[i+1]
		var t: Vector3=(b-a).normalized()
		var side:=t.cross(Vector3.UP).normalized()
		var width:=1.35 if waterfall else 0.95
		var wa:=width*(0.84+0.16*sin(float(i)*1.4))
		var wb:=width*(0.84+0.16*sin(float(i+1)*1.4))
		var next:=run+a.distance_to(b)
		var norm:=side.cross(t).normalized()
		batch.quad("flow",_water(),a-side*wa,a+side*wa,b+side*wb,b-side*wb,norm,norm,norm,norm,Vector2(0,run),Vector2(1,run),Vector2(1,next),Vector2(0,next))
		run=next
	var mi:=MeshInstance3D.new()
	mi.name="Waterfall" if waterfall else "Creek"
	mi.mesh=batch.commit()
	mi.position=batch.offset
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# Wet rock clusters at the lower end, outside the roadway.
	var end: Vector3=path[-1]
	var axis: Vector3=(path[-1]-path[-2]).cross(Vector3.UP).normalized()
	for side: float in [-1.0,1.0]:
		var p:=end+axis*side*2.8
		if not _safe(route,p,3.0):
			continue
		p.y=route.terrain_height(p)-0.35
		var rock:=MeshInstance3D.new()
		rock.mesh=NATURE.rock(1)
		rock.position=p
		rock.scale=Vector3(0.70,0.52,0.70)
		rock.rotation.y=side*1.1
		parent.add_child(rock)
	if waterfall:
		for angle: float in [0.0,PI/2.0]:
			var plane:=QuadMesh.new()
			plane.size=Vector2(6.0,3.3)
			plane.material=_mist()
			var cloud:=MeshInstance3D.new()
			cloud.name="Spray"
			cloud.mesh=plane
			cloud.position=end+Vector3.UP*1.15
			cloud.rotation.y=angle
			cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(cloud)

static func build(route: RallyRoute,parent: Node3D,index: int) -> Dictionary:
	var seg: Dictionary=route.data.segments[index]
	var counts: Dictionary={"waterfalls":0,"streams":0}
	var root:=Node3D.new()
	root.name="WaterFeatures"
	parent.add_child(root)
	# At most one feature per selected 500 m segment. Candidate choice is deterministic.
	if index%3!=2:
		return counts
	var best:=PackedVector3Array()
	var best_drop:=0.0
	var best_d:=0.0
	var best_side:=0.0
	for d: float in [float(seg.start)+95.0,float(seg.start)+210.0,float(seg.start)+350.0]:
		var f: Dictionary=route.data.sample_at(d)
		if not int(f.sector) in [3,5,6]:
			continue
		for side: float in [-1.0,1.0]:
			var path:=_path(route,d,side)
			if path.is_empty():
				continue
			var drop:=path[0].y-path[-1].y
			if drop>best_drop:
				best_drop=drop
				best_d=d
				best_side=side
				best=path
	if best.is_empty():
		return counts
	var waterfall:=best_drop>=11.0
	_ribbon(route,best,root,waterfall)
	counts.waterfalls=int(waterfall)
	counts.streams=int(not waterfall)
	print("VALLE_WATER ",index," km=",best_d/1000.0," side=",best_side," drop=",snappedf(best_drop,0.1)," ",counts)
	return counts
