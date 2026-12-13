class_name VehicleEffects3D
extends Node3D
## Humo, polvo, grava, agua, chispas y marcas de neumático de un vehículo.

var state: VehicleState
var track: TrackSpline
var wetness: float = 0.0

var _rear_wheel_local_positions: Array[Vector3] = [
	Vector3(-0.82, 0.28, 0.88),
	Vector3(0.82, 0.28, 0.88)
]
var _skid_root: Node3D
var _skid_marks: Array[Node3D] = []
var _skid_timer: float = 0.0
var _smoke_timer: float = 0.0
var _dust_timer: float = 0.0
var _engine_smoke_timer: float = 0.0
var _tire_smoke_gpu: GPUParticles3D
var _offroad_dust_gpu: GPUParticles3D
var _gravel_debris_gpu: GPUParticles3D
var _wet_spray_gpu: GPUParticles3D

func _ready() -> void:
	_build_effects()

func _physics_process(delta: float) -> void:
	if state.active:
		_update_effects(delta)

func _build_effects() -> void:
	_skid_root = Node3D.new()
	_skid_root.name = "SkidMarks"
	call_deferred("_attach_skid_root")

	_tire_smoke_gpu = _create_gpu_billboard_emitter(
		"TireSmokeGPU",
		Color(0.78, 0.81, 0.83, 0.34),
		72,
		0.88,
		Vector3(0.70, 0.03, 0.12),
		Vector3(0.0, 0.88, 0.28),
		46.0,
		0.55,
		1.55,
		0.34,
		0.92,
		Vector3(0.0, 0.48, 0.0),
		0.28
	)
	_tire_smoke_gpu.position = Vector3(0.0, 0.18, 1.12)

	_offroad_dust_gpu = _create_gpu_billboard_emitter(
		"OffroadDustGPU",
		Color(0.48, 0.39, 0.26, 0.42),
		84,
		0.78,
		Vector3(0.74, 0.04, 0.14),
		Vector3(0.0, 0.60, 0.62),
		58.0,
		1.10,
		3.20,
		0.32,
		0.88,
		Vector3(0.0, -0.30, 0.0),
		0.30
	)
	_offroad_dust_gpu.position = Vector3(0.0, 0.12, 1.08)

	_gravel_debris_gpu = _create_gpu_debris_emitter()
	_gravel_debris_gpu.position = Vector3(0.0, 0.10, 1.05)

	_wet_spray_gpu = _create_gpu_billboard_emitter(
		"WetSprayGPU",
		Color(0.72, 0.82, 0.88, 0.20),
		154,
		0.68,
		Vector3(0.76, 0.030, 0.12),
		Vector3(0.0, 0.26, 0.97),
		34.0,
		1.0,
		4.6,
		0.12,
		0.40,
		Vector3(0.0, -0.22, 0.0),
		0.14
	)
	_wet_spray_gpu.position = Vector3(0.0, 0.10, 1.10)

