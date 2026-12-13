extends RefCounted
## Original procedural event props, in metre units. No collision or simulation.
## A segment owns all its batches; no asset pack or external brand needed.
const NAVY := Color("#17252d")
const WHITE := Color("#edf0e8")
const GOLD := Color("#f3c238")
const RED := Color("#c84439")
const TEAL := Color("#3c8f86")
var route: RallyRoute
const SECTORS := ["PUEBLO ANDINO","RUTA DEL CAFÉ","ASCENSO DEL CÓNDOR","CUMBRE DE LA NIEBLA","DESCENSO DEL ABISMO","BOSQUE ESMERALDA"]
var groups := {}
var labels: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()

static func build(r: RallyRoute, parent: Node3D, index: int) -> Dictionary:
	var builder := new()
	builder.route = r
	builder.rng.seed = 88211+index
	return builder._build(parent,index)

func _box(p: Vector3, size: Vector3, c: Color, basis := Basis.IDENTITY, kind := "box") -> void:
	var key := kind+":"+c.to_html(false)
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(basis.scaled_local(size),p))

func _label(p: Vector3, text: String, basis: Basis, width: float, color := WHITE) -> void:
	labels.append({"pos":p,"text":text,"basis":basis,"size":width,"color":color})

func _basis(f: Dictionary) -> Basis:
	var forward: Vector3 = f.forward
	forward = Vector3(forward.x,0,forward.z).normalized()
	return Basis(forward.cross(Vector3.UP).normalized(),Vector3.UP,-forward).orthonormalized()

func _safe(p: Vector3, radius: float, d: float) -> bool:
	for i in route.data.samples_near(p.x,p.z,radius+15.0):
		var q: Vector3 = route.data.positions[i]
		if Vector2(p.x-q.x,p.z-q.z).length() < float(route.data.widths[i])*0.5+RallyRoute.SHOULDER+radius+0.4 and absf(p.y-q.y)<7.0:
			return false
	var y := route.terrain_height(p)
	for off: Vector3 in [Vector3(radius,0,0),Vector3(-radius,0,0),Vector3(0,0,radius),Vector3(0,0,-radius)]:
		if absf(route.terrain_height(p+off)-y)>maxf(0.7,radius*0.35):
			return false
	return true

func _ground(p: Vector3) -> Vector3:
	p.y = route.terrain_height(p)
	return p

func _edge(f: Dictionary, side: float, extra: float) -> Vector3:
	var b := _basis(f)
	var p: Vector3 = f.point
	return _ground(p+b.x*side*(float(f.width)*0.5+RallyRoute.SHOULDER+extra))

func _gate(d: float, finish: bool) -> void:
	var f := route.data.sample_at(d)
	var b := _basis(f)
	var center: Vector3 = f.point
	var half := float(f.width)*0.5+RallyRoute.SHOULDER+1.25
	var top := center.y+6.0
	for side: float in [-1.0,1.0]:
		var foot := _ground(center+b.x*half*side)
		var height := top-foot.y
		if height<2.0:
			height=2.0
		_box(foot+Vector3.UP*height*0.5,Vector3(0.65,height,0.85),NAVY,b)
		_box(foot+Vector3.UP*0.35,Vector3(1.0,0.7,1.2),GOLD,b)
		for i in range(3):
			_box(foot+Vector3.UP*(1.1+i*0.6),Vector3(0.69,0.14,0.89),TEAL,b)
		# A wider graphic face, tricolor pennant and visible support structure.
		_box(foot+Vector3.UP*2.8+b.z*0.46,Vector3(0.95,4.5,0.045),NAVY,b)
		for k in range(4):
			var stripe := foot+Vector3.UP*(1.7+k*0.35)+b.z*0.50
			_box(stripe,Vector3(0.84,0.24,0.025),GOLD,b*Basis(Vector3.BACK,-0.44))
		_flag(_ground(foot+b.x*side*0.85),b,RED)
	var beam := Vector3(center.x,top,center.z)
	_box(beam,Vector3(half*2.0+0.65,1.25,0.9),NAVY,b)
	_box(beam+Vector3.UP*0.55,Vector3(half*2.0+0.7,0.12,1.0),GOLD,b)
	_logo(beam-b.x*(half-0.9)+b.z*0.48,b,0.30)
	_label(beam+b.x*0.4+b.z*0.48+Vector3.UP*0.14,"CIRCUIT RALLY",b,half*0.98)
	_label(beam+b.x*0.4+b.z*0.49-Vector3.UP*0.34,"VALLE ANDINO  /  "+("META" if finish else "SALIDA"),b,half*0.62,GOLD)
	for i in range(4):
		_box(beam+b.x*(i-1.5)*0.48-Vector3.UP*0.88,Vector3(0.38,0.38,0.40),NAVY,b)
		_box(beam+b.x*(i-1.5)*0.48-Vector3.UP*0.88+b.z*0.22,Vector3(0.21,0.21,0.04),RED if not finish else GOLD,b)
	for i in range(10):
		var local := -float(f.width)*0.5+(i+0.5)*float(f.width)/10.0
		var p := center+b.x*local
		var right: Vector3 = f.right
		p.y += right.y/maxf(0.001,Vector2(right.x,right.z).length())*local+0.025
		_box(p,Vector3(float(f.width)/10.0,0.025,0.48),WHITE if i%2==0 else NAVY,b)

