class_name LegacyScenery3D
extends Node3D
## Decorado de la versión 3 para el circuito corto original.
##
## No se usa en el juego: ya estaba sin llamar en demo_world.gd y se conserva aquí sin
## cambios hasta que ART-03 decida si se recupera o se elimina.

func _spawn_asset(
	asset_name: String,
	position_value: Vector3,
	scale_value: float = 1.0,
	rotation_degrees_y: float = 0.0
) -> Node3D:
	var asset := AssetLibrary3D.instantiate_asset(asset_name)
	if asset == null:
		return null
	if asset_name.begins_with("tree_"):
		var tree_variant := int(absf(position_value.x * 0.17 + position_value.z * 0.11)) % 4
		AssetLibrary3D.style_tree(asset, tree_variant)

	asset.position = Vector3(
		position_value.x,
		TerrainProfile.height_at(position_value.x, position_value.z) + position_value.y,
		position_value.z
	)
	if asset_name.begins_with("tree_"):
		var tree_variant_scale := int(absf(position_value.x * 0.13 + position_value.z * 0.19)) % 4
		var width_scale: float = float([0.84, 0.96, 1.08, 0.91][tree_variant_scale])
		var height_scale: float = float([1.16, 0.94, 1.08, 1.24][tree_variant_scale])
		asset.scale = Vector3(scale_value * width_scale, scale_value * height_scale, scale_value * width_scale)
	else:
		asset.scale = Vector3.ONE * scale_value
	asset.rotation.y = deg_to_rad(rotation_degrees_y)
	var lod_distance := 115.0 if asset_name == "grandstand" or asset_name == "light_mast" else 85.0
	AssetLibrary3D.apply_lod(asset, lod_distance, 14.0)
	add_child(asset)
	return asset

func _build_scenery() -> void:
	var tree_positions := [
		Vector3(-54, 0, -34), Vector3(-49, 0, -42), Vector3(-34, 0, -52),
		Vector3(18, 0, -52), Vector3(44, 0, -40), Vector3(55, 0, -18),
		Vector3(57, 0, 26), Vector3(43, 0, 45), Vector3(19, 0, 51),
		Vector3(-18, 0, 52), Vector3(-46, 0, 40), Vector3(-56, 0, 18),
		Vector3(-13, 0, -3), Vector3(3, 0, 5), Vector3(16, 0, -7),
		Vector3(-5, 0, 15), Vector3(9, 0, 17)
	]

	for i in range(tree_positions.size()):
		_create_tree(tree_positions[i], 0.9 + float(i % 4) * 0.12)

func _create_tree(position_value: Vector3, scale_value: float) -> void:
	var tree_variant := int(absf(position_value.x * 0.17 + position_value.z * 0.11)) % 4
	var tree_name := "tree_pine" if tree_variant == 2 else "tree_lush"
	var tree := AssetLibrary3D.instantiate_asset(tree_name)
	if tree:
		AssetLibrary3D.style_tree(tree, tree_variant)
		tree.position = Vector3(
			position_value.x,
			TerrainProfile.height_at(position_value.x, position_value.z),
			position_value.z
		)
		tree.scale = Vector3.ONE * scale_value
		tree.rotation.y = deg_to_rad(fmod(absf(position_value.x * 13.0 + position_value.z * 7.0), 360.0))
		add_child(tree)
		return

	var root := Node3D.new()
	root.position = Vector3(
		position_value.x,
		TerrainProfile.height_at(position_value.x, position_value.z),
		position_value.z
	)
	root.scale = Vector3.ONE * scale_value
	add_child(root)

	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.32
	trunk_mesh.height = 2.4
	trunk.mesh = trunk_mesh
	trunk.position.y = 1.2

	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color("#765238")
	trunk.material_override = trunk_material
	root.add_child(trunk)

	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.35
	crown_mesh.height = 2.7
	crown.mesh = crown_mesh
	crown.position.y = 3.0

	var crown_material := StandardMaterial3D.new()
	crown_material.albedo_color = Color("#3f8d46")
	crown_material.roughness = 0.95
	crown.material_override = crown_material
	root.add_child(crown)

