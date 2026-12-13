extends Node3D
## Experimental free drive. Uses existing gameplay and road height contracts.
var route: RallyRoute
var world: RallyWorld3D
var player: ArcadeCarController3D
var camera: RaceCamera3D
var label: Label
var centered := true
var distance := 5.0
var built := {}
var check_time := 0.0
var tree_mesh: Mesh
const ROOT := "res://assets/" + "rally/valle_andino/" # Optional private pack, validated at runtime.
var catalogs := {}
var meshes := {}
var occupied: Array[Vector4] = []
var rng := RandomNumberGenerator.new()
var full_art := false
var smoke := false
var smoke_time := 0.0
var smoke_start := Vector3.ZERO
## Rivales con los otros modelos GT: las libreas de rival eligen GT-R2, GT-R3 y GT-R4.
const RIVAL_COUNT := 5
const RIVAL_GAP := 30.0
var rivals: Array[AIRacer3D] = []

func _ready() -> void:
	InputActions.register_defaults()
	smoke = OS.get_cmdline_user_args().has("smoke")
	add_child(LightingRig3D.new())
	route = RallyRoute.new()
	add_child(route)
	world = RallyWorld3D.attach(route)
	world.build_base()
	_load_art_catalogs()
	player = ArcadeCarController3D.new()
	player.track = route
	add_child(player)
	# Use existing GT-R1 visual selection and presentation stack.
	VehiclePresenter3D.attach(player, player.state, Color("#ef4052"), route)
	camera = RaceCamera3D.new()
	camera.target = player
	camera.state = player.state
	camera.far = 12000.0
	add_child(camera)
	_apply_camera()
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(20, 16)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	ui.add_child(label)
	_spawn(5.0)
	_spawn_rivals()
	print("VALLE_PLAYTEST_READY length=", route.stage_length(), " segments=", world.segment_count())
	if smoke:
		call_deferred("_smoke")

func _apply_camera() -> void:
	camera.drift_follow_gain = 0.025 if centered else 0.075
	camera.drift_follow_limit = 0.35 if centered else 1.05
	camera.drift_look_gain = 0.08 if centered else 0.26
	camera.drift_look_limit = 0.85 if centered else 3.0
	camera.max_camera_roll_deg = 0.75 if centered else 2.4

func _spawn(d: float) -> void:
	distance = clampf(d, 5.0, route.stage_length()-5.0)
	_stream(distance)
	player.global_transform = route.spawn_transform(distance, player.ride_height)
	player.rotation.x = 0.0
	player.rotation.z = 0.0
	player.reset_dynamics()
	var forward := -player.global_transform.basis.z.normalized()
	camera.global_position = player.global_position + Vector3.UP * camera.height - forward * camera.follow_distance
	camera._smoothed_target = player.global_position + forward * camera.look_ahead
	camera._smoothed_roll = 0.0
	camera.look_at(camera._smoothed_target, Vector3.UP)

## Coloca los rivales escalonados por delante del jugador, alternando carril.
func _spawn_rivals() -> void:
	var styles := ["smooth", "balanced", "late_braker", "drifter", "aggressive"]
	for i in range(RIVAL_COUNT):
		var ai: AIRacer3D
		if i < rivals.size():
			ai = rivals[i]
		else:
			ai = AIRacer3D.new()
			ai.name = "Rival%d" % (i + 1)
			ai.track = route
			ai.speed_mps = 22.0 + float(i) * 0.8
			ai.driver_skill = clampf(0.82 + float(i) * 0.03, 0.0, 1.0)
			ai.aggression = clampf(0.38 + float(i) * 0.12, 0.0, 1.0)
			ai.driving_style = styles[i]
			ai.line_phase = float(i) * 1.37
			ai.lane_offset = 0.9 if i % 2 == 0 else -0.9
			add_child(ai)
			VehiclePresenter3D.attach(ai, ai.state, VehicleLiveries.rival(i), route)
			rivals.append(ai)
		var d := clampf(distance + RIVAL_GAP * float(i + 1), 5.0, route.stage_length() - 5.0)
		ai.progress_ratio = d / route.get_length()
		var spawn := route.spawn_transform(d, ai.ride_height)
		spawn.origin += spawn.basis.x * ai.lane_offset
		ai.global_transform = spawn
		ai.reset_dynamics()