func _logo(p: Vector3,b: Basis,s: float) -> void:
	for x in range(4):
		for y in range(2):
			if (x+y)%2==0:
				_box(p+b.x*(x-1.5)*s+b.y*(y-0.5)*s,Vector3(s*0.95,s*0.95,0.025),GOLD,b)

func _flag(p: Vector3,b: Basis,color: Color) -> void:
	_box(p+Vector3.UP*1.6,Vector3(0.055,3.2,0.055),NAVY,b)
	_box(p+Vector3.UP*2.35+b.x*0.46,Vector3(0.92,1.65,0.045),NAVY,b)
	_box(p+Vector3.UP*2.98+b.x*0.46+b.z*0.03,Vector3(0.92,0.37,0.025),GOLD,b)
	_box(p+Vector3.UP*2.68+b.x*0.46+b.z*0.03,Vector3(0.92,0.23,0.025),Color("#23447b"),b)
	_box(p+Vector3.UP*2.45+b.x*0.46+b.z*0.03,Vector3(0.92,0.23,0.025),RED,b)
	_logo(p+Vector3.UP*1.86+b.x*0.46+b.z*0.03,b,0.16)

func _tent(p: Vector3,b: Basis,color: Color) -> void:
	_box(p+Vector3.UP*2.75,Vector3(4.1,0.20,4.1),color,b)
	_box(p+Vector3.UP*3.03,Vector3(3.0,0.65,3.0),color,b,"pyramid")
	for x: float in [-1.9,1.9]:
		for z: float in [-1.9,1.9]:
			_box(p+b.x*x+b.z*z+Vector3.UP*1.35,Vector3(0.09,2.7,0.09),WHITE,b)
	_box(p+b.z*1.8+Vector3.UP*1.3,Vector3(3.7,2.4,0.07),color,b)
	_box(p+b.z*2.05+Vector3.UP*2.65,Vector3(4.05,0.38,0.08),NAVY,b)
	_label(p+b.z*2.11+Vector3.UP*2.65,"CIRCUIT RALLY",b,2.8)
	_logo(p+b.z*2.11-b.x*1.65+Vector3.UP*2.65,b,0.10)

func _van(p: Vector3,b: Basis,medical: bool) -> void:
	_box(p+Vector3.UP*0.95,Vector3(1.95,1.5,4.6),WHITE if medical else TEAL,b)
	_box(p+b.z*(-1.6)+Vector3.UP*1.65,Vector3(1.8,0.65,1.1),NAVY,b)
	_box(p+Vector3.UP*2.05+b.z*0.5,Vector3(1.85,0.75,2.5),WHITE if medical else NAVY,b)
	for x: float in [-1.0,1.0]:
		for z: float in [-1.45,1.45]:
			_box(p+b.x*x+b.z*z+Vector3.UP*0.4,Vector3(0.75,0.24,0.75),NAVY,b*Basis(Vector3.FORWARD,PI/2.0),"cylinder")
		_box(p+b.x*x+Vector3.UP*1.2,Vector3(0.04,0.22,3.8),TEAL if medical else GOLD,b)
		if medical:
			_label(p+b.x*x+Vector3.UP*1.55,"MEDICAL",Basis(b.z*float(x),Vector3.UP,b.x*float(x)),1.8,NAVY)
	_box(p+Vector3.UP*2.47+b.z*(-0.7),Vector3(1.1,0.14,0.25),GOLD,b)
	for x: float in [-0.65,0.65]:
		_box(p+b.x*x+b.z*2.32+Vector3.UP*0.8,Vector3(0.35,0.21,0.06),RED,b)
		_box(p+b.x*x-b.z*2.32+Vector3.UP*0.8,Vector3(0.35,0.18,0.06),GOLD,b)
	if medical:
		_box(p+Vector3.UP*2.51+b.z*0.65,Vector3(0.65,0.05,0.22),TEAL,b)
		_box(p+Vector3.UP*2.51+b.z*0.65,Vector3(0.22,0.05,0.65),TEAL,b)

