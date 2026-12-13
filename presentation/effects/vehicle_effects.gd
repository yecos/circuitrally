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
const MAX_SEGMENTS := 240
var _ribbons: Array[ImmediateMesh] = []
var _edges: Array[PackedVector3Array] = []
var _ink: Array[float] = []
var _times: Array[float] = []
var _clock := 0.0
var _refresh := 0.0
var _drawing := false
var _rubber := StandardMaterial3D.new()
var _spark_delay := 0.0
var _smoke_timer: float = 0.0
var _dust_timer: float = 0.0
var _engine_smoke_timer: float = 0.0
static var _cloud_texture: ImageTexture
var _right_smoke: GPUParticles3D
var _tire_smoke_gpu: GPUParticles3D
var _offroad_dust_gpu: GPUParticles3D
var _gravel_debris_gpu: GPUParticles3D
var _wet_spray_gpu: GPUParticles3D

func _ready() -> void:
	_build_effects()

func _physics_process(delta: float) -> void:
	_clock += delta
	_spark_delay = maxf(0.0, _spark_delay - delta)
	if state.active:
		_update_effects(delta)
	else:
		_drawing = false
		for emitter in [_tire_smoke_gpu, _right_smoke, _wet_spray_gpu, _offroad_dust_gpu, _gravel_debris_gpu]:
			emitter.emitting = false
	if not _times.is_empty() and _clock - _times[0] > 16.0 and _clock >= _refresh:
		_redraw()

func _exit_tree() -> void:
	if is_instance_valid(_skid_root):
		_skid_root.queue_free()

func _build_effects() -> void:
	_skid_root = Node3D.new()
	_skid_root.name = "SkidMarks"
	_skid_root.top_level = true
	_rubber.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rubber.vertex_color_use_as_albedo = true
	_rubber.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rubber.roughness = 1.0
	var tread := Gradient.new()
	tread.offsets = PackedFloat32Array([0, .1, .29, .34, .39, .61, .66, .71, .9, 1])
	var colors := PackedColorArray()
	for alpha: float in [0, .95, .86, .43, .85, .85, .43, .86, .95, 0]:
		colors.append(Color(.065, .06, .055, alpha))
	tread.colors = colors
	var texture := GradientTexture1D.new()
	texture.gradient = tread
	texture.width = 64
	_rubber.albedo_texture = texture
	for i in 2:
		var ribbon := MeshInstance3D.new()
		var mesh := ImmediateMesh.new()
		_ribbons.append(mesh)
		ribbon.mesh = mesh
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_skid_root.add_child(ribbon)
	call_deferred("_attach_skid_root")

	_tire_smoke_gpu = _create_gpu_billboard_emitter(
		"TireSmokeGPU",
		Color(0.78, 0.81, 0.83, 0.34),
		64,
		1.14,
		Vector3(0.085, 0.03, 0.12),
		Vector3(0.0, 0.88, 0.28),
		46.0,
		0.55,
		1.55,
		0.34,
		0.92,
		Vector3(0.0, 0.48, 0.0),
		0.28
	)
	_right_smoke = _tire_smoke_gpu.duplicate() as GPUParticles3D
	_right_smoke.name = "TireSmokeRightGPU"
	add_child(_right_smoke)
	_align_smoke()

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

func set_rear_wheels(left: Vector3, right: Vector3) -> void:
	_rear_wheel_local_positions.assign([left, right])
	_align_smoke()

func _align_smoke() -> void:
	for i in 2:
		var wheel := _rear_wheel_local_positions[i]
		var emitter := _tire_smoke_gpu if i == 0 else _right_smoke
		emitter.position = Vector3(wheel.x, 0.115, wheel.z + 0.08)

