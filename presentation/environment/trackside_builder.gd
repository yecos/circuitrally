class_name TracksideBuilder3D
extends Node3D
## Entorno del circuito: boxes, gradas, público, vegetación, señales y paisaje.
##
## Coloca todo fuera de la envolvente de seguridad que calcula TrackSpline y no crea
## colisiones.

var track: TrackSpline
## Vehículo que entra en boxes; anima al equipo mientras recibe servicio.
var vehicle_state: VehicleState

var _animated_flags: Array[Node3D] = []
var _pit_crew_bodies: MultiMeshInstance3D
var _pit_crew_helmets: MultiMeshInstance3D
var _pit_crew_arms: MultiMeshInstance3D
var _pit_crew_body_bases: Array[Transform3D] = []
var _pit_crew_helmet_bases: Array[Transform3D] = []
var _pit_crew_arm_bases: Array[Transform3D] = []

func _process(_delta: float) -> void:
	var clock := Time.get_ticks_msec() * 0.001
	for i in range(_animated_flags.size()):
		var flag := _animated_flags[i]
		if not is_instance_valid(flag):
			continue
		var phase := clock * (2.8 + float(i % 3) * 0.22) + float(i) * 1.37
		flag.rotation.z = sin(phase) * 0.12
		flag.rotation.y = sin(phase * 0.71) * 0.08
	_animate_pit_crew(clock)

func _spawn_safe_trackside_asset(
	root: Node3D,
	asset_name: String,
	ratio: float,
	side: float,
	extra_clearance: float,
	scale_value: float = 1.0,
	yaw_offset_degrees: float = 0.0
) -> Node3D:
	if track == null:
		return null

	# Validate the position before instancing: a rejected prop must never leave an
	# orphan node (and its GLB resources) behind on every trackside rebuild.
	var frame := track.get_world_transform_at_ratio(ratio)
	var barrier_offset := track.get_barrier_offset(side, ratio)
	var prop_offset := barrier_offset + extra_clearance
	if track.trackside_offset_conflicts(ratio, side, prop_offset):
		return null

	var asset := AssetLibrary3D.instantiate_asset(asset_name)
	if asset == null:
		return null
	var visual_variant := int(floor(fposmod(ratio, 1.0) * 997.0 + absf(side) * 17.0)) % 4
	if asset_name.begins_with("tree_"):
		AssetLibrary3D.style_tree(asset, visual_variant)

	var target := frame.origin + frame.basis.x * side * prop_offset
	target.y = TerrainProfile.height_at(target.x, target.z)

	var forward := -frame.basis.z.normalized()
	var yaw := atan2(forward.x, forward.z) + deg_to_rad(yaw_offset_degrees)

	root.add_child(asset)
	asset.global_position = target
	asset.rotation.y = yaw
	if asset_name.begins_with("tree_"):
		var width_scale: float = float([0.82, 0.95, 1.08, 0.90][visual_variant])
		var height_scale: float = float([1.22, 0.94, 1.08, 1.30][visual_variant])
		asset.scale = Vector3(scale_value * width_scale, scale_value * height_scale, scale_value * width_scale)
	else:
		asset.scale = Vector3.ONE * scale_value
	asset.add_to_group("safe_trackside_prop")

	var lod_distance := 120.0
	if asset_name == "grandstand":
		lod_distance = 230.0
	elif asset_name == "light_mast":
		lod_distance = 210.0
	elif asset_name.begins_with("tree_"):
		lod_distance = 155.0
	elif asset_name == "paddock_tent" or asset_name == "service_van":
		lod_distance = 145.0
	AssetLibrary3D.apply_lod(asset, lod_distance, 18.0)
	return asset