func _limb(a: Vector3,b: Vector3,radius: float,c: Color) -> void:
	var delta:=b-a
	var y:=delta.normalized()
	var x:=y.cross(Vector3.FORWARD).normalized()
	if x.length()<0.1:
		x=y.cross(Vector3.RIGHT).normalized()
	var z:=x.cross(y).normalized()
	_box((a+b)*0.5,Vector3(radius,delta.length(),radius),c,Basis(x,y,z),"cylinder")

func _person(p: Vector3,b: Basis) -> void:
	var palette := [TEAL,RED,GOLD,WHITE,NAVY,Color("#687c99")]
	var shirt: Color = palette[rng.randi_range(0,palette.size()-1)]
	var skin: Color = [Color("#e0b18b"),Color("#a76e47"),Color("#77503b"),Color("#c48f68")][rng.randi_range(0,3)]
	var pants: Color = [NAVY,Color("#4d5b6b"),Color("#736755")][rng.randi_range(0,2)]
	var h := rng.randf_range(0.86,1.12)
	var pose:=rng.randi_range(0,3)
	_box(p+Vector3.UP*(1.17*h),Vector3(0.44,0.55,0.28)*h,shirt,b,"sphere")
	_box(p+Vector3.UP*(0.88*h),Vector3(0.33,0.24,0.25)*h,pants,b,"sphere")
	_box(p+Vector3.UP*(1.46*h),Vector3(0.12,0.20,0.12)*h,skin,b,"cylinder")
	_box(p+Vector3.UP*(1.61*h),Vector3(0.23,0.28,0.24)*h,skin,b,"sphere")
	_box(p+Vector3.UP*(1.71*h),Vector3(0.24,0.12,0.25)*h,NAVY,b,"sphere")
	if pose%2==0:
		_box(p+Vector3.UP*(1.72*h)-b.z*0.10,Vector3(0.23,0.045,0.20)*h,NAVY,b)
	for side: float in [-1.0,1.0]:
		var shoulder:=p+b.x*side*0.21*h+Vector3.UP*1.36*h
		var elbow:=p+b.x*side*0.31*h+Vector3.UP*1.10*h
		var hand:=p+b.x*side*0.32*h+Vector3.UP*0.89*h
		if pose==1 or (pose==2 and side==1.0):
			elbow=shoulder+b.x*side*0.22*h+Vector3.UP*0.16*h
			hand=elbow+Vector3.UP*0.26*h
		elif pose==3:
			hand=elbow-b.z*0.23*h+Vector3.UP*0.13*h
		_limb(shoulder,elbow,0.14*h,shirt)
		_limb(elbow,hand,0.10*h,skin)
		_box(hand,Vector3.ONE*0.11*h,skin,b,"sphere")
		var hip:=p+b.x*side*0.10*h+Vector3.UP*0.87*h
		var knee:=p+b.x*side*0.12*h+Vector3.UP*0.47*h
		var foot:=p+b.x*side*0.14*h+Vector3.UP*0.10*h
		_limb(hip,knee,0.18*h,pants)
		_limb(knee,foot,0.14*h,pants)
		_box(foot-b.z*0.05*h,Vector3(0.16,0.13,0.28)*h,NAVY,b)