func _update_effects(delta: float) -> void:
	_update_engine_smoke(delta)
	_smoke_timer = maxf(0.0, _smoke_timer - delta)
	_dust_timer = maxf(0.0, _dust_timer - delta)

	var slip := tire_slip(state)
	var smoke_active := slip > 0.24 and wetness < 0.8
	var offroad_active := state.is_offroad and state.speed_kmh > 16.0
	var speed_fx := clampf(state.speed_kmh / 120.0, 0.0, 1.0)

	if _tire_smoke_gpu:
		_tire_smoke_gpu.emitting = smoke_active
		_tire_smoke_gpu.amount_ratio = slip if smoke_active else 0.0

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
	_right_smoke.amount_ratio = _tire_smoke_gpu.amount_ratio
	_right_smoke.emitting = smoke_active
	if _offroad_dust_gpu and wetness > 0.0:
		_offroad_dust_gpu.amount_ratio *= 1.0 - wetness * 0.82

	if slip > 0.09:
		_spawn_skid_marks((0.16 + slip * 0.72) * (1.0 - wetness * 0.76))
	else:
		_drawing = false

	# CPU puffs remain only as occasional larger volume accents; the continuous
	# trail now comes from the GPU emitters above.
	if smoke_active and wetness < 0.35 and slip > 0.58 and state.speed_kmh > 42.0 and _smoke_timer <= 0.0:
		_spawn_smoke_puff(slip)
		_smoke_timer = lerpf(0.18, 0.085, slip)

	if offroad_active and wetness < 0.45 and state.speed_kmh > 42.0 and _dust_timer <= 0.0:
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

static func tire_slip(car: VehicleState) -> float:
	if car.is_offroad:
		return 0.0
	var lockup := smoothstep(0.55, 1.0, car.brake_input) * smoothstep(22.0, 88.0, car.speed_kmh)
	return maxf(lockup, smoothstep(0.08, 0.88, car.drift_intensity) * smoothstep(9.0, 36.0, car.speed_kmh))

func _spawn_skid_marks(intensity: float) -> void:
	var left := to_global(_rear_wheel_local_positions[0])
	if _drawing:
		var travel := left - (_edges[-1][0] + _edges[-1][1]) * 0.5
		var distance := Vector2(travel.x, travel.z).length()
		if distance < 0.32:
			return
		_drawing = distance < 3.5 and absf(travel.y) < 1.5
	var edges := PackedVector3Array()
	for wheel in _rear_wheel_local_positions:
		for side: float in [-0.125, 0.125]:
			var point := to_global(wheel + Vector3.RIGHT * side)
			if track and track.contains_surface_corridor(point, 0.2):
				point.y = track.get_drivable_surface_height(point)
			else:
				point.y = TerrainProfile.height_at(point.x, point.z)
			edges.append(point + Vector3.UP * 0.022)
	# Un corte vacío separa frenadas y evita unir el coche con su reaparición.
	if not _drawing and not _edges.is_empty():
		_append_edges(PackedVector3Array(), 0.0)
	_append_edges(edges, intensity if _drawing else 0.0)
	_drawing = true
	_redraw()

func _append_edges(edges: PackedVector3Array, ink: float) -> void:
	_edges.append(edges)
	_ink.append(ink)
	_times.append(_clock)

func _redraw() -> void:
	_refresh = _clock + 0.12
	while not _times.is_empty() and (_times.size() > MAX_SEGMENTS or _clock - _times[0] >= 22.0):
		_times.pop_front()
		_edges.pop_front()
		_ink.pop_front()
	if _edges.is_empty():
		_drawing = false
	for wheel in 2:
		var mesh := _ribbons[wheel]
		mesh.clear_surfaces()
		var drawing := false
		for i in _edges.size():
			if _edges[i].is_empty():
				if drawing:
					mesh.surface_end()
					drawing = false
				continue
			if not drawing:
				if i + 1 == _edges.size() or _edges[i + 1].is_empty():
					continue
				mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _rubber)
				drawing = true
			var alpha := _ink[i] * (1.0 - smoothstep(16.0, 22.0, _clock - _times[i]))
			for side in 2:
				mesh.surface_set_color(Color(1, 1, 1, alpha))
				mesh.surface_set_normal(Vector3.UP)
				mesh.surface_set_uv(Vector2(float(side), 0.5))
				mesh.surface_add_vertex(_edges[i][wheel * 2 + side])
		if drawing:
			mesh.surface_end()

