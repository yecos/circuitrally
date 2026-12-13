extends RefCounted
## Original botanical meshes. Shared per species and LOD, no external texture or license.
## Foliage is geometry rather than spherical masses; trunks and branches have separate surfaces.
const SPECIES := ["andean_canopy","andean_cloud_canopy"]
static var cache := {}

static func dimensions(asset: String) -> Array:
	return [11.5,10.2,11.5] if asset=="andean_canopy" else [12.5,14.5,12.5]

static func _branch(st: SurfaceTool,a: Vector3,b: Vector3,r0: float,r1: float,sides: int,c: Color) -> void:
	var axis: Vector3=(b-a).normalized()
	var u: Vector3=axis.cross(Vector3.FORWARD).normalized()
	if u.length_squared()<0.1:
		u=axis.cross(Vector3.RIGHT).normalized()
	var v: Vector3=axis.cross(u)
	for k in range(sides):
		var t0:=TAU*float(k)/sides
		var t1:=TAU*float(k+1)/sides
		var n0:=u*cos(t0)+v*sin(t0)
		var n1:=u*cos(t1)+v*sin(t1)
		var shade:=c.darkened(0.11*float(k%3))
		for pair: Array in [[a+n0*r0,n0],[b+n0*r1,n0],[a+n1*r0,n1],[a+n1*r0,n1],[b+n0*r1,n0],[b+n1*r1,n1]]:
			st.set_color(shade)
			st.set_normal(pair[1])
			st.add_vertex(pair[0])

static func _leaf(st: SurfaceTool,p: Vector3,rng: RandomNumberGenerator,size: float,c: Color) -> void:
	var yaw:=rng.randf_range(0.0,TAU)
	var axis:=Vector3(cos(yaw),rng.randf_range(-0.65,0.65),sin(yaw)).normalized()
	var side:=axis.cross(Vector3.UP).normalized()*size*0.48
	var tip:=axis*size
	var raised:=p+Vector3.UP*size*0.12
	for v: Vector3 in [p-tip,p-side,raised,p-side,p+tip,raised,p+tip,p+side,raised,p+side,p-tip,raised]:
		st.set_color(c)
		st.add_vertex(v)

static func tree(asset: String,lod: int) -> Mesh:
	var key: String="%s:%d" % [asset,lod]
	if cache.has(key):
		return cache[key]
	var cloud:=asset=="andean_cloud_canopy"
	var rng:=RandomNumberGenerator.new()
	rng.seed=78031+int(cloud)*27
	var height:=12.0 if cloud else 8.4
	var crown:=4.8 if cloud else 4.4
	var bark:=Color("#665344").lerp(Color("#3e4834"),0.3 if cloud else 0.0)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides:=8 if lod==0 else 6
	var elbow:=Vector3(0.21,height*0.30,-0.16)
	var fork:=Vector3(-0.19,height*0.64,0.26)
	var top:=Vector3(0.33,height*0.96,-0.32)
	_branch(st,Vector3(0,-0.35,0),elbow,0.46,0.30,sides,bark)
	_branch(st,elbow,fork,0.30,0.19,sides,bark)
	_branch(st,fork,top,0.19,0.045,sides,bark)
	var clusters: Array[Vector4]=[]
	for k in range(9):
		var angle:=float(k)*2.39996+rng.randf_range(-0.2,0.2)
		var level:=rng.randf_range(0.48,0.76)
		var spread:=crown*rng.randf_range(0.63,0.94)
		var end:=Vector3(cos(angle)*spread,height*rng.randf_range(0.76,1.02),sin(angle)*spread)
		var base:=Vector3(0.0,height*level,0.0)
		var mid:=base.lerp(end,0.58)+Vector3.DOWN*0.3
		_branch(st,base,mid,0.17,0.085,sides,bark)
		_branch(st,mid,end,0.085,0.025,sides,bark)
		clusters.append(Vector4(end.x,end.y,end.z,1.35))
		var center:=mid.lerp(end,0.55)+Vector3.UP*0.60
		clusters.append(Vector4(center.x,center.y,center.z,1.15))
	clusters.append(Vector4(top.x,top.y+0.15,top.z,1.55))
	var mesh:=st.commit()
	var trunk_mat:=StandardMaterial3D.new()
	trunk_mat.vertex_color_use_as_albedo=true
	trunk_mat.roughness=0.98
	trunk_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,trunk_mat)
	st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=150 if lod==0 else (65 if lod==1 else 24)
	var size:=0.26 if lod==0 else (0.40 if lod==1 else 0.62)
	for cluster in clusters:
		for i in range(count):
			var v:=Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1))
			if v.length_squared()>1.0:
				continue
			var p:=Vector3(cluster.x,cluster.y,cluster.z)+v*Vector3(1.2,0.72,1.2)*cluster.w
			var dark:=Color("#244723") if cloud else Color("#304f22")
			var light:=Color("#779048") if cloud else Color("#8a9e45")
			var color:=dark.lerp(light,rng.randf_range(0.12,0.95))
			_leaf(st,p,rng,size*rng.randf_range(0.75,1.25),color)
	st.generate_normals()
	st.commit(mesh)
	var leaf_mat:=StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo=true
	leaf_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	leaf_mat.roughness=0.83
	leaf_mat.backlight_enabled=true
	leaf_mat.backlight=Color(0.04,0.07,0.025)
	mesh.surface_set_material(1,leaf_mat)
	cache[key]=mesh
	return mesh