func _segment_at(d: float) -> int:
	for s: Dictionary in route.data.segments:
		if d <= float(s.end):
			return int(s.index)
	return world.segment_count()-1

func _stream(d: float) -> void:
	var index := _segment_at(d)
	for s: int in range(maxi(0,index-1),mini(world.segment_count(),index+3)):
		if not built.has(s):
			var node := world.build_segment(s)
			_decorate(node, s)
			built[s] = true
	for s: int in built.keys():
		if s < index-1 or s > index+2:
			world.free_segment(s)
			built.erase(s)

func _load_art_catalogs() -> void:
	for family: String in ["architecture","vegetation","natural","infrastructure"]:
		var path := ROOT+family+"/catalog.json"
		if not FileAccess.file_exists(path):
			catalogs.clear()
			return
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for a: Dictionary in data.assets:
			for lod: Dictionary in a.lods:
				if not FileAccess.file_exists(str(lod.file)):
					catalogs.clear()
					return
			catalogs[a.name] = a
	full_art = catalogs.size() == 24
	print("VALLE_ART_MODE full=",full_art," models=",catalogs.size())

func _decorate(node: Node3D, index: int) -> void:
	if full_art:
		decorate(node,index)
		return

	# Internal procedural placeholder scenery; no unverified external models.
	if tree_mesh == null:
		var mesh := SphereMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 4
		mesh.radius = 1.0
		mesh.height = 2.8
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#416746")
		mat.roughness = 1.0
		mesh.material = mat
		tree_mesh = mesh
	var seg: Dictionary = route.data.segments[index]
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = 55129 + index
	var transforms: Array[Transform3D] = []
	for step in range(int(seg.start)+15,int(seg.end)-15,18):
		var frame := route.data.sample_at(float(step))
		if (int(frame.flags) & (RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL)) != 0:
			continue
		for side: float in [-1.0,1.0]:
			var right: Vector3 = frame.right
			var p: Vector3 = frame.point
			p += right * side * (float(frame.width)*0.5 + 8.0 + local_rng.randf_range(0.0,12.0))
			if route.is_on_track(p, 4.0):
				continue
			p.y = route.terrain_height(p) + 2.0
			var scale := local_rng.randf_range(1.0,2.0)
			transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(scale,scale,scale)),p))
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = tree_mesh
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i,transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	node.add_child(instance)

func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	check_time += delta
	if check_time >= 0.2:
		check_time = 0.0
		distance = route.distance_at(player.global_position,distance)
		_stream(distance)
		if full_art:
			update_lods()
	if not smoke:
		var sector := route.data.sector_at(distance)
		label.text = "VALLE ANDINO | %s | %.2f / %.2f km | %.0f km/h\nCámara %s • %s | WASD / flechas • ESP freno • SHIFT turbo\nC: cámara A/B   P: piloto auto   F1–F6: sector   R: recuperar   N: rivales delante   ESC: salir\nArte: %s | sin barreras ni cronometraje oficial" % [sector.name,distance/1000.0,route.stage_length()/1000.0,player.speed_kmh,"B centrada" if centered else "A actual","AUTO" if player.autopilot_enabled else "MANUAL","24 modelos originales" if full_art else "paquete no instalado"]

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_C:
			centered = not centered
			_apply_camera()
		KEY_P:
			player.autopilot_enabled = not player.autopilot_enabled
		KEY_R:
			_spawn(distance)
		KEY_N:
			_spawn_rivals()
		KEY_ESCAPE:
			get_tree().quit()
		_:
			if event.physical_keycode >= KEY_F1 and event.physical_keycode <= KEY_F6:
				var idx := int(event.physical_keycode - KEY_F1)
				_spawn(float(route.data.sectors[idx].start)+5.0)