func _spawn_smoke_puff(intensity: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	for local_position in _rear_wheel_local_positions:
		var world_position := to_global(Vector3(local_position.x, 0.15, local_position.z + 0.12))
		var lateral_bias := clampf(state.lateral_speed_body * 0.035, -0.55, 0.55)
		world_position += global_transform.basis.x.normalized() * lateral_bias
		_spawn_transient_puff(
			scene,
			world_position,
			Color(0.82, 0.84, 0.85, 0.085 + intensity * 0.12),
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
		var world_position := to_global(Vector3(local_position.x, 0.12, local_position.z + 0.15))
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
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * base_radius * 3.6
	puff.mesh = quad
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := _cloud_material()
	material.albedo_color = color
	material.uv1_scale.x = -1.0 if randf() < 0.5 else 1.0
	puff.material_override = material

	scene.add_child(puff)
	puff.global_position = world_position
	var phase := float(Time.get_ticks_msec() % 1000) * 0.001
	var side_drift := Vector3(
		sin(phase * 7.0) * 0.32,
		rise,
		cos(phase * 5.0) * 0.24
	)

	var tween := puff.create_tween()
	tween.set_parallel(true)
	tween.tween_property(puff, "scale", Vector3.ONE * end_scale, lifetime).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(puff, "global_position", world_position + side_drift, lifetime)
	tween.tween_property(material, "albedo_color:a", 0.0, lifetime)
	tween.chain().tween_callback(puff.queue_free)

func spawn_sparks(strength: float) -> void:
	var world := get_tree().current_scene
	if world == null or _spark_delay > 0.0:
		return

	_spark_delay = 0.12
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
	gradient.set_color(1, Color(1.0, 0.22, 0.02, 0.0))
	gradient.add_point(0.34, Color("#ffb13b"))
	var color_texture := GradientTexture1D.new()
	color_texture.gradient = gradient
	process.color_ramp = color_texture
	particles.process_material = process

	var spark_mesh := BoxMesh.new()
	particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	spark_mesh.size = Vector3(0.018, 0.06 + strength * 0.16, 0.018)
	var spark_material := StandardMaterial3D.new()
	spark_material.albedo_color = Color.WHITE
	spark_material.vertex_color_use_as_albedo = true
	spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_material.emission_enabled = true
	spark_material.emission = Color("#ff9d32")
	spark_material.emission_energy_multiplier = 3.8
	spark_material.roughness = 0.24
	spark_mesh.material = spark_material
	particles.draw_pass_1 = spark_mesh

	world.add_child(particles)
	# El contrato da intensidad sin punto de contacto. Estimar el extremo que avanza.
	var leading := Vector3(signf(state.lateral_speed_body) * 0.91, 0.34, 0.0)
	if absf(state.longitudinal_speed) >= absf(state.lateral_speed_body):
		leading = Vector3(0.0, 0.34, 1.84 if state.longitudinal_speed < 0.0 else -1.84)
	particles.global_position = to_global(leading)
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
	gradient.set_color(1, Color(base_color.r, base_color.g, base_color.b, 0.0))
	gradient.add_point(0.10, base_color)
	gradient.add_point(0.56, Color(base_color.r, base_color.g, base_color.b, base_color.a * 0.68))
	var gradient_texture := GradientTexture1D.new()
	gradient_texture.gradient = gradient
	process.color_ramp = gradient_texture
	particles.process_material = process

	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -55.0
	process.angular_velocity_max = 55.0
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, 0.23))
	growth.add_point(Vector2(0.45, 0.74))
	growth.add_point(Vector2(1.0, 1.0))
	var scale_texture := CurveTexture.new()
	scale_texture.curve = growth
	process.scale_curve = scale_texture
	var puff_mesh := QuadMesh.new()
	puff_mesh.size = Vector2.ONE * quad_size * 5.6
	var draw_material := _cloud_material()
	draw_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw_material.vertex_color_use_as_albedo = true
	puff_mesh.material = draw_material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-45, -3, -65), Vector3(90, 14, 130))
	particles.draw_pass_1 = puff_mesh
	add_child(particles)
	return particles

# Una textura compartida por todos los coches. La envolvente radial oculta el borde del plano.
static func _cloud_material() -> StandardMaterial3D:
	if _cloud_texture == null:
		var noise := FastNoiseLite.new()
		noise.seed = 943
		noise.frequency = 0.046
		noise.fractal_octaves = 5
		var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var radius := Vector2(x - 63.5, y - 63.5).length() / 63.5
				var turbulence := noise.get_noise_2d(x, y)
				var alpha := (1.0 - smoothstep(0.05, 1.0, radius)) * clampf(0.64 + turbulence * 0.85, 0.04, 1.0)
				image.set_pixel(x, y, Color(1, 1, 1, alpha))
		image.generate_mipmaps()
		_cloud_texture = ImageTexture.create_from_image(image)
	var material := StandardMaterial3D.new()
	material.albedo_texture = _cloud_texture
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.proximity_fade_enabled = true
	material.proximity_fade_distance = 0.42
	return material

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