## Striated rock with an irregular profile, several physical layers and moss patches.
## Keep the base slightly buried; no collider, used outside the drivable corridor.
static func rock(lod: int) -> Mesh:
	var key: String="rock:%d" % lod
	if cache.has(key):
		return cache[key]
	var rng:=RandomNumberGenerator.new()
	rng.seed=42951
	var sides:=16 if lod==0 else (10 if lod==1 else 7)
	var layers:=7 if lod==0 else (5 if lod==1 else 3)
	var rings: Array[PackedVector3Array]=[]
	for j in range(layers+1):
		var t:=float(j)/layers
		var ring:=PackedVector3Array()
		for i in range(sides):
			var a:=TAU*float(i)/sides
			var r:=sqrt(maxf(0.0,1.0-pow(t*1.8-0.68,2.0)))
			r=maxf(0.035,r)*(0.85+0.14*sin(a*3.0+0.7)+0.09*cos(a*5.0+t*4.0))
			var ledge:=0.92+0.12*sin(float(j)*2.3)
			var y: float=-0.48+t*3.6+sin(a*2.0+0.8)*sin(t*PI)*0.18
			ring.append(Vector3(cos(a)*2.6*r*ledge+t*0.34,y,sin(a)*1.95*r*ledge-t*0.12))
		rings.append(ring)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(layers):
		for i in range(sides):
			var ni: int=(i+1)%sides
			var a: Vector3=rings[j][i]
			var b: Vector3=rings[j][ni]
			var c: Vector3=rings[j+1][ni]
			var d: Vector3=rings[j+1][i]
			var tone:=Color("#77716b").lerp(Color("#4f4a44"),rng.randf_range(0.05,0.72))
			if j%3==1:
				tone=tone.lightened(0.10)
			if j>layers/2 and rng.randf()<0.22:
				tone=tone.lerp(Color("#5f7139"),0.67)
			for v: Vector3 in [a,b,c,a,c,d]:
				st.set_smooth_group(-1)
				st.set_color(tone.srgb_to_linear())
				st.add_vertex(v)
	var center:=Vector3(0.34,3.14,-0.12)
	for i in range(sides):
		for v: Vector3 in [rings.back()[i],rings.back()[(i+1)%sides],center]:
			st.set_smooth_group(-1)
			st.set_color(Color("#717367").srgb_to_linear())
			st.add_vertex(v)
	st.generate_normals()
	var mesh:=st.commit()
	var mat:=ShaderMaterial.new()
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode cull_disabled;
varying vec3 world_pos;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
float hash(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
void fragment(){
	float fade = 1.0-smoothstep(0.028,0.10,length(fwidth(world_pos)));
	float chip=mix(0.5,hash(floor(world_pos*11.0)),fade);
	float strata=sin(world_pos.y*13.0+sin(world_pos.x*2.2+world_pos.z*1.5)*2.3);
	float moss = smoothstep(0.25,0.88,sin(world_pos.x*1.6)*cos(world_pos.z*1.4)+strata*0.15);
	vec3 stone = mix(COLOR.rgb,vec3(0.072,0.094,0.032),moss*0.75);
	ALBEDO=stone*(0.73+chip*0.24+strata*0.105);
	ROUGHNESS=0.78+chip*0.17;
}
"""
	mat.shader=shader
	mesh.surface_set_material(0,mat)
	cache[key]=mesh
	return mesh