func _update_effects(delta: float) -> void:
	_update_engine_smoke(delta)
	_skid_timer = maxf(0.0, _skid_timer - delta)
	_smoke_timer = maxf(0.0, _smoke_timer - delta)
	_dust_timer = maxf(0.0, _dust_timer - delta)

	var braking_skid := state.brake_input > 0.78 and state.speed_kmh > 55.0
	var should_skid := state.speed_kmh > 28.0 and (state.drift_intensity > 0.16 or braking_skid)
	var smoke_active := state.speed_kmh > 34.0 and (state.drift_intensity > 0.22 or braking_skid)
	var offroad_active := state.is_offroad and state.speed_kmh > 16.0
	var speed_fx := clampf(state.speed_kmh / 120.0, 0.0, 1.0)

	if _tire_smoke_gpu:
		_tire_smoke_gpu.emitting = smoke_active
		_tire_smoke_gpu.amount_ratio = clampf(
			maxf(state.drift_intensity, 0.48 if braking_skid else 0.0),
			0.18 if smoke_active else 0.0,
			1.0
		) if smoke_active else 0.0

	if _offroad_dust_gpu:
		_offroad_dust_gpu.emitting = offroad_active
		_offroad_dust_gpu.amount_ratio = clampf(0.28 + speed_fx * 0.72, 0.0, 1.0) if offroad_active else 0.0

	if _gravel_debris_gpu:
		var debris_active := offroad_active and state.speed_kmh > 34.0
		_gravel_debris_gpu.emitting = debris_active
		_gravel_debris_gpu.amount_ratio = clampf(0.20 + speed_fx * 0.70, 0.0, 0.90) if debris_active else 0.0

	if _wet_spray_gpu:
		var spray_active := wetness > 0.04 and state.speed_kmh > 18.0
		_wet_spray_gpu.emitting = spray_active
		_wet_spray_gpu.amount_ratio = (
			clampf(wetness * (0.18 + speed_fx * 0.82), 0.0, 1.0)
			if spray_active else 0.0
		)

	if _tire_smoke_gpu and wetness > 0.0:
		_tire_smoke_gpu.amount_ratio *= 1.0 - wetness * 0.72
	if _offroad_dust_gpu and wetness > 0.0:
		_offroad_dust_gpu.amount_ratio *= 1.0 - wetness * 0.82

	if should_skid and _skid_timer <= 0.0:
		_spawn_skid_marks(clampf(maxf(state.drift_intensity, 0.42 if braking_skid else 0.0), 0.18, 1.0))
		_skid_timer = lerpf(0.075, 0.035, state.drift_intensity)

	# CPU puffs remain only as occasional larger volume accents; the continuous
	# trail now comes from the GPU emitters above.
	if state.drift_intensity > 0.58 and state.speed_kmh > 42.0 and _smoke_timer <= 0.0:
		_spawn_smoke_puff(state.drift_intensity)
		_smoke_timer = lerpf(0.22, 0.12, state.drift_intensity)

	if offroad_active and state.speed_kmh > 42.0 and _dust_timer <= 0.0:
		_spawn_dust_puff(clampf(state.speed_kmh / 105.0, 0.28, 1.0))
		_dust_timer = lerpf(0.20, 0.10, speed_fx)

## Capó dañado: vapor blanco si el radiador pierde líquido y humo gris oscuro si el motor
## está roto o sobrecalentado (VehicleState.part_damage y engine_heat).
func _update_engine_smoke(delta: float) -> void:
	_engine_smoke_timer = maxf(0.0, _engine_smoke_timer - delta)
	if _engine_smoke_timer > 0.0:
		return
	var radiator := state.part(VehicleState.Part.RADIATOR)
	var engine := maxf(state.part(VehicleState.Part.ENGINE), smoothstep(0.7, 1.0, state.engine_heat))
	if radiator < 0.4 and engine < 0.45:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var hood := to_global(Vector3(randf_range(-0.25, 0.25), 0.78, -1.05))
	if engine >= 0.45:
		var amount := smoothstep(0.45, 1.0, engine)
		_spawn_transient_puff(scene, hood, Color(0.16, 0.16, 0.17, 0.30 + amount * 0.30),
			0.18 + amount * 0.10, lerpf(0.9, 1.6, amount), lerpf(2.4, 3.6, amount), 1.1)
		_engine_smoke_timer = lerpf(0.16, 0.07, amount)
	else:
		var steam := smoothstep(0.4, 1.0, radiator)
		_spawn_transient_puff(scene, hood, Color(0.93, 0.94, 0.95, 0.18 + steam * 0.22),
			0.14 + steam * 0.08, lerpf(0.7, 1.2, steam), lerpf(2.0, 3.0, steam), 0.9)
		_engine_smoke_timer = lerpf(0.24, 0.10, steam)