func _smoke() -> void:
	player.input_enabled = false
	for i in range(route.data.sectors.size()):
		var d := float(route.data.sectors[i].start)+5.0
		_spawn(d)
		await get_tree().physics_frame
		assert(absf(route.distance_at(player.global_position,d)-d)<2.0)
		assert(built.has(_segment_at(d)))
		print("VALLE_SECTOR_OK ",i+1," ",d)
	_spawn(route.stage_length()-5.0)
	assert(built.has(world.segment_count()-1))
	_spawn(5.0)
	centered = false
	_apply_camera()
	assert(is_equal_approx(camera.drift_follow_limit,1.05))
	centered = true
	_apply_camera()
	assert(is_equal_approx(camera.drift_follow_limit,0.35))
	player.input_enabled = true
	var start := player.global_position
	Input.action_press("accelerate")
	for i in range(180):
		await get_tree().physics_frame
	Input.action_release("accelerate")
	assert(player.global_position.distance_to(start)>2.0)
	print("HGE_VALLE_PLAYTEST_OK distance_moved=",player.global_position.distance_to(start)," full_art=",full_art)
	get_tree().quit()

func mesh_for(asset: String,lod: int) -> Mesh:
	var key := "%s:%d" % [asset,lod]
	if meshes.has(key):
		return meshes[key]
	var path: String = catalogs[asset].lods[lod].file
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path,state)!=OK:
		return null
	var obj := doc.generate_scene(state)
	var children := obj.find_children("*","MeshInstance3D",true,false)
	if children.is_empty():
		obj.free()
		return null
	var mi := children[0] as MeshInstance3D
	var result := mi.mesh
	obj.free()
	meshes[key] = result
	return result

func decorate(parent: Node3D,idx: int) -> void:
	var seg: Dictionary = route.data.segments[idx]
	var groups := {}
	occupied.clear()
	rng.seed = 198421+idx*137
	var d := float(seg.start)+8.0
	while d < float(seg.end)-8.0:
		var f := route.data.sample_at(d)
		var sector := int(f.sector)
		if (int(f.flags)&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL))!=0:
			d += 12.0
			continue
		for side: int in [-1,1]:
			var cliff := RallyRouteData.FLAG_CLIFF_LEFT if side<0 else RallyRouteData.FLAG_CLIFF_RIGHT
			if (int(f.flags)&cliff)!=0:
				continue
			match sector:
				1:
					if int(d/8.0)%5!=0:
						var building := "town_shop_ochre" if rng.randf()<0.25 else "town_house_teal"
						if idx==0 and d>95.0 and d<104.0 and side==1:
							building="town_church"
						place(groups,f,side,building,6.7,1,1.0,true)
					place(groups,f,side,"broad_tree",18.0+rng.randf_range(0.0,8.0),2,0.9,false)
				2:
					for off in [4.0,6.8,9.6,12.4,15.2,18.0,20.8]:
						place(groups,f,side,"coffee_bush",off,2,rng.randf_range(0.85,1.15),false)
					if rng.randf()<0.5:
						place(groups,f,side,"plantain",21.0,2,1.0,false)
					if rng.randf()<0.25:
						place(groups,f,side,"wax_palm",26.0,2,1.0,false)
					if int(d/12.0)%12==0:
						place(groups,f,side,"coffee_finca_two_story",11.0,1,1.0,true)
				3:
					place(groups,f,side,"moss_boulder",6.0+rng.randf_range(0.0,7.0),2,1.0,false)
					place(groups,f,side,"cloud_tree",20.0+rng.randf_range(0.0,12.0),2,1.0,false)
					place(groups,f,side,"fern",4.0,2,1.0,false)
				4:
					place(groups,f,side,"frailejon",4.5,2,1.0,false)
					place(groups,f,side,"tussock_grass",8.0,2,1.0,false)
					place(groups,f,side,"moss_boulder",14.0,2,1.0,false)
				5:
					place(groups,f,side,"rock_outcrop",16.0,2,1.0,false)
					place(groups,f,side,"fern",5.0,2,1.0,false)
					place(groups,f,side,"river_boulder_cluster",10.0,2,1.0,false)
				6:
					for off in [9.0,20.0,34.0]:
						var tree := "cloud_tree" if rng.randf()<0.6 else "broad_tree"
						place(groups,f,side,tree,off,2,rng.randf_range(0.8,1.15),false)
					place(groups,f,side,"fern",4.0,2,1.0,false)
		d += 8.0 if sector==1 else (3.0 if sector==2 else 10.0)
	var total := 0
	for key: String in groups:
		var parts := key.split(":")
		var mesh := mesh_for(parts[0],2)
		if mesh==null:
			continue
		var transforms: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i,transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = parts[0]+"_"+parts[2]
		mi.set_meta("asset",parts[0])
		mi.set_meta("lod",2)
		var center := Vector3.ZERO
		for tr: Transform3D in transforms:
			center += tr.origin
		mi.set_meta("center",center/float(transforms.size()))
		mi.multimesh = mm
		parent.add_child(mi)
		total += transforms.size()
	print("DECORATED ",idx," instances=",total," batches=",groups.size())

