class_name TrackVisuals3D
extends Node3D
## Mallas y materiales del circuito: asfalto, pianos, escapatorias, boxes y barreras.
## No crea colisiones; las físicas están en TrackBarriers3D.

var track: TrackSpline

static func attach(track_data: TrackSpline) -> TrackVisuals3D:
	var builder := TrackVisuals3D.new()
	builder.name = "TrackVisuals"
	builder.track = track_data
	track_data.add_child(builder)
	return builder

func _ready() -> void:
	track.track_rebuilt.connect(rebuild)
	track.surface_wetness_changed.connect(_apply_wetness)
	if track.get_length() > 0.0:
		rebuild()

func rebuild() -> void:
	_build_road_mesh()
	_build_runoff_mesh()
	_build_grass_shoulder_mesh()
	_build_pit_lane()
	_build_guardrails()
	_build_start_line()
	_apply_wetness(track.surface_wetness)

func _apply_wetness(surface_wetness: float) -> void:
	for path in ["RoadMesh/Road", "RoadMesh/Curbs", "Runoff"]:
		var mesh_instance := get_node_or_null(path) as MeshInstance3D
		if mesh_instance == null:
			continue
		var material := mesh_instance.material_override
		if material is ShaderMaterial:
			(material as ShaderMaterial).set_shader_parameter("wetness", surface_wetness)

	var edge_lines := get_node_or_null("RoadMesh/EdgeLines") as MeshInstance3D
	if edge_lines and edge_lines.material_override is StandardMaterial3D:
		var line_material := edge_lines.material_override as StandardMaterial3D
		line_material.roughness = lerpf(0.72, 0.24, surface_wetness)
		line_material.metallic = lerpf(0.0, 0.02, surface_wetness)

func _build_road_mesh() -> void:
	var old := get_node_or_null("RoadMesh")
	if old:
		old.free()

	var road_surface := SurfaceTool.new()
	road_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curb_surface := SurfaceTool.new()
	curb_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line_surface := SurfaceTool.new()
	line_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := track.get_length()

	for i in range(track.sample_count):
		var d0 := length * float(i) / float(track.sample_count)
		var d1 := length * float(i + 1) / float(track.sample_count)
		var f0 := track.sample_frame(d0)
		var f1 := track.sample_frame(d1)
		var p0: Vector3 = f0.point
		var p1: Vector3 = f1.point
		var r0: Vector3 = f0.right
		var r1: Vector3 = f1.right
		var n0: Vector3 = f0.normal
		var n1: Vector3 = f1.normal
		var normal := (n0 + n1).normalized()

		var left0 := p0 - r0 * track.road_half_width
		var right0 := p0 + r0 * track.road_half_width
		var left1 := p1 - r1 * track.road_half_width
		var right1 := p1 + r1 * track.road_half_width
		var v0 := d0 / 5.0
		var v1 := d1 / 5.0
		_add_quad(road_surface, left0, right0, right1, left1, Color.WHITE, Vector2(0,v0), Vector2(1,v0), Vector2(1,v1), Vector2(0,v1), normal)

		var midpoint := (d0 + d1) * 0.5
		var curve_strength := track.curve_strength_at_distance(midpoint)
		var curb_active := curve_strength > 0.18
		var stripe_index := int(floor(midpoint / 3.6))
		var curb_color := Color("#f3f1e9") if stripe_index % 2 == 0 else Color("#cf343b")
		if not curb_active:
			curb_color = Color("#454b4c")
		var outer_l0 := p0 - r0 * (track.road_half_width + track.curb_width)
		var outer_l1 := p1 - r1 * (track.road_half_width + track.curb_width)
		var outer_r0 := p0 + r0 * (track.road_half_width + track.curb_width)
		var outer_r1 := p1 + r1 * (track.road_half_width + track.curb_width)
		var lift := normal * (0.035 if curb_active else 0.008)
		_add_quad(curb_surface, outer_l0+lift, left0+lift, left1+lift, outer_l1+lift, curb_color, Vector2(0,v0),Vector2(1,v0),Vector2(1,v1),Vector2(0,v1),normal)
		_add_quad(curb_surface, right0+lift, outer_r0+lift, outer_r1+lift, right1+lift, curb_color, Vector2(0,v0),Vector2(1,v0),Vector2(1,v1),Vector2(0,v1),normal)

		# Crisp white edge lines make the racing surface readable at speed without
		# turning the circuit into a road with center markings.
		var line_width := 0.12
		var line_offset := track.road_half_width - 0.15
		var line_l_outer0 := p0 - r0 * (line_offset + line_width * 0.5)
		var line_l_inner0 := p0 - r0 * (line_offset - line_width * 0.5)
		var line_l_outer1 := p1 - r1 * (line_offset + line_width * 0.5)
		var line_l_inner1 := p1 - r1 * (line_offset - line_width * 0.5)
		var line_r_inner0 := p0 + r0 * (line_offset - line_width * 0.5)
		var line_r_outer0 := p0 + r0 * (line_offset + line_width * 0.5)
		var line_r_inner1 := p1 + r1 * (line_offset - line_width * 0.5)
		var line_r_outer1 := p1 + r1 * (line_offset + line_width * 0.5)
		var line_lift := normal * 0.018
		_add_quad(line_surface, line_l_outer0+line_lift, line_l_inner0+line_lift, line_l_inner1+line_lift, line_l_outer1+line_lift, Color.WHITE, Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,normal)
		_add_quad(line_surface, line_r_inner0+line_lift, line_r_outer0+line_lift, line_r_outer1+line_lift, line_r_inner1+line_lift, Color.WHITE, Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,normal)

	var root := Node3D.new()
	root.name = "RoadMesh"
	add_child(root)

	var road := MeshInstance3D.new()
	road.name = "Road"
	road.mesh = road_surface.commit()
	road.material_override = WorldMaterials3D.road_material()
	root.add_child(road)

	var curbs := MeshInstance3D.new()
	curbs.name = "Curbs"
	curbs.mesh = curb_surface.commit()
	curbs.material_override = WorldMaterials3D.curb_material()
	root.add_child(curbs)

	var edge_lines := MeshInstance3D.new()
	edge_lines.name = "EdgeLines"
	edge_lines.mesh = line_surface.commit()
	var line_material := StandardMaterial3D.new()
	line_material.albedo_color = Color("#f3f4ef")
	line_material.roughness = 0.72
	line_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge_lines.material_override = line_material
	root.add_child(edge_lines)