func _spectator_zone(d: float,side: float) -> bool:
	var f := route.data.sample_at(d)
	var flags := int(f.flags)
	if flags & (RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL):
		return false
	var cliff := RallyRouteData.FLAG_CLIFF_LEFT if side<0.0 else RallyRouteData.FLAG_CLIFF_RIGHT
	if flags & cliff:
		return false
	var b := _basis(f)
	var center := _edge(f,side,5.0)
	if not _safe(center,3.0,d):
		return false
	for j in range(7):
		var p := _ground(center+b.z*(j-3)*0.75)
		if _safe(p,0.35,d):
			_person(p,b*Basis(Vector3.UP,side*PI/2+rng.randf_range(-0.25,0.25)))
			var back:=_ground(p+b.x*side*0.85)
			if _safe(back,0.35,d):
				_person(back,b*Basis(Vector3.UP,side*PI/2+rng.randf_range(-0.25,0.25)))
	var front := _edge(f,side,2.7)
	for k in range(3):
		var post := _ground(front+b.z*(k-1)*2.5)
		_box(post+Vector3.UP*0.55,Vector3(0.08,1.1,0.08),NAVY,b)
		if k<2:
			_box(post+b.z*1.25+Vector3.UP*0.92,Vector3(0.045,0.12,2.5),GOLD,b)
	# Branded fabric panels facing the racing surface.
	var face := Basis(b.z*side,Vector3.UP,-b.x*side).orthonormalized()
	for i in range(2):
		var panel := _ground(front+b.z*(i-0.5)*2.5)+Vector3.UP*0.65
		_box(panel,Vector3(2.42,0.62,0.055),NAVY,face)
		_logo(panel-face.x*0.88+face.z*0.04,face,0.11)
		_label(panel+face.x*0.28+face.z*0.04,"CIRCUIT RALLY",face,1.60)
	_flag(_ground(center+b.z*3.4),b,TEAL)
	var stand := _edge(f,side,10.0)
	if _safe(stand,4.0,d):
		for i in range(3):
			var step := stand+b.x*side*(float(i)-1.0)*0.85
			_box(step+Vector3.UP*(0.23+float(i)*0.34),Vector3(0.85,0.46+float(i)*0.68,5.4),NAVY,b)
			_box(step+Vector3.UP*(0.50+float(i)*0.68),Vector3(0.72,0.12,5.2),TEAL,b)
		_box(stand+b.x*side*1.7+Vector3.UP*1.5,Vector3(0.08,1.4,5.5),WHITE,b)
		_flag(stand+b.z*3.0,b,GOLD)
	return true

func _service(pf: Dictionary) -> bool:
	var xy: Vector2 = pf.center
	var center := Vector3(xy.x,float(pf.height),xy.y)
	var f := route.data.sample_at(float(pf.distance))
	var b := _basis(f)
	for i in range(3):
		var p := _ground(center+b.z*(i-1)*6.0)
		if _safe(p,3.0,float(pf.distance)):
			_tent(p,b,[NAVY,TEAL,WHITE][i])
			_flag(p+b.x*2.8,b,GOLD)
	for i in range(2):
		var p := _ground(center+b.x*6.5+b.z*(i-0.5)*7.0)
		if _safe(p,3.0,float(pf.distance)):
			_van(p,b,i==0)
	var sign := _ground(center-b.x*5.0)
	_box(sign+Vector3.UP*1.5,Vector3(4.0,0.85,0.15),NAVY,b)
	_label(sign+Vector3.UP*1.5+b.z*0.09,"SERVICE PARK" if float(pf.distance)<100 else "PARC FERMÉ",b,3.7)
	var banner := _ground(center+b.z*10.0)
	if _safe(banner,2.0,float(pf.distance)):
		_box(banner+Vector3.UP*1.25,Vector3(3.8,1.1,0.12),NAVY,b)
		_label(banner+Vector3.UP*1.25+b.z*0.07,"VALLE ANDINO",b,3.4,GOLD)
	return true

func _km(d: float) -> bool:
	var f := route.data.sample_at(d)
	if int(f.flags)&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL):
		return false
	var b := _basis(f)
	var p := _edge(f,1.0,2.1)
	if not _safe(p,0.45,d):
		return false
	_box(p+Vector3.UP*0.7,Vector3(0.09,1.4,0.09),NAVY,b)
	_box(p+Vector3.UP*1.48,Vector3(0.8,0.62,0.10),NAVY,b)
	_label(p+Vector3.UP*1.48+b.z*0.06,"%02d KM" % int(round(d/1000.0)),b,0.72,GOLD)
	return true