func _spawn_skid_marks(intensity: float) -> void:
	if _skid_root == null or not _skid_root.is_inside_tree():
		return

	for local_position in _rear_wheel_local_positions:
		var marker := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		var mark_length := clampf(absf(state.longitudinal_speed) * 0.045, 0.30, 1.15)
		mesh.size = Vector3(0.18, 0.014, mark_length)
		marker.mesh = mesh

		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.025, 0.025, 0.028, lerpf(0.32, 0.78, intensity))
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 1.0
		marker.material_override = material

		var world_position := to_global(local_position)
		var mark_height := TerrainProfile.height_at(world_position.x, world_position.z)
		if track != null and track.contains_surface_corridor(world_position, 0.2):
			mark_height = track.get_drivable_surface_height(world_position)

		_skid_root.add_child(marker)
		marker.global_position = Vector3(world_position.x, mark_height + 0.025, world_position.z)
		var planar_velocity := state.planar_velocity
		var mark_yaw := global_rotation.y
		if planar_velocity.length_squared() > 0.5:
			mark_yaw = atan2(-planar_velocity.x, -planar_velocity.z)
		marker.global_rotation = Vector3(0.0, mark_yaw, 0.0)
		_skid_marks.append(marker)

	while _skid_marks.size() > 260:
		var oldest: Node3D = _skid_marks.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

func _spawn_smoke_puff(intensity: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	for local_position in _rear_wheel_local_positions:
		var world_position := to_global(local_position + Vector3(0.0, 0.04, 0.12))
		var lateral_bias := clampf(state.lateral_speed_body * 0.035, -0.55, 0.55)
		world_position += global_transform.basis.x.normalized() * lateral_bias
		_spawn_transient_puff(
			scene,
			world_position,
			Color(0.82, 0.84, 0.85, 0.15 + intensity * 0.22),
			0.16 + intensity * 0.12,
			lerpf(0.72, 1.05, intensity),
			lerpf(2.0, 3.3, intensity),
			0.78
		)

func _spawn_dust_puff(intensity: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	for local_position in _rear_wheel_local_positions:
		var world_position := to_global(local_position + Vector3(0.0, 0.02, 0.15))
		var dust_color := Color(0.49, 0.40, 0.28, 0.18 + intensity * 0.24)
		_spawn_transient_puff(
			scene,
			world_position,
			dust_color,
			0.20 + intensity * 0.15,
			lerpf(0.38, 0.72, intensity),
			lerpf(2.3, 4.0, intensity),
			0.92
		)

func _spawn_transient_puff(
	scene: Node,
	world_position: Vector3,
	color: Color,
	base_radius: float,
	rise: float,
	end_scale: float,
	lifetime: float
) -> void:
	var puff := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = base_radius
	sphere.height = base_radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 5
	puff.mesh = sphere

	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	puff.material_override = material

	scene.add_child(puff)
	puff.global_position = world_position
	var phase := float(Time.get_ticks_msec() % 1000) * 0.001
	var side_drift := Vector3(
		sin(phase * 7.0) * 0.32,
		rise,
		cos(phase * 5.0) * 0.24
	)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "scale", Vector3.ONE * end_scale, lifetime)
	tween.tween_property(puff, "global_position", world_position + side_drift, lifetime)
	tween.tween_property(material, "albedo_color:a", 0.0, lifetime)
	tween.chain().tween_callback(puff.queue_free)

func spawn_sparks(strength: float) -> void:
	var world := get_tree().current_scene
	if world == null:
		return

	var particles := GPUParticles3D.new()
	particles.name = "ImpactSparksGPU"
	particles.amount = int(lerpf(14.0, 34.0, strength))
	particles.lifetime = lerpf(0.28, 0.48, strength)
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.randomness = 0.65
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-5.0, -2.0, -5.0), Vector3(10.0, 8.0, 10.0))

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.15
	process.direction = Vector3(0.0, 0.72, 0.18).normalized()
	process.spread = 82.0
	process.initial_velocity_min = lerpf(2.8, 5.0, strength)
	process.initial_velocity_max = lerpf(5.5, 9.0, strength)
	process.gravity = Vector3(0.0, -9.8, 0.0)
	process.scale_min = 0.65
	process.scale_max = 1.35

	var gradient := Gradient.new()
	gradient.set_color(0, Color("#fff3a3"))
	gradient.add_point(0.34, Color("#ffb13b"))
	gradient.set_color(1, Color(1.0, 0.22, 0.02, 0.0))
	var color_texture := GradientTexture1D.new()
	color_texture.gradient = gradient
	process.color_ramp = color_texture
	particles.process_material = process

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.026, 0.026, 0.16 + strength * 0.12)
	var spark_material := StandardMaterial3D.new()
	spark_material.albedo_color = Color.WHITE
	spark_material.vertex_color_use_as_albedo = true
	spark_material.emission_enabled = true
	spark_material.emission = Color("#ff9d32")
	spark_material.emission_energy_multiplier = 3.8
	spark_material.roughness = 0.24
	spark_mesh.material = spark_material
	particles.draw_pass_1 = spark_mesh

	world.add_child(particles)
	particles.global_position = global_position + Vector3.UP * 0.30
	particles.finished.connect(particles.queue_free)
	particles.emitting = true
	particles.restart()