func _build_pit_complex() -> void:
	var pit_root := Node3D.new()
	pit_root.name = "PitComplex"
	add_child(pit_root)

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color("#d8d8d2")
	concrete.roughness = 0.9

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#252a31")
	dark.roughness = 0.82

	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color("#e34b4b")
	accent.roughness = 0.6

	for i in range(6):
		var garage := MeshInstance3D.new()
		var garage_mesh := BoxMesh.new()
		garage_mesh.size = Vector3(4.2, 2.4, 5.0)
		garage.mesh = garage_mesh
		garage.position = Vector3(-30.0 + float(i) * 5.0, 1.2, 47.0)
		garage.material_override = concrete
		pit_root.add_child(garage)

		var opening := MeshInstance3D.new()
		var opening_mesh := BoxMesh.new()
		opening_mesh.size = Vector3(3.2, 1.7, 0.12)
		opening.mesh = opening_mesh
		opening.position = garage.position + Vector3(0.0, -0.18, -2.56)
		opening.material_override = dark
		pit_root.add_child(opening)

		var banner := MeshInstance3D.new()
		var banner_mesh := BoxMesh.new()
		banner_mesh.size = Vector3(3.5, 0.38, 0.16)
		banner.mesh = banner_mesh
		banner.position = garage.position + Vector3(0.0, 1.28, -2.62)
		banner.material_override = accent
		pit_root.add_child(banner)

	var stand := MeshInstance3D.new()
	var stand_mesh := BoxMesh.new()
	stand_mesh.size = Vector3(22.0, 3.8, 7.0)
	stand.mesh = stand_mesh
	stand.position = Vector3(23.0, 1.9, 48.0)
	stand.material_override = dark
	pit_root.add_child(stand)

	for row in range(3):
		for column in range(10):
			var seat := MeshInstance3D.new()
			var seat_mesh := BoxMesh.new()
			seat_mesh.size = Vector3(1.5, 0.45, 0.8)
			seat.mesh = seat_mesh
			seat.position = stand.position + Vector3(-8.0 + float(column) * 1.75, 0.2 + float(row) * 0.65, -2.2 + float(row) * 1.2)
			var seat_material := StandardMaterial3D.new()
			seat_material.albedo_color = Color("#2f7fff") if (column + row) % 2 == 0 else Color("#f0d44b")
			seat.material_override = seat_material
			pit_root.add_child(seat)

	_spawn_asset("grandstand", Vector3(19.0, 0.15, 54.0), 1.18, 180.0)
	_spawn_asset("service_van", Vector3(-7.0, 0.10, 51.5), 0.92, 92.0)
	_spawn_asset("light_mast", Vector3(-38.0, 0.0, 46.0), 1.0, 0.0)
	_spawn_asset("light_mast", Vector3(41.0, 0.0, 44.0), 1.0, 180.0)
	_spawn_asset("light_mast", Vector3(53.0, 0.0, -21.0), 0.92, -90.0)
	_spawn_asset("light_mast", Vector3(-54.0, 0.0, -24.0), 0.92, 90.0)