func _sector_sign(d: float) -> bool:
	var f := route.data.sample_at(d)
	if int(f.flags)&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL):
		return false
	var b := _basis(f)
	for side: float in [1.0,-1.0]:
		var p := _edge(f,side,3.7)
		if not _safe(p,1.7,d):
			continue
		var face := b*Basis(Vector3.UP,-side*0.23)
		for x: float in [-1.15,1.15]:
			_box(p+face.x*x+Vector3.UP*1.25,Vector3(0.12,2.50,0.14),NAVY,face)
		var panel := p+Vector3.UP*1.95
		_box(panel,Vector3(2.6,1.05,0.11),NAVY,face)
		_box(panel+Vector3.UP*0.49,Vector3(2.6,0.08,0.13),GOLD,face)
		_label(panel+Vector3.UP*0.23+face.z*0.07,"VALLE ANDINO",face,1.65,GOLD)
		_label(panel-Vector3.UP*0.12+face.z*0.07,SECTORS[clampi(int(f.sector)-1,0,5)],face,2.45)
		return true
	return false

func _build(parent: Node3D,index: int) -> Dictionary:
	var seg: Dictionary = route.data.segments[index]
	var start := float(seg.start)
	var end := float(seg.end)
	var counts := {"gates":0,"zones":0,"service":0,"markers":0,"parts":0,"sector_signs":0}
	for d: float in [22.0,route.stage_length()-12.0]:
		if d>=start and d<end:
			_gate(d,d>100.0)
			counts.gates+=1
	for sector: Dictionary in route.data.sectors:
		var at := float(sector.start)+35.0
		if at>=start and at<end:
			if _sector_sign(at):
				counts.sector_signs+=1
	for pf: Dictionary in route.terrain.platforms:
		var d := float(pf.distance)
		if d>=start and d<end and str(pf.name) in ["parque_asistencia_salida","parque_cerrado_meta"]:
			if _service(pf):
				counts.service+=1
	for ev: Dictionary in route.data.events:
		if str(ev.type)!="spectators":
			continue
		var d := float(ev.start)+12.0
		while d<float(ev.end)-8.0:
			if d>=start and d<end:
				if _spectator_zone(d,1.0) or _spectator_zone(d,-1.0):
					counts.zones+=1
			d+=55.0
	var km := maxf(1000.0,ceilf(start/1000.0)*1000.0)
	while km<end and km<route.stage_length()-50.0:
		if _km(km):
			counts.markers+=1
		km+=1000.0
	var node := Node3D.new()
	node.name="EventDressing"
	parent.add_child(node)
	for key: String in groups:
		var parts := key.split(":")
		var mesh: PrimitiveMesh
		match parts[0]:
			"pyramid":
				var cone := CylinderMesh.new()
				cone.top_radius=0.0
				cone.bottom_radius=0.5
				cone.height=1.0
				cone.radial_segments=4
				mesh=cone
			"cylinder":
				var cylinder := CylinderMesh.new()
				cylinder.top_radius=0.5
				cylinder.bottom_radius=0.5
				cylinder.height=1.0
				cylinder.radial_segments=10
				mesh=cylinder
			"sphere":
				var sphere := SphereMesh.new()
				sphere.radius=0.5
				sphere.height=1.0
				sphere.radial_segments=6
				sphere.rings=3
				mesh=sphere
			_:
				var box := BoxMesh.new()
				box.size=Vector3.ONE
				mesh=box
		var mat := StandardMaterial3D.new()
		mat.albedo_color=Color("#"+parts[1])
		mat.roughness=0.85
		mesh.material=mat
		var transforms: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i,transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh=mm
		mi.visibility_range_end=350.0
		node.add_child(mi)
		counts.parts+=transforms.size()
	for info: Dictionary in labels:
		var label := Label3D.new()
		label.text=info.text
		label.font_size=72
		label.pixel_size=float(info.size)/(maxi(1,label.text.length())*42.0)
		label.modulate=info.color
		label.outline_size=0
		label.double_sided=true
		label.transform=Transform3D(info.basis,info.pos)
		label.visibility_range_end=160.0
		node.add_child(label)
	print("VALLE_EVENT ",index," ",counts)
	return counts