func rebuild() -> void:
	if track == null:
		return

	_animated_flags.clear()
	_pit_crew_bodies = null
	_pit_crew_helmets = null
	_pit_crew_arms = null
	for child in get_children():
		child.free()
	var root: Node3D = self

	_build_start_finish_gantry(root)
	_build_pro_pit_complex(root)
	_build_braking_markers(root)
	_build_sponsor_boards(root)
	_build_corner_safety_props(root)
	_build_sector_landmarks(root)
	_build_distant_landscape(root)
	_build_shrub_clusters(root)
	_build_crowd_clusters(root)

	# Spectator zones sit at distinct parts of the lap instead of following the
	# road continuously. This gives the circuit recognizable visual sectors.
	for data in [
		[0.025, -1.0, 10.0, 1.12, 180.0],
		[0.175, 1.0, 12.5, 0.96, 0.0],
		[0.285, 1.0, 11.5, 1.05, 0.0],
		[0.515, -1.0, 12.0, 1.00, 180.0],
		[0.680, -1.0, 13.0, 0.96, 180.0],
		[0.805, 1.0, 10.5, 1.08, 0.0]
	]:
		_spawn_safe_trackside_asset(
			root, "grandstand", float(data[0]), float(data[1]),
			float(data[2]), float(data[3]), float(data[4])
		)

	# A denser but still LOD-controlled forest makes the 2.8 km environment feel
	# occupied without placing geometry close to the racing surface.
	for i in range(64):
		var ratio := fposmod(0.008 + float(i) / 64.0, 1.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		var extra := 10.0 + float((i * 7) % 7) * 2.3
		var scale_value := 0.76 + float(i % 5) * 0.11
		var tree_asset := "tree_pine" if i % 5 == 2 else "tree_lush"
		_spawn_safe_trackside_asset(root, tree_asset, ratio, side, extra, scale_value, float(i * 37))
		if i % 3 == 0:
			var back_tree_asset := "tree_pine" if i % 4 == 0 else "tree_lush"
			_spawn_safe_trackside_asset(root, back_tree_asset, fposmod(ratio + 0.0035, 1.0), side, extra + 7.0, scale_value * 1.12, float(i * 53 + 17))

	# Lighting landmarks around the major braking and spectator zones.
	for data in [
		[0.015, -1.0], [0.085, 1.0], [0.185, -1.0], [0.285, 1.0],
		[0.445, 1.0], [0.515, -1.0], [0.585, -1.0], [0.685, 1.0],
		[0.745, -1.0], [0.805, 1.0], [0.925, 1.0], [0.975, -1.0]
	]:
		var mast := _spawn_safe_trackside_asset(root, "light_mast", float(data[0]), float(data[1]), 6.0, 0.95, 0.0)
		if mast:
			var flood := OmniLight3D.new()
			flood.name = "FloodLight"
			flood.position = Vector3(0.0, 7.5, 0.0)
			flood.light_color = Color("#fff1d0")
			flood.light_energy = 1.65
			flood.omni_range = 28.0
			flood.shadow_enabled = false
			mast.add_child(flood)

	# Paddock support area behind the pit buildings.
	for data in [
		[0.962, 1.0, 18.0, 1.0, 90.0],
		[0.978, 1.0, 19.5, 0.95, 90.0],
		[0.994, 1.0, 18.0, 1.0, 90.0]
	]:
		_spawn_safe_trackside_asset(
			root, "paddock_tent", float(data[0]), float(data[1]),
			float(data[2]), float(data[3]), float(data[4])
		)
	_spawn_safe_trackside_asset(root, "service_van", 0.972, 1.0, 23.0, 0.92, 90.0)
	_spawn_safe_trackside_asset(root, "service_van", 0.988, 1.0, 24.5, 0.92, 90.0)

func _trackside_anchor(ratio: float, side: float, clearance: float, use_track_height: bool = false) -> Dictionary:
	if track == null:
		return {"valid": false}

	var wrapped := fposmod(ratio, 1.0)
	var frame := track.get_world_transform_at_ratio(wrapped)
	var offset := track.get_barrier_offset(side, wrapped) + clearance
	if track.trackside_offset_conflicts(wrapped, side, offset):
		return {"valid": false}

	var origin := frame.origin + frame.basis.x * side * offset
	origin.y = frame.origin.y if use_track_height else TerrainProfile.height_at(origin.x, origin.z)
	var forward := -frame.basis.z.normalized()
	var yaw := atan2(forward.x, forward.z)
	return {
		"valid": true,
		"transform": Transform3D(Basis(Vector3.UP, yaw), origin)
	}

func _make_trackside_material(
	color: Color,
	roughness: float = 0.72,
	metallic: float = 0.0,
	emission: Color = Color(0, 0, 0, 1)
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission.r + emission.g + emission.b > 0.001:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = 1.6
	return material

func _add_trackside_box(
	parent: Node3D,
	name_value: String,
	size: Vector3,
	position_value: Vector3,
	material: Material
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name_value
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = position_value
	node.material_override = material
	parent.add_child(node)
	return node

func _create_dual_label(
	parent: Node3D,
	text_value: String,
	position_value: Vector3,
	font_size_value: int,
	pixel_size_value: float,
	color: Color = Color.WHITE,
	local_yaw_degrees: float = 0.0
) -> void:
	for flip in [false, true]:
		var label := Label3D.new()
		label.text = text_value
		label.font_size = font_size_value
		label.outline_size = maxi(2, int(float(font_size_value) * 0.10))
		label.modulate = color
		label.pixel_size = pixel_size_value
		label.position = position_value + Vector3(0.0, 0.0, 0.07 if not flip else -0.07)
		label.rotation.y = deg_to_rad(local_yaw_degrees) + (PI if flip else 0.0)
		parent.add_child(label)

func _build_start_finish_gantry(root: Node3D) -> void:
	var frame := track.get_world_transform_at_ratio(0.0)
	var forward := -frame.basis.z.normalized()
	var yaw := atan2(forward.x, forward.z)

	var gantry := Node3D.new()
	gantry.name = "StartFinishGantry"
	gantry.global_transform = Transform3D(Basis(Vector3.UP, yaw), frame.origin)
	root.add_child(gantry)

	var steel := _make_trackside_material(Color("#d6dadd"), 0.34, 0.62)
	var dark := _make_trackside_material(Color("#171b20"), 0.48, 0.22)
	var red := _make_trackside_material(Color("#e33b45"), 0.40, 0.12, Color("#5a070a"))
	var left_post_x := -(track.get_barrier_offset(-1.0, 0.0) + 0.9)
	var right_post_x := track.get_barrier_offset(1.0, 0.0) + 0.9
	var center_x := (left_post_x + right_post_x) * 0.5
	var span := right_post_x - left_post_x

	_add_trackside_box(gantry, "PostL", Vector3(0.30, 5.8, 0.30), Vector3(left_post_x, 2.9, 0.0), steel)
	_add_trackside_box(gantry, "PostR", Vector3(0.30, 5.8, 0.30), Vector3(right_post_x, 2.9, 0.0), steel)
	_add_trackside_box(gantry, "Header", Vector3(span + 0.30, 1.15, 0.45), Vector3(center_x, 5.35, 0.0), dark)
	_create_dual_label(gantry, "RED BLUE CIRCUIT", Vector3(0.0, 5.36, 0.0), 54, 0.018)

	for i in range(5):
		var light_material := _make_trackside_material(Color("#351015"), 0.30, 0.05)
		light_material.emission_enabled = true
		light_material.emission = Color("#e33b45")
		light_material.emission_energy_multiplier = 0.0
		var light_node := _add_trackside_box(
			gantry, "StartLight%d" % i, Vector3(0.34, 0.34, 0.18),
			Vector3(-0.82 + float(i) * 0.41, 4.58, -0.24), light_material
		)
		light_node.add_to_group("race_start_light")

func set_start_lights(count: int, green: bool = false) -> void:
	var nodes := get_tree().get_nodes_in_group("race_start_light")
	nodes.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
	for i in range(nodes.size()):
		var mesh := nodes[i] as MeshInstance3D
		if mesh == null or not (mesh.material_override is StandardMaterial3D):
			continue
		var material := mesh.material_override as StandardMaterial3D
		if green:
			material.albedo_color = Color("#0f4a24")
			material.emission = Color("#42f06f")
			material.emission_energy_multiplier = 5.0
		else:
			var enabled := i < count
			material.albedo_color = Color("#e33b45") if enabled else Color("#351015")
			material.emission = Color("#ff3042")
			material.emission_energy_multiplier = 5.2 if enabled else 0.0

func set_race_flag(state: String) -> void:
	var normalized := state.to_lower()
	var flag_meshes := get_tree().get_nodes_in_group("marshal_flag_mesh")
	for i in range(flag_meshes.size()):
		var mesh := flag_meshes[i] as MeshInstance3D
		if mesh == null or not (mesh.material_override is StandardMaterial3D):
			continue
		var material := mesh.material_override as StandardMaterial3D
		var color := Color("#45e271")
		match normalized:
			"yellow":
				color = Color("#f4d447")
			"red":
				color = Color("#e33d49")
			"checkered":
				color = Color.WHITE if i % 2 == 0 else Color("#15171a")
			_:
				color = Color("#45e271")
		material.albedo_color = color
		material.emission_enabled = normalized == "green" or normalized == "red"
		material.emission = color
		material.emission_energy_multiplier = 0.65 if material.emission_enabled else 0.0

func _build_pro_pit_complex(root: Node3D) -> void:
	var pit_root := Node3D.new()
	pit_root.name = "ProPitComplex"
	root.add_child(pit_root)

	var concrete := _make_trackside_material(Color("#b9bbb6"), 0.82, 0.02)
	var graphite := _make_trackside_material(Color("#20252b"), 0.58, 0.18)
	var accent := _make_trackside_material(Color("#d73c42"), 0.46, 0.10)
	var glass := _make_trackside_material(Color("#243b49"), 0.18, 0.10)
	var work_light := _make_trackside_material(Color("#f6f0d8"), 0.28, 0.02, Color("#fff1bd"))
	var cabinet := _make_trackside_material(Color("#b72f36"), 0.56, 0.14)

	for i in range(7):
		var ratio := fposmod(0.962 + float(i) * 0.0034, 1.0)
		var anchor := _trackside_anchor(ratio, 1.0, 6.8, true)
		if not bool(anchor.get("valid", false)):
			continue

		var garage := Node3D.new()
		garage.name = "Garage_%02d" % (i + 1)
		garage.global_transform = anchor.transform
		garage.add_to_group("safe_trackside_prop")
		pit_root.add_child(garage)

		# Open-front garage shell: three walls + floor instead of a solid block.
		# The track-facing side stays open so equipment and crew are actually visible.
		_add_trackside_box(garage, "BackWall", Vector3(0.28, 3.4, 7.6), Vector3(3.46, 1.70, 0.0), concrete)
		_add_trackside_box(garage, "SideWallL", Vector3(7.0, 3.4, 0.24), Vector3(0.0, 1.70, -3.68), concrete)
		_add_trackside_box(garage, "SideWallR", Vector3(7.0, 3.4, 0.24), Vector3(0.0, 1.70, 3.68), concrete)
		_add_trackside_box(garage, "Floor", Vector3(7.0, 0.16, 7.35), Vector3(0.0, 0.08, 0.0), graphite)
		_add_trackside_box(garage, "DoorHeader", Vector3(0.24, 0.50, 7.10), Vector3(-3.54, 2.92, 0.0), graphite)
		_add_trackside_box(garage, "DoorJambL", Vector3(0.24, 2.70, 0.24), Vector3(-3.54, 1.35, -3.43), graphite)
		_add_trackside_box(garage, "DoorJambR", Vector3(0.24, 2.70, 0.24), Vector3(-3.54, 1.35, 3.43), graphite)
		_add_trackside_box(garage, "Fascia", Vector3(0.22, 0.62, 7.35), Vector3(-3.72, 3.18, 0.0), accent)
		_add_trackside_box(garage, "Roof", Vector3(7.55, 0.24, 7.95), Vector3(0.0, 3.52, 0.0), graphite)
		_add_trackside_box(garage, "WorkLight", Vector3(0.10, 0.10, 4.8), Vector3(-1.65, 3.02, 0.0), work_light)
		_add_trackside_box(garage, "ToolCabinet", Vector3(0.75, 1.25, 1.15), Vector3(2.85, 0.64, 2.65), cabinet)
		_add_trackside_box(garage, "Workbench", Vector3(0.72, 0.86, 2.15), Vector3(2.80, 0.45, -2.20), graphite)

		var garage_light := OmniLight3D.new()
		garage_light.name = "GarageLight"
		garage_light.position = Vector3(-1.45, 2.70, 0.0)
		garage_light.light_color = Color("#fff0bd")
		garage_light.light_energy = 0.72
		garage_light.omni_range = 6.5
		garage_light.shadow_enabled = false
		garage.add_child(garage_light)

		_create_dual_label(garage, "PIT %02d" % (i + 1), Vector3(-3.82, 3.18, 0.0), 36, 0.015, Color.WHITE, 90.0)

	_build_pit_crew(pit_root)

	# Race-control tower anchors the start/finish complex.
	var tower_anchor := _trackside_anchor(0.992, -1.0, 14.0, true)
	if bool(tower_anchor.get("valid", false)):
		var tower := Node3D.new()
		tower.name = "RaceControl"
		tower.global_transform = tower_anchor.transform
		tower.add_to_group("safe_trackside_prop")
		pit_root.add_child(tower)
		_add_trackside_box(tower, "Base", Vector3(6.5, 5.6, 7.0), Vector3(0.0, 2.8, 0.0), graphite)
		_add_trackside_box(tower, "GlassBand", Vector3(6.7, 1.25, 7.2), Vector3(0.0, 4.35, 0.0), glass)
		_add_trackside_box(tower, "Roof", Vector3(7.4, 0.35, 7.8), Vector3(0.0, 5.78, 0.0), accent)
		_create_dual_label(tower, "RACE CONTROL", Vector3(0.0, 4.42, -3.68), 34, 0.015)

func _build_pit_crew(pit_root: Node3D) -> void:
	var crew_root := Node3D.new()
	crew_root.name = "PitCrew"
	pit_root.add_child(crew_root)

	var body_transforms: Array[Transform3D] = []
	var helmet_transforms: Array[Transform3D] = []
	var arm_transforms: Array[Transform3D] = []
	for garage_index in range(7):
		var base_ratio := fposmod(0.962 + float(garage_index) * 0.0034, 1.0)
		for crew_index in range(2):
			var ratio := fposmod(base_ratio + (float(crew_index) - 0.5) * 0.00075, 1.0)
			var anchor := _trackside_anchor(ratio, 1.0, 4.35 + float(crew_index) * 0.55, true)
			if not bool(anchor.get("valid", false)):
				continue
			var base: Transform3D = anchor.transform

			var body := base
			body.origin += Vector3.UP * 0.60
			body.basis = base.basis.scaled(Vector3(0.95, 1.0, 0.95))
			body_transforms.append(body)

			var helmet := base
			helmet.origin += Vector3.UP * 1.28
			helmet.basis = base.basis.scaled(Vector3(1.0, 1.0, 1.0))
			helmet_transforms.append(helmet)

			for arm_side in [-1.0, 1.0]:
				var arm := base
				arm.origin += Vector3.UP * 0.78
				arm.origin += base.basis.x.normalized() * arm_side * 0.26
				arm_transforms.append(arm)

	if body_transforms.is_empty():
		return

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.34, 1.04, 0.28)
	body_mesh.material = _make_trackside_material(Color("#20272d"), 0.80, 0.04)
	var body_multi := MultiMesh.new()
	body_multi.transform_format = MultiMesh.TRANSFORM_3D
	body_multi.mesh = body_mesh
	body_multi.instance_count = body_transforms.size()
	for i in range(body_transforms.size()):
		body_multi.set_instance_transform(i, body_transforms[i])
	var bodies := MultiMeshInstance3D.new()
	bodies.name = "PitCrewBodies"
	bodies.multimesh = body_multi
	bodies.visibility_range_end = 125.0
	bodies.visibility_range_end_margin = 18.0
	crew_root.add_child(bodies)
	_pit_crew_bodies = bodies
	_pit_crew_body_bases = body_transforms.duplicate()

	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.15
	helmet_mesh.height = 0.27
	helmet_mesh.radial_segments = 10
	helmet_mesh.rings = 5
	helmet_mesh.material = _make_trackside_material(Color("#d83b43"), 0.42, 0.16)
	var helmet_multi := MultiMesh.new()
	helmet_multi.transform_format = MultiMesh.TRANSFORM_3D
	helmet_multi.mesh = helmet_mesh
	helmet_multi.instance_count = helmet_transforms.size()
	for i in range(helmet_transforms.size()):
		helmet_multi.set_instance_transform(i, helmet_transforms[i])
	var helmets := MultiMeshInstance3D.new()
	helmets.name = "PitCrewHelmets"
	helmets.multimesh = helmet_multi
	helmets.visibility_range_end = 125.0
	helmets.visibility_range_end_margin = 18.0
	crew_root.add_child(helmets)
	_pit_crew_helmets = helmets
	_pit_crew_helmet_bases = helmet_transforms.duplicate()

	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.12, 0.56, 0.12)
	arm_mesh.material = _make_trackside_material(Color("#2a3036"), 0.82, 0.02)
	var arm_multi := MultiMesh.new()
	arm_multi.transform_format = MultiMesh.TRANSFORM_3D
	arm_multi.mesh = arm_mesh
	arm_multi.instance_count = arm_transforms.size()
	for i in range(arm_transforms.size()):
		arm_multi.set_instance_transform(i, arm_transforms[i])
	var arms := MultiMeshInstance3D.new()
	arms.name = "PitCrewArms"
	arms.multimesh = arm_multi
	arms.visibility_range_end = 125.0
	arms.visibility_range_end_margin = 18.0
	crew_root.add_child(arms)
	_pit_crew_arms = arms
	_pit_crew_arm_bases = arm_transforms.duplicate()

func _pit_crew_transform(base: Transform3D, index: int, clock: float, helmet: bool, service_boost: float = 1.0) -> Transform3D:
	var animated := base
	var rate := (2.7 + float(index % 2) * 0.22) if helmet else (2.4 + float(index % 3) * 0.18)
	var phase := clock * rate + float(index) * 0.83
	var bob := 0.045 if helmet else 0.035
	var sway := 0.055 if helmet else 0.045
	animated.origin += Vector3.UP * sin(phase) * bob * service_boost
	animated.origin += base.basis.x.normalized() * sin(phase * 0.61) * sway * service_boost
	return animated

func _animate_pit_crew(clock: float) -> void:
	if _pit_crew_bodies == null or _pit_crew_helmets == null or _pit_crew_arms == null:
		return
	if _pit_crew_bodies.multimesh == null or _pit_crew_helmets.multimesh == null or _pit_crew_arms.multimesh == null:
		return

	var service_boost := 1.75 if vehicle_state and vehicle_state.pit_servicing else 1.0
	for i in range(_pit_crew_body_bases.size()):
		var animated := _pit_crew_transform(_pit_crew_body_bases[i], i, clock, false, service_boost)
		_pit_crew_bodies.multimesh.set_instance_transform(i, animated)

	for i in range(_pit_crew_helmet_bases.size()):
		var animated := _pit_crew_transform(_pit_crew_helmet_bases[i], i, clock, true, service_boost)
		_pit_crew_helmets.multimesh.set_instance_transform(i, animated)

	for i in range(_pit_crew_arm_bases.size()):
		var arm := _pit_crew_arm_bases[i]
		var phase := clock * (3.0 + float(i % 4) * 0.17) + float(i) * 0.47
		arm.origin += Vector3.UP * sin(phase) * 0.025 * service_boost
		arm.origin += arm.basis.z.normalized() * sin(phase * 0.82) * 0.075 * service_boost
		_pit_crew_arms.multimesh.set_instance_transform(i, arm)

func _create_brake_marker(
	root: Node3D,
	ratio: float,
	side: float,
	text_value: String
) -> void:
	var anchor := _trackside_anchor(ratio, side, 1.8, false)
	if not bool(anchor.get("valid", false)):
		return

	var marker := Node3D.new()
	marker.name = "Brake_%s" % text_value
	marker.global_transform = anchor.transform
	marker.add_to_group("safe_trackside_prop")
	root.add_child(marker)

	var white := _make_trackside_material(Color("#f3f1ea"), 0.70, 0.02)
	var dark := _make_trackside_material(Color("#24272a"), 0.74, 0.0)
	_add_trackside_box(marker, "Post", Vector3(0.12, 1.25, 0.12), Vector3(0.0, 0.62, 0.0), dark)
	_add_trackside_box(marker, "Board", Vector3(1.20, 1.35, 0.10), Vector3(0.0, 1.55, 0.0), white)
	_create_dual_label(marker, text_value, Vector3(0.0, 1.56, 0.0), 46, 0.020, Color("#16191b"))

func _build_braking_markers(root: Node3D) -> void:
	var brake_root := Node3D.new()
	brake_root.name = "BrakeMarkers"
	root.add_child(brake_root)
	var length := track.get_length()
	var corners := [0.088, 0.449, 0.575, 0.747, 0.807, 0.933]

	for corner_ratio in corners:
		var signed_curve := track.signed_curvature_at_distance(float(corner_ratio) * length)
		var outside_side := 1.0 if signed_curve >= 0.0 else -1.0
		for distance_m in [150.0, 100.0, 50.0]:
			var ratio := fposmod(float(corner_ratio) - distance_m / length, 1.0)
			_create_brake_marker(brake_root, ratio, outside_side, str(int(distance_m)))

func _create_sponsor_board(
	root: Node3D,
	ratio: float,
	side: float,
	text_value: String,
	color: Color
) -> void:
	var anchor := _trackside_anchor(ratio, side, 3.0, false)
	if not bool(anchor.get("valid", false)):
		return
	var board := Node3D.new()
	board.name = "Sponsor_" + text_value.replace(" ", "_")
	board.global_transform = anchor.transform
	board.add_to_group("safe_trackside_prop")
	root.add_child(board)

	var panel := _make_trackside_material(color, 0.54, 0.05)
	var steel := _make_trackside_material(Color("#bfc5c8"), 0.42, 0.55)
	_add_trackside_box(board, "Panel", Vector3(5.6, 1.55, 0.12), Vector3(0.0, 1.75, 0.0), panel)
	_add_trackside_box(board, "PostL", Vector3(0.10, 1.55, 0.10), Vector3(-2.3, 0.78, 0.0), steel)
	_add_trackside_box(board, "PostR", Vector3(0.10, 1.55, 0.10), Vector3(2.3, 0.78, 0.0), steel)
	_create_dual_label(board, text_value, Vector3(0.0, 1.76, 0.0), 42, 0.015)

func _build_sponsor_boards(root: Node3D) -> void:
	var board_root := Node3D.new()
	board_root.name = "SponsorBoards"
	root.add_child(board_root)
	var entries := [
		[0.165, -1.0, "HERMES RACING", Color("#20252d")],
		[0.205, -1.0, "RED BLUE", Color("#c92f3b")],
		[0.305, 1.0, "APEX", Color("#245fa9")],
		[0.355, 1.0, "MOTORSPORT", Color("#20252d")],
		[0.525, -1.0, "RACE LAB", Color("#c92f3b")],
		[0.615, 1.0, "HERMES", Color("#245fa9")],
		[0.695, 1.0, "RED BLUE", Color("#20252d")],
		[0.825, -1.0, "APEX", Color("#c92f3b")]
	]
	for data in entries:
		_create_sponsor_board(
			board_root, float(data[0]), float(data[1]), String(data[2]), data[3]
		)

func _build_corner_safety_props(root: Node3D) -> void:
	var safety_root := Node3D.new()
	safety_root.name = "CornerSafety"
	root.add_child(safety_root)
	var length := track.get_length()
	var corners := [0.088, 0.449, 0.575, 0.747, 0.807, 0.933]

	for corner_index in range(corners.size()):
		var ratio := float(corners[corner_index])
		var signed_curve := track.signed_curvature_at_distance(ratio * length)
		var outside_side := 1.0 if signed_curve >= 0.0 else -1.0
		for j in range(3):
			var stack_ratio := fposmod(ratio + (float(j) - 1.0) * 0.0022, 1.0)
			_spawn_safe_trackside_asset(
				safety_root, "tire_stack", stack_ratio, outside_side,
				1.4 + float(j) * 0.25, 0.92 + float(j) * 0.04, float(j * 18)
		)
		# Cones mark the service-side edge near the highest-speed braking zones.
		if corner_index in [0, 1, 5]:
			for j in range(4):
				_spawn_safe_trackside_asset(
					safety_root, "track_cone",
					fposmod(ratio - 0.010 + float(j) * 0.0017, 1.0),
					-outside_side, 1.2, 0.82, 0.0
				)

func _build_sector_landmarks(root: Node3D) -> void:
	var landmark_root := Node3D.new()
	landmark_root.name = "SectorLandmarks"
	root.add_child(landmark_root)

	_create_sector_bridge(landmark_root, 0.335, "SECTOR 2", Color("#245fa9"))
	_create_sector_bridge(landmark_root, 0.665, "SECTOR 3", Color("#c93440"))

	var marshal_data := [
		[0.075, -1.0], [0.205, 1.0], [0.365, -1.0], [0.525, 1.0],
		[0.705, -1.0], [0.865, 1.0]
	]
	for i in range(marshal_data.size()):
		var ratio := float(marshal_data[i][0])
		var side := float(marshal_data[i][1])
		var anchor := _trackside_anchor(ratio, side, 3.4, false)
		if not bool(anchor.get("valid", false)):
			continue

		var hut := Node3D.new()
		hut.name = "MarshalPost_%02d" % (i + 1)
		hut.global_transform = anchor.transform
		hut.add_to_group("safe_trackside_prop")
		landmark_root.add_child(hut)

		var shell := _make_trackside_material(Color("#e8e1cf"), 0.82, 0.01)
		var dark := _make_trackside_material(Color("#252b30"), 0.55, 0.12)
		var safety := _make_trackside_material(Color("#f05a32"), 0.58, 0.02)
		var glass := _make_trackside_material(Color("#24434f"), 0.24, 0.10)
		_add_trackside_box(hut, "Cabin", Vector3(2.8, 2.2, 2.4), Vector3(0.0, 1.10, 0.0), shell)
		_add_trackside_box(hut, "Window", Vector3(2.0, 0.78, 0.10), Vector3(0.0, 1.45, -1.24), glass)
		_add_trackside_box(hut, "Roof", Vector3(3.15, 0.22, 2.75), Vector3(0.0, 2.30, 0.0), safety)
		_add_trackside_box(hut, "Rail", Vector3(3.3, 0.12, 0.12), Vector3(0.0, 0.85, -1.70), dark)
		_create_dual_label(hut, "M%d" % (i + 1), Vector3(0.0, 2.31, -1.40), 30, 0.014)

		var flag_pivot := Node3D.new()
		flag_pivot.name = "MarshalFlag"
		flag_pivot.position = Vector3(1.65, 2.15, -0.95)
		hut.add_child(flag_pivot)
		_animated_flags.append(flag_pivot)
		_add_trackside_box(flag_pivot, "Pole", Vector3(0.06, 1.45, 0.06), Vector3(0.0, -0.20, 0.0), dark)
		var flag_color := Color("#f4d447") if i % 3 != 1 else Color("#e33d49")
		var flag_material := _make_trackside_material(flag_color, 0.76, 0.0)
		var flag_mesh := _add_trackside_box(flag_pivot, "Flag", Vector3(0.88, 0.48, 0.035), Vector3(0.46, 0.28, 0.0), flag_material)
		flag_mesh.add_to_group("marshal_flag_mesh")

func _create_sector_bridge(
	root: Node3D,
	ratio: float,
	label_text: String,
	accent_color: Color
) -> void:
	var frame := track.get_world_transform_at_ratio(ratio)
	var forward := -frame.basis.z.normalized()
	var yaw := atan2(forward.x, forward.z)
	var left_x := -(track.get_barrier_offset(-1.0, ratio) + 0.9)
	var right_x := track.get_barrier_offset(1.0, ratio) + 0.9
	var center_x := (left_x + right_x) * 0.5
	var span := right_x - left_x

	var bridge := Node3D.new()
	bridge.name = label_text.replace(" ", "_")
	bridge.global_transform = Transform3D(Basis(Vector3.UP, yaw), frame.origin)
	root.add_child(bridge)

	var steel := _make_trackside_material(Color("#c8cdd0"), 0.34, 0.58)
	var panel := _make_trackside_material(accent_color, 0.48, 0.06)
	_add_trackside_box(bridge, "PostL", Vector3(0.24, 5.0, 0.24), Vector3(left_x, 2.5, 0.0), steel)
	_add_trackside_box(bridge, "PostR", Vector3(0.24, 5.0, 0.24), Vector3(right_x, 2.5, 0.0), steel)
	_add_trackside_box(bridge, "Header", Vector3(span + 0.25, 1.05, 0.34), Vector3(center_x, 4.55, 0.0), panel)
	_create_dual_label(bridge, label_text, Vector3(center_x, 4.56, 0.0), 44, 0.016)

func _build_distant_landscape(root: Node3D) -> void:
	var landscape := Node3D.new()
	landscape.name = "DistantLandscape"
	root.add_child(landscape)

	var hill_material_a := _make_trackside_material(Color("#355b37"), 0.98, 0.0)
	var hill_material_b := _make_trackside_material(Color("#476a3f"), 0.98, 0.0)
	var hill_data := [
		[0.07, -1.0, 54.0, Vector3(38.0, 9.0, 25.0)],
		[0.19, 1.0, 62.0, Vector3(46.0, 11.0, 28.0)],
		[0.31, -1.0, 58.0, Vector3(34.0, 8.0, 23.0)],
		[0.44, 1.0, 65.0, Vector3(52.0, 12.0, 31.0)],
		[0.58, -1.0, 57.0, Vector3(40.0, 10.0, 25.0)],
		[0.72, 1.0, 63.0, Vector3(47.0, 11.0, 29.0)],
		[0.84, -1.0, 55.0, Vector3(36.0, 8.5, 24.0)],
		[0.94, 1.0, 60.0, Vector3(44.0, 10.5, 27.0)]
	]

	for i in range(hill_data.size()):
		var ratio := float(hill_data[i][0])
		var side := float(hill_data[i][1])
		var clearance := float(hill_data[i][2])
		var scale_value: Vector3 = hill_data[i][3]
		var anchor := _trackside_anchor(ratio, side, clearance, false)
		if not bool(anchor.get("valid", false)):
			continue
		var hill := MeshInstance3D.new()
		hill.name = "Hill_%02d" % (i + 1)
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 16
		sphere.rings = 8
		hill.mesh = sphere
		hill.global_transform = anchor.transform
		hill.scale = scale_value
		hill.position.y -= scale_value.y * 0.70
		hill.material_override = hill_material_a if i % 2 == 0 else hill_material_b
		landscape.add_child(hill)

func _build_shrub_clusters(root: Node3D) -> void:
	var transforms: Array[Transform3D] = []
	for i in range(96):
		var ratio := fposmod(0.004 + float(i) / 96.0, 1.0)
		var side := -1.0 if (i % 4) < 2 else 1.0
		var clearance := 5.8 + float((i * 5) % 6) * 1.65
		if i % 5 == 0:
			clearance += 6.0
		var anchor := _trackside_anchor(ratio, side, clearance, false)
		if not bool(anchor.get("valid", false)):
			continue
		var transform: Transform3D = anchor.transform
		var scale_value := 0.55 + float((i * 7) % 8) * 0.085
		transform.basis = transform.basis.scaled(Vector3(scale_value * 1.35, scale_value * 0.72, scale_value))
		transform.origin.y += scale_value * 0.62
		transforms.append(transform)

	if transforms.is_empty():
		return

	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radius = 1.0
	shrub_mesh.height = 2.0
	shrub_mesh.radial_segments = 8
	shrub_mesh.rings = 4
	var shrub_material := _make_trackside_material(Color("#244c2c"), 0.98, 0.0)
	shrub_mesh.material = shrub_material

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = shrub_mesh
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i, transforms[i])

	var instance := MultiMeshInstance3D.new()
	instance.name = "ShrubClusters"
	instance.multimesh = multi
	instance.visibility_range_end = 150.0
	instance.visibility_range_end_margin = 20.0
	root.add_child(instance)