func place(groups: Dictionary,f: Dictionary,side: int,asset: String,offset: float,lod: int,scale: float,face_road: bool) -> void:
	var a: Dictionary = catalogs[asset]
	var dims: Array = a.dimensions_m_xyz
	var radius := maxf(float(dims[0]),float(dims[2]))*scale*0.52
	var right: Vector3 = f.right
	right = Vector3(right.x,0,right.z).normalized()
	var pos: Vector3 = f.point
	pos += right*float(side)*(float(f.width)*0.5+RallyRoute.SHOULDER+offset)
	# Conservative exclusion around every nearby road sample, including other bends.
	for i in route.data.samples_near(pos.x,pos.z,radius+15.0):
		var q: Vector3 = route.data.positions[i]
		if Vector2(pos.x-q.x,pos.z-q.z).length()<float(route.data.widths[i])*0.5+RallyRoute.SHOULDER+radius+1.0:
			return
	pos.y = route.terrain_height(pos)
	var slope := maxf(absf(route.terrain_height(pos+Vector3(radius,0,0))-pos.y),absf(route.terrain_height(pos+Vector3(0,0,radius))-pos.y))
	if slope > maxf(0.45,radius*(0.35 if face_road else 0.85)):
		return
	for o: Vector4 in occupied:
		if Vector2(o.x-pos.x,o.z-pos.z).length() < (o.w+radius)*0.8:
			return
	occupied.append(Vector4(pos.x,pos.y,pos.z,radius))
	var yaw := rng.randf_range(-PI,PI)
	if face_road:
		var toward := -right*float(side)
		yaw = atan2(-toward.x,-toward.z)
	var basis := Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale)
	var key := "%s:%d:%d" % [asset,lod,int(float(f.distance)/40.0)]
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(basis,pos))

func update_lods() -> void:
	for idx: int in built:
		var seg := world.build_segment(idx)
		for child in seg.get_children():
			if not child is MultiMeshInstance3D or not child.has_meta("asset"):
				continue
			var mi := child as MultiMeshInstance3D
			var center: Vector3 = mi.get_meta("center")
			var dist := camera.position.distance_to(center)
			var lod := 0 if dist<45.0 else (1 if dist<125.0 else 2)
			if lod!=int(mi.get_meta("lod")):
				var mesh := mesh_for(str(mi.get_meta("asset")),lod)
				if mesh!=null:
					mi.multimesh.mesh = mesh
					mi.set_meta("lod",lod)