func _build_runoff_mesh() -> void:
	var old := get_node_or_null("Runoff")
	if old:
		old.free()

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := track.get_length()

	for i in range(track.sample_count):
		var d0 := length * float(i) / float(track.sample_count)
		var d1 := length * float(i + 1) / float(track.sample_count)
		var f0 := track.sample_frame(d0)
		var f1 := track.sample_frame(d1)
		var p0: Vector3 = f0.point
		var p1: Vector3 = f1.point
		var r0: Vector3 = f0.right
		var r1: Vector3 = f1.right
		var normal: Vector3 = (f0.normal + f1.normal).normalized()
		var edge := track.road_half_width + track.curb_width
		var outer := edge + track.runoff_width
		var midpoint := (d0 + d1) * 0.5
		var curve_strength := track.curve_strength_at_distance(midpoint)
		var signed_curve := track.signed_curvature_at_distance(midpoint)
		var outside_side := 1.0 if signed_curve >= 0.0 else -1.0

		var straight_shoulder := Color("#465449")
		var inside_asphalt := Color("#4c5352")
		var gravel := Color("#8b8068")
		var gravel_light := Color("#9b9075")
		var band := 0.5 + 0.5 * sin(midpoint * 0.10)
		var outside_color := gravel.lerp(gravel_light, band * 0.30)
		var inside_color := straight_shoulder.lerp(inside_asphalt, curve_strength * 0.72)
		var left_color := inside_color
		var right_color := inside_color

		if curve_strength > 0.22:
			if outside_side < 0.0:
				left_color = inside_color.lerp(outside_color, curve_strength)
			else:
				right_color = inside_color.lerp(outside_color, curve_strength)

		_add_quad(surface, p0-r0*outer, p0-r0*edge, p1-r1*edge, p1-r1*outer, left_color, Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,normal)
		_add_quad(surface, p0+r0*edge, p0+r0*outer, p1+r1*outer, p1+r1*edge, right_color, Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,normal)

	var mesh := MeshInstance3D.new()
	mesh.name = "Runoff"
	mesh.mesh = surface.commit()
	mesh.material_override = WorldMaterials3D.runoff_material()
	add_child(mesh)