func _build_crowd_clusters(root: Node3D) -> void:
	var crowd_root := Node3D.new()
	crowd_root.name = "CrowdClusters"
	root.add_child(crowd_root)

	var palette := [
		Color("#d94a52"),
		Color("#3277c9"),
		Color("#e7c84b")
	]
	var transforms_by_color: Array[Array] = [[], [], []]
	var head_transforms: Array[Transform3D] = []
	var stands := [
		[0.025, -1.0, 10.0],
		[0.175, 1.0, 12.5],
		[0.285, 1.0, 11.5],
		[0.515, -1.0, 12.0],
		[0.680, -1.0, 13.0],
		[0.805, 1.0, 10.5]
	]

	for stand_index in range(stands.size()):
		var ratio := float(stands[stand_index][0])
		var side := float(stands[stand_index][1])
		var clearance := float(stands[stand_index][2])
		var anchor := _trackside_anchor(ratio, side, clearance + 0.8, false)
		if not bool(anchor.get("valid", false)):
			continue
		var base: Transform3D = anchor.transform

		for row in range(4):
			for column in range(8):
				var local_x := -3.2 + float(column) * 0.92
				var local_z := -1.1 + float(row) * 0.72
				var local_y := 0.55 + float(row) * 0.38
				var person := base
				person.origin = base * Vector3(local_x, local_y, local_z)
				var height_scale := 0.88 + float((column + row * 3) % 4) * 0.045
				person.basis = base.basis.scaled(Vector3(0.92, height_scale, 0.92))
				var color_index := (stand_index + row + column) % 3
				transforms_by_color[color_index].append(person)

				var head := base
				head.origin = person.origin + Vector3.UP * (0.50 * height_scale)
				head.basis = base.basis
				head_transforms.append(head)

	for color_index in range(3):
		var transforms: Array = transforms_by_color[color_index]
		if transforms.is_empty():
			continue
		var person_mesh := BoxMesh.new()
		person_mesh.size = Vector3(0.27, 0.72, 0.23)
		var person_material := _make_trackside_material(palette[color_index], 0.84, 0.0)
		person_mesh.material = person_material

		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = person_mesh
		multi.instance_count = transforms.size()
		for i in range(transforms.size()):
			multi.set_instance_transform(i, transforms[i])

		var crowd := MultiMeshInstance3D.new()
		crowd.name = "CrowdColor%d" % (color_index + 1)
		crowd.multimesh = multi
		crowd.visibility_range_end = 190.0
		crowd.visibility_range_end_margin = 24.0
		crowd_root.add_child(crowd)

	if not head_transforms.is_empty():
		var head_mesh := SphereMesh.new()
		head_mesh.radius = 0.115
		head_mesh.height = 0.22
		head_mesh.radial_segments = 8
		head_mesh.rings = 4
		head_mesh.material = _make_trackside_material(Color("#c99a73"), 0.88, 0.0)

		var head_multi := MultiMesh.new()
		head_multi.transform_format = MultiMesh.TRANSFORM_3D
		head_multi.mesh = head_mesh
		head_multi.instance_count = head_transforms.size()
		for i in range(head_transforms.size()):
			head_multi.set_instance_transform(i, head_transforms[i])

		var heads := MultiMeshInstance3D.new()
		heads.name = "CrowdHeads"
		heads.multimesh = head_multi
		heads.visibility_range_end = 165.0
		heads.visibility_range_end_margin = 20.0
		crowd_root.add_child(heads)

## Enciende focos y boxes: 0 de día, 1 de noche.
func set_light_factor(factor: float) -> void:
	_update_environment_lights(self, factor)

func _update_environment_lights(node: Node, factor: float) -> void:
	for child in node.get_children():
		if child is Light3D:
			var light := child as Light3D
			if String(light.name) == "FloodLight":
				light.light_energy = lerpf(0.03, 5.80, factor)
				if light is OmniLight3D:
					(light as OmniLight3D).omni_range = lerpf(28.0, 40.0, factor)
			elif String(light.name) == "GarageLight":
				light.light_energy = lerpf(0.12, 1.85, factor)
		_update_environment_lights(child, factor)