func _create_gpu_billboard_emitter(
	name_value: String,
	base_color: Color,
	amount_value: int,
	lifetime_value: float,
	box_extents: Vector3,
	direction_value: Vector3,
	spread_value: float,
	velocity_min: float,
	velocity_max: float,
	scale_min_value: float,
	scale_max_value: float,
	gravity_value: Vector3,
	quad_size: float
) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = name_value
	particles.amount = amount_value
	particles.lifetime = lifetime_value
	particles.randomness = 0.42
	particles.emitting = false
	particles.local_coords = false
	particles.fixed_fps = 30
	particles.visibility_aabb = AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 10.0, 16.0))

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = box_extents
	process.direction = direction_value.normalized()
	process.spread = spread_value
	process.initial_velocity_min = velocity_min
	process.initial_velocity_max = velocity_max
	process.gravity = gravity_value
	process.scale_min = scale_min_value
	process.scale_max = scale_max_value

	var gradient := Gradient.new()
	gradient.set_color(0, Color(base_color.r, base_color.g, base_color.b, 0.0))
	gradient.add_point(0.10, base_color)
	gradient.add_point(0.56, Color(base_color.r, base_color.g, base_color.b, base_color.a * 0.68))
	gradient.set_color(1, Color(base_color.r, base_color.g, base_color.b, 0.0))
	var gradient_texture := GradientTexture1D.new()
	gradient_texture.gradient = gradient
	process.color_ramp = gradient_texture
	particles.process_material = process

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = quad_size * 0.50
	puff_mesh.height = quad_size
	puff_mesh.radial_segments = 8
	puff_mesh.rings = 4
	var draw_material := StandardMaterial3D.new()
	draw_material.albedo_color = Color(1.0, 1.0, 1.0, clampf(base_color.a * 0.45, 0.08, 0.22))
	draw_material.vertex_color_use_as_albedo = true
	draw_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	puff_mesh.material = draw_material
	particles.draw_pass_1 = puff_mesh
	add_child(particles)
	return particles

func _create_gpu_debris_emitter() -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = "GravelDebrisGPU"
	particles.amount = 54
	particles.lifetime = 0.58
	particles.randomness = 0.55
	particles.emitting = false
	particles.local_coords = false
	particles.fixed_fps = 30
	particles.visibility_aabb = AABB(Vector3(-7.0, -2.0, -7.0), Vector3(14.0, 8.0, 14.0))

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.72, 0.025, 0.12)
	process.direction = Vector3(0.0, 0.72, 0.68).normalized()
	process.spread = 72.0
	process.initial_velocity_min = 2.2
	process.initial_velocity_max = 5.8
	process.gravity = Vector3(0.0, -7.2, 0.0)
	process.scale_min = 0.55
	process.scale_max = 1.35
	process.color = Color("#9c8766")
	particles.process_material = process

	var stone_mesh := BoxMesh.new()
	stone_mesh.size = Vector3(0.035, 0.025, 0.055)
	var stone_material := StandardMaterial3D.new()
	stone_material.albedo_color = Color("#9c8766")
	stone_material.roughness = 0.98
	stone_mesh.material = stone_material
	particles.draw_pass_1 = stone_mesh
	add_child(particles)
	return particles

func _attach_skid_root() -> void:
	if _skid_root == null or _skid_root.is_inside_tree():
		return
	var scene := get_tree().current_scene
	if scene:
		scene.add_child(_skid_root)
	else:
		get_tree().root.add_child(_skid_root)