func _build_grass_shoulder_mesh() -> void:
	var old := get_node_or_null("GrassShoulders")
	if old:
		old.free()

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := track.get_length()
	var inner_offset := track.road_half_width + track.curb_width + track.runoff_width
	var outer_offset := inner_offset + track.terrain_blend_width

	for i in range(track.sample_count):
		var d0 := length * float(i) / float(track.sample_count)
		var d1 := length * float(i + 1) / float(track.sample_count)
		var f0 := track.sample_frame(d0)
		var f1 := track.sample_frame(d1)
		var p0: Vector3 = f0.point
		var p1: Vector3 = f1.point
		var r0: Vector3 = f0.right
		var r1: Vector3 = f1.right

		var left_inner0 := p0 - r0 * inner_offset
		var left_inner1 := p1 - r1 * inner_offset
		var left_outer0 := p0 - r0 * outer_offset
		var left_outer1 := p1 - r1 * outer_offset
		left_outer0.y = TerrainProfile.height_at(left_outer0.x, left_outer0.z) + 0.01
		left_outer1.y = TerrainProfile.height_at(left_outer1.x, left_outer1.z) + 0.01

		var right_inner0 := p0 + r0 * inner_offset
		var right_inner1 := p1 + r1 * inner_offset
		var right_outer0 := p0 + r0 * outer_offset
		var right_outer1 := p1 + r1 * outer_offset
		right_outer0.y = TerrainProfile.height_at(right_outer0.x, right_outer0.z) + 0.01
		right_outer1.y = TerrainProfile.height_at(right_outer1.x, right_outer1.z) + 0.01

		var left_normal := (left_inner1 - left_inner0).cross(left_outer0 - left_inner0).normalized()
		if left_normal.y < 0.0:
			left_normal = -left_normal
		var right_normal := (right_outer0 - right_inner0).cross(right_inner1 - right_inner0).normalized()
		if right_normal.y < 0.0:
			right_normal = -right_normal

		_add_quad(
			surface,
			left_outer0, left_inner0, left_inner1, left_outer1,
			Color.WHITE, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, left_normal
		)
		_add_quad(
			surface,
			right_inner0, right_outer0, right_outer1, right_inner1,
			Color.WHITE, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, right_normal
		)

	var mesh := MeshInstance3D.new()
	mesh.name = "GrassShoulders"
	mesh.mesh = surface.commit()
	mesh.material_override = WorldMaterials3D.grass_material()
	add_child(mesh)

func _build_pit_lane() -> void:
	var old := get_node_or_null("PitLane")
	if old:
		old.free()

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := TrackSpline.PIT_SEGMENTS

	for i in range(segments):
		var t0 := float(i) / float(segments)
		var t1 := float(i + 1) / float(segments)
		var ratio0 := lerpf(0.90, 1.10, t0)
		var ratio1 := lerpf(0.90, 1.10, t1)
		var f0 := track.sample_frame(fposmod(ratio0,1.0) * track.get_length())
		var f1 := track.sample_frame(fposmod(ratio1,1.0) * track.get_length())
		var center0 := track.pit_center_at(t0)
		var center1 := track.pit_center_at(t1)

		var left0: Vector3 = center0 - (f0.right as Vector3) * track.pit_half_width
		var right0: Vector3 = center0 + (f0.right as Vector3) * track.pit_half_width
		var left1: Vector3 = center1 - (f1.right as Vector3) * track.pit_half_width
		var right1: Vector3 = center1 + (f1.right as Vector3) * track.pit_half_width
		var normal: Vector3 = (f0.normal + f1.normal).normalized()
		_add_quad(surface, left0, right0, right1, left1, Color.WHITE, Vector2(0,t0*8),Vector2(1,t0*8),Vector2(1,t1*8),Vector2(0,t1*8),normal)

	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#555b60")
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh := MeshInstance3D.new()
	mesh.name = "PitLane"
	mesh.mesh = surface.commit()
	mesh.material_override = material
	add_child(mesh)

