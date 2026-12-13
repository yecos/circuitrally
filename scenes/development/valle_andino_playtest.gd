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
var smoke := false
var smoke_time := 0.0
var smoke_start := Vector3.ZERO

func _ready() -> void:
	InputActions.register_defaults()
	smoke = OS.get_cmdline_user_args().has("smoke")
	add_child(LightingRig3D.new())
	route = RallyRoute.new()
	add_child(route)
	world = RallyWorld3D.attach(route)
	world.build_base()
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

func _decorate(node: Node3D, index: int) -> void:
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
	var rng := RandomNumberGenerator.new()
	rng.seed = 55129 + index
	var transforms: Array[Transform3D] = []
	for step in range(int(seg.start)+15,int(seg.end)-15,18):
		var frame := route.data.sample_at(float(step))
		if (int(frame.flags) & (RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL)) != 0:
			continue
		for side: float in [-1.0,1.0]:
			var right: Vector3 = frame.right
			var p: Vector3 = frame.point
			p += right * side * (float(frame.width)*0.5 + 8.0 + rng.randf_range(0.0,12.0))
			if route.is_on_track(p, 4.0):
				continue
			p.y = route.terrain_height(p) + 2.0
			var scale := rng.randf_range(1.0,2.0)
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
	if not smoke:
		var sector := route.data.sector_at(distance)
		label.text = "VALLE ANDINO | %s | %.2f / %.2f km | %.0f km/h\nCámara %s • %s | WASD / flechas • ESP freno • SHIFT turbo\nC: cámara A/B   P: piloto auto   F1–F6: sector   R: recuperar   ESC: salir\nPrueba experimental — sin barreras ni cronometraje oficial" % [sector.name,distance/1000.0,route.stage_length()/1000.0,player.speed_kmh,"B centrada" if centered else "A actual","AUTO" if player.autopilot_enabled else "MANUAL"]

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
	print("HGE_VALLE_PLAYTEST_OK distance_moved=",player.global_position.distance_to(start))
	get_tree().quit()