func _build_trackside_festival() -> void:
	var root := Node3D.new()
	root.name = "TracksideFestival"
	add_child(root)

	var banner_colors: Array[Color] = [
		Color("#2f7fff"),
		Color("#ef4052"),
		Color("#ffd33f"),
		Color("#35c977"),
		Color("#a858e8")
	]

	var banner_positions: Array[Vector3] = [
		Vector3(-48, 1.7, -18),
		Vector3(48, 1.7, -8),
		Vector3(34, 1.7, 37),
		Vector3(-38, 1.7, 38)
	]

	for i in range(banner_positions.size()):
		var pole_left := RaceCarVisual3D.box(Vector3(0.12, 3.2, 0.12), banner_positions[i] + Vector3(-1.9, 0.0, 0.0), RaceCarVisual3D.material(Color("#c9cdd2"), 0.4, 0.55))
		var pole_right := RaceCarVisual3D.box(Vector3(0.12, 3.2, 0.12), banner_positions[i] + Vector3(1.9, 0.0, 0.0), RaceCarVisual3D.material(Color("#c9cdd2"), 0.4, 0.55))
		var banner := RaceCarVisual3D.box(Vector3(3.9, 1.0, 0.12), banner_positions[i] + Vector3(0.0, 0.55, 0.0), RaceCarVisual3D.material(banner_colors[i], 0.5, 0.05))
		root.add_child(pole_left)
		root.add_child(pole_right)
		root.add_child(banner)

	var tent_positions: Array[Vector3] = [
		Vector3(-51, 0.0, 8),
		Vector3(50, 0.0, 17),
		Vector3(9, 0.0, 52)
	]
	for i in range(tent_positions.size()):
		var tent := Node3D.new()
		tent.position = tent_positions[i]
		root.add_child(tent)

		var base_color: Color = banner_colors[(i + 1) % banner_colors.size()]
		var roof := RaceCarVisual3D.box(Vector3(4.8, 0.35, 3.4), Vector3(0.0, 2.4, 0.0), RaceCarVisual3D.material(base_color, 0.65, 0.02), Vector3(0.0, 0.0, deg_to_rad(6.0)))
		tent.add_child(roof)
		for corner in [
			Vector3(-2.0, 1.2, -1.3),
			Vector3(2.0, 1.2, -1.3),
			Vector3(-2.0, 1.2, 1.3),
			Vector3(2.0, 1.2, 1.3)
		]:
			tent.add_child(RaceCarVisual3D.box(Vector3(0.10, 2.4, 0.10), corner, RaceCarVisual3D.material(Color("#e2e2df"), 0.5, 0.4)))

	var crowd_origins: Array[Vector3] = [
		Vector3(-24, 0.0, 48),
		Vector3(18, 0.0, 48),
		Vector3(47, 0.0, -24)
	]
	for group_index in range(crowd_origins.size()):
		for row in range(3):
			for column in range(12):
				var person := Node3D.new()
				person.position = crowd_origins[group_index] + Vector3(float(column) * 0.72, float(row) * 0.30, float(row) * 0.72)
				root.add_child(person)

				var body_color: Color = banner_colors[(group_index + row + column) % banner_colors.size()]
				var torso := RaceCarVisual3D.box(Vector3(0.28, 0.48, 0.22), Vector3(0.0, 0.56, 0.0), RaceCarVisual3D.material(body_color, 0.7, 0.0))
				person.add_child(torso)

				var head := MeshInstance3D.new()
				var head_mesh := SphereMesh.new()
				head_mesh.radius = 0.13
				head_mesh.height = 0.26
				head.mesh = head_mesh
				head.position = Vector3(0.0, 0.92, 0.0)
				head.material_override = RaceCarVisual3D.material(Color("#d8a77f"), 0.8, 0.0)
				person.add_child(head)

	for i in range(10):
		var stack := Node3D.new()
		stack.position = Vector3(-52.0 + float(i) * 2.1, 0.0, -32.0)
		root.add_child(stack)
		for tire_index in range(3):
			var tire := RaceCarVisual3D.cylinder(0.36, 0.24, Vector3(0.0, 0.18 + float(tire_index) * 0.23, 0.0), RaceCarVisual3D.material(Color("#16191e"), 0.9, 0.0))
			stack.add_child(tire)

	for i in range(12):
		var cone := Node3D.new()
		cone.position = Vector3(-12.0 + float(i) * 2.0, 0.0, 44.0)
		root.add_child(cone)
		var cone_body := CylinderMesh.new()
		cone_body.top_radius = 0.08
		cone_body.bottom_radius = 0.22
		cone_body.height = 0.55
		cone_body.radial_segments = 12
		var cone_mesh := MeshInstance3D.new()
		cone_mesh.mesh = cone_body
		cone_mesh.position.y = 0.28
		cone_mesh.material_override = RaceCarVisual3D.material(Color("#ff7a2f"), 0.7, 0.0)
		cone.add_child(cone_mesh)

	# Imported GLB props from the Blender asset pipeline.
	for tent_data in [
		[Vector3(-53.0, 0.0, 10.0), 1.0, 72.0],
		[Vector3(51.0, 0.0, 19.0), 0.95, -78.0],
		[Vector3(12.0, 0.0, 54.0), 0.90, 176.0]
	]:
		_spawn_asset("paddock_tent", tent_data[0], float(tent_data[1]), float(tent_data[2]))

	for stack_data in [
		[Vector3(-49.0, 0.0, -31.0), 1.0],
		[Vector3(-45.0, 0.0, -34.0), 1.0],
		[Vector3(49.0, 0.0, 31.0), 0.95],
		[Vector3(44.0, 0.0, 35.0), 0.95]
	]:
		_spawn_asset("tire_stack", stack_data[0], float(stack_data[1]), 0.0)

	for cone_index in range(10):
		_spawn_asset(
			"track_cone",
			Vector3(-14.0 + float(cone_index) * 2.1, 0.03, 46.5),
			0.85,
			0.0
		)