func _build_guardrails() -> void:
	var old := get_node_or_null("Guardrails")
	if old:
		old.free()

	var root := Node3D.new()
	root.name = "Guardrails"
	add_child(root)

	var length := track.get_length()

	# Main circuit rails remain visible on both sides. The right side has only two
	# controlled openings where the pit lane physically joins/leaves the circuit.
	var visual_spacing := 4.0 if track.active_layout == "red_blue_pro" else 2.4
	var visual_segments := int(ceil(length / visual_spacing))
	var visual_transforms: Array[Transform3D] = []
	var panel_red_transforms: Array[Transform3D] = []
	var panel_white_transforms: Array[Transform3D] = []

	for i in range(visual_segments):
		var distance := minf((float(i) + 0.5) * visual_spacing, length - 0.01)
		var ratio := distance / maxf(length, 0.001)
		var frame := track.sample_frame(distance)
		var base_offset := track.base_barrier_offset(ratio)

		if not track.barrier_conflicts(frame, -1.0, base_offset, distance):
			visual_transforms.append(track.barrier_transform(frame, -1.0, base_offset, 0.42))

		if not track.is_pit_gate(ratio) and not track.barrier_conflicts(frame, 1.0, base_offset, distance):
			visual_transforms.append(track.barrier_transform(frame, 1.0, base_offset, 0.42))

		if track.is_pit_active(ratio):
			var outer_offset := track.get_barrier_offset(1.0, ratio)
			if outer_offset > base_offset + 0.6 and not track.barrier_conflicts(frame, 1.0, outer_offset, distance):
				visual_transforms.append(track.barrier_transform(frame, 1.0, outer_offset, 0.42))

		# High-load corner exteriors get red/white impact panels in front of the
		# metallic rail. This breaks the visual repetition and makes braking zones
		# readable from the chase camera without changing collision geometry.
		var curve_strength := track.curve_strength_at_distance(distance)
		if curve_strength > 0.62:
			var signed_curve := track.signed_curvature_at_distance(distance)
			var outside_side := 1.0 if signed_curve >= 0.0 else -1.0
			if not track.barrier_conflicts(frame, outside_side, base_offset - 0.16, distance):
				var panel_transform := track.barrier_transform(frame, outside_side, base_offset - 0.16, 0.50)
				if int(floor(distance / 4.0)) % 2 == 0:
					panel_red_transforms.append(panel_transform)
				else:
					panel_white_transforms.append(panel_transform)

	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.20, 0.86, visual_spacing + 0.45)
	var rail_material := StandardMaterial3D.new()
	rail_material.albedo_color = Color("#69757c")
	rail_material.metallic = 0.52
	rail_material.roughness = 0.36
	rail_mesh.material = rail_material

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = rail_mesh
	multimesh.instance_count = visual_transforms.size()
	for i in range(visual_transforms.size()):
		multimesh.set_instance_transform(i, visual_transforms[i])

	var visual_instance := MultiMeshInstance3D.new()
	visual_instance.name = "GuardrailVisual"
	visual_instance.multimesh = multimesh
	root.add_child(visual_instance)

	_add_corner_panel_multimesh(root, "CornerPanelsRed", panel_red_transforms, Color("#c9353f"), visual_spacing)
	_add_corner_panel_multimesh(root, "CornerPanelsWhite", panel_white_transforms, Color("#ece9df"), visual_spacing)

func _add_corner_panel_multimesh(
	root: Node3D,
	name_value: String,
	transforms: Array[Transform3D],
	color: Color,
	spacing: float
) -> void:
	if transforms.is_empty():
		return
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(0.28, 1.02, spacing + 0.32)
	var panel_material := StandardMaterial3D.new()
	panel_material.albedo_color = color
	panel_material.roughness = 0.58
	panel_material.metallic = 0.06
	panel_mesh.material = panel_material

	var panel_multi := MultiMesh.new()
	panel_multi.transform_format = MultiMesh.TRANSFORM_3D
	panel_multi.mesh = panel_mesh
	panel_multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		panel_multi.set_instance_transform(i, transforms[i])

	var instance := MultiMeshInstance3D.new()
	instance.name = name_value
	instance.multimesh = panel_multi
	root.add_child(instance)

func _build_start_line() -> void:
	var old := get_node_or_null("StartLine")
	if old:
		old.free()

	var transform := track.get_world_transform_at_ratio(0.0)
	var root := Node3D.new()
	root.name = "StartLine"
	root.global_transform = transform
	add_child(root)

	var cell := 0.75
	var columns := int((track.road_half_width * 2.0) / cell)
	for row in range(2):
		for column in range(columns):
			var tile := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(cell, 0.04, cell)
			tile.mesh = mesh
			var material := StandardMaterial3D.new()
			material.albedo_color = Color.WHITE if (row + column) % 2 == 0 else Color("#121212")
			material.roughness = 0.8
			tile.material_override = material
			tile.position = Vector3(-track.road_half_width + cell*0.5 + float(column)*cell, 0.08, (float(row)-0.5)*cell)
			root.add_child(tile)

func _add_quad(
	surface: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	color: Color = Color.WHITE,
	uv_a: Vector2 = Vector2.ZERO,
	uv_b: Vector2 = Vector2.RIGHT,
	uv_c: Vector2 = Vector2.ONE,
	uv_d: Vector2 = Vector2.DOWN,
	normal: Vector3 = Vector3.UP
) -> void:
	for item in [[a, uv_a], [b, uv_b], [c, uv_c], [a, uv_a], [c, uv_c], [d, uv_d]]:
		surface.set_color(color)
		surface.set_normal(normal)
		surface.set_uv(item[1])
		surface.add_vertex(item[0])
