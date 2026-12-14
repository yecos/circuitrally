class_name VehiclePresenter3D
extends Node3D
## Aspecto, luces, sonido y efectos de un vehículo.
##
## Se coloca como hijo del nodo que mueve la simulación y solo lee VehicleState, así
## que el mismo presentador sirve en carrera y en Art Studio.

const GROUP := &"vehicle_presenters"

var state: VehicleState
## Opcional: permite inclinar el coche con el peralte y apoyar las marcas en la pista.
var track: TrackSpline
var body_color: Color = Color("#ef3f51")
var accent_color: Color = Color("#f6f4ed")
var effects: VehicleEffects3D

var _visual: Node3D
var _visual_detail_rig: Node3D
## Muelle de la carrocería (1/s² y 1/s): rebote corto y visible al frenar, acelerar y girar.
const SUSPENSION_STIFFNESS := 55.0
const SUSPENSION_DAMPING := 7.0
var _roll_velocity: float = 0.0
var _pitch_velocity: float = 0.0
var _wheel_nodes: Array[Node3D] = []
var _wheel_rest_y: Array[float] = []
var _gt_lod := 0
var _gt_lod_timer := 0.0
var _weather_wetness: float = 0.0
var _night_factor: float = 0.0
var _headlight_lights: Array[SpotLight3D] = []
var _fx_audio: VehicleFxAudio3D
var _brake_light_material: StandardMaterial3D
var _headlight_material: StandardMaterial3D

## Crea el presentador de un vehículo y lo añade a su nodo.
static func attach(
	vehicle: Node3D,
	vehicle_state: VehicleState,
	color: Color,
	track_data: TrackSpline = null
) -> VehiclePresenter3D:
	var presenter := VehiclePresenter3D.new()
	presenter.name = "VehiclePresenter"
	presenter.state = vehicle_state
	presenter.body_color = color
	presenter.track = track_data
	vehicle.add_child(presenter)
	return presenter

func _ready() -> void:
	add_to_group(GROUP)
	_build_visual()
	_build_visual_details()
	effects = VehicleEffects3D.new()
	effects.name = "VehicleEffects"
	effects.state = state
	effects.track = track
	add_child(effects)
	if _wheel_nodes.size() == 4:
		effects.set_rear_wheels(to_local(_wheel_nodes[2].global_position), to_local(_wheel_nodes[3].global_position))
	_build_audio()
	state.impact_registered.connect(_on_impact_registered)
	position.y = -state.ride_height

func _physics_process(delta: float) -> void:
	# El origen del coche va ride_height por encima de la calzada; el modelo apoya
	# las ruedas en su propio origen, así que se baja esa distancia (#59).
	position.y = -state.ride_height
	if state.active:
		_update_gt_lod(delta)
		_update_visuals(delta)

func _on_impact_registered(impact_speed_mps: float, _impulse_ns: float) -> void:
	var strength := clampf(impact_speed_mps / 24.0, 0.08, 1.0)
	_fx_audio.trigger_impact(strength)
	if impact_speed_mps > 2.0:
		effects.spawn_sparks(clampf(strength, 0.18, 1.0))

func _build_visual() -> void:
	var built: Dictionary = RaceCarVisual3D.build(self, body_color, accent_color)
	_visual = built.root as Node3D
	_wheel_nodes.clear()
	_wheel_rest_y.clear()
	for wheel in built.wheels:
		_wheel_nodes.append(wheel as Node3D)
		_wheel_rest_y.append((wheel as Node3D).position.y)

func _build_visual_details() -> void:
	_visual_detail_rig = Node3D.new()
	_visual_detail_rig.name = "VehicleDetailRig"
	add_child(_visual_detail_rig)

	_headlight_material = StandardMaterial3D.new()
	_headlight_material.albedo_color = Color("#fff4d8")
	_headlight_material.roughness = 0.12
	_headlight_material.metallic = 0.08
	_headlight_material.emission_enabled = true
	_headlight_material.emission = Color("#fff0bd")
	_headlight_material.emission_energy_multiplier = 1.8

	_brake_light_material = StandardMaterial3D.new()
	_brake_light_material.albedo_color = Color("#8f101d")
	_brake_light_material.roughness = 0.18
	_brake_light_material.metallic = 0.06
	_brake_light_material.emission_enabled = true
	_brake_light_material.emission = Color("#ff2438")
	_brake_light_material.emission_energy_multiplier = 0.75

	var carbon := RaceCarVisual3D.material(Color("#0d1116"), 0.42, 0.22)
	if _visual.has_meta("gt_art_candidate"):
		for side in [-1.0, 1.0]:
			var beam := SpotLight3D.new()
			beam.name = "HeadlightL" if side < 0.0 else "HeadlightR"
			beam.position = Vector3(side * 0.48, 0.40, -1.55)
			beam.rotation_degrees.x = -5.0
			beam.light_color = Color("#fff0c8")
			beam.light_energy = 0.0
			beam.spot_range = 42.0
			beam.spot_angle = 31.0
			_visual_detail_rig.add_child(beam)
			_headlight_lights.append(beam)
		_build_gt_light_details()
		return
	for side in [-1.0, 1.0]:
		_visual_detail_rig.add_child(
			RaceCarVisual3D.box(
				Vector3(0.42, 0.095, 0.055),
				Vector3(0.43 * side, 0.54, -1.49),
				_headlight_material
			)
		)
		var headlight := SpotLight3D.new()
		headlight.name = "HeadlightL" if side < 0.0 else "HeadlightR"
		headlight.position = Vector3(0.43 * side, 0.54, -1.54)
		headlight.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
		headlight.light_color = Color("#fff0c8")
		headlight.light_energy = 0.0
		headlight.spot_range = 42.0
		headlight.spot_angle = 31.0
		headlight.spot_attenuation = 1.35
		headlight.shadow_enabled = false
		_visual_detail_rig.add_child(headlight)
		_headlight_lights.append(headlight)

		_visual_detail_rig.add_child(
			RaceCarVisual3D.box(
				Vector3(0.38, 0.085, 0.055),
				Vector3(0.45 * side, 0.52, 1.49),
				_brake_light_material
			)
		)

	# A compact center rain/brake light and a low diffuser edge make the rear
	# silhouette readable during braking and drift without replacing the GT mesh.
	_visual_detail_rig.add_child(
		RaceCarVisual3D.box(
			Vector3(0.18, 0.07, 0.045),
			Vector3(0.0, 0.45, 1.51),
			_brake_light_material
		)
	)
	_visual_detail_rig.add_child(
		RaceCarVisual3D.box(
			Vector3(1.44, 0.055, 0.12),
			Vector3(0.0, 0.19, 1.47),
			carbon
		)
	)

# Pilotos de freno y brillo de faros para los coches GT, en las esquinas del modelo.
# Usan los mismos materiales que el coche base, así que frenan y se encienden igual.
func _build_gt_light_details() -> void:
	if int(_visual.get_meta("gt_variant",0)) == 2:
		for side in [-1.0,1.0]:
			_build_gt2_fender_arch(side)
	for suffix in ["L", "R"]:
		var head := AssetLibrary3D.find_node_recursive(_visual, "Headlight_" + suffix) as Node3D
		var tail := AssetLibrary3D.find_node_recursive(_visual, "Taillight_" + suffix) as Node3D
		if head:
			_visual_detail_rig.add_child(RaceCarVisual3D.box(
				Vector3(0.30, 0.05, 0.03), _visual.transform * head.position + Vector3(0.0, 0.0, -0.01), _headlight_material))
		if tail:
			_visual_detail_rig.add_child(RaceCarVisual3D.box(
				Vector3(0.30, 0.05, 0.03), _visual.transform * tail.position + Vector3(0.0, 0.0, 0.01), _brake_light_material))
	var tail_l := AssetLibrary3D.find_node_recursive(_visual, "Taillight_L") as Node3D
	if tail_l:
		var center := _visual.transform * tail_l.position
		_visual_detail_rig.add_child(RaceCarVisual3D.box(
			Vector3(0.14, 0.04, 0.03), Vector3(0.0, center.y + 0.06, center.z + 0.01), _brake_light_material))


func _build_gt2_fender_arch(side: float) -> void:
	# Dark inner liner masks the exposed, faceted shell behind the front wheel.
	# It sits inboard of the tire, so the wheel can steer without clipping it.
	var center := Vector3(side*0.817,0.342,-1.14)
	var material := RaceCarVisual3D.material(Color("#11151a"),0.84,0.02)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var liner_center := Vector3(side*0.62,center.y,center.z)
	for i in range(32):
		var a0 := TAU*float(i)/32.0
		var a1 := TAU*float(i+1)/32.0
		var edge0 := liner_center+Vector3(0.0,0.40*sin(a0),0.40*cos(a0))
		var edge1 := liner_center+Vector3(0.0,0.40*sin(a1),0.40*cos(a1))
		for v in [liner_center,edge0,edge1]:
			st.add_vertex(v)
	st.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.name = "GT2_FenderLiner"
	mesh.mesh = st.commit()
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(mesh)

func _build_audio() -> void:
	var engine_audio := EngineAudio3D.new()
	engine_audio.name = "EngineAudio"
	engine_audio.state = state
	engine_audio.variant = int(_visual.get_meta("gt_variant", 1))
	add_child(engine_audio)

	_fx_audio = VehicleFxAudio3D.new()
	_fx_audio.name = "TiresAndImpactAudio"
	_fx_audio.state = state
	add_child(_fx_audio)

func set_environment_visuals(wetness: float, night_factor: float) -> void:
	_weather_wetness = clampf(wetness, 0.0, 1.0)
	if effects:
		effects.wetness = _weather_wetness
	if _fx_audio:
		_fx_audio.wetness = _weather_wetness
	_night_factor = clampf(night_factor, 0.0, 1.0)
	for headlight in _headlight_lights:
		if not is_instance_valid(headlight):
			continue
		headlight.visible = _night_factor > 0.04
		headlight.light_energy = lerpf(0.0, 11.5, _night_factor)
		headlight.spot_range = lerpf(30.0, 62.0, _night_factor)

func _update_visuals(delta: float) -> void:
	if _visual == null:
		return

	var bank_roll := deg_to_rad(track.get_bank_degrees_at_world(global_position)) if track != null else 0.0
	# Suspensión estilo GTA V: la carrocería se inclina y cabecea bastante y rebota un poco al
	# asentarse (muelle amortiguado en lugar de un suavizado).
	var body_roll := clampf(-state.lateral_accel_g * 0.075, -0.13, 0.13)
	var shift_pitch := -state.shift_kick * 0.035
	var accel_pitch := clampf(-state.longitudinal_accel_g * 0.05, -0.09, 0.09)
	var target_roll := bank_roll + body_roll
	var target_pitch := accel_pitch + shift_pitch

	_roll_velocity += ((target_roll - _visual.rotation.z) * SUSPENSION_STIFFNESS - _roll_velocity * SUSPENSION_DAMPING) * delta
	_pitch_velocity += ((target_pitch - _visual.rotation.x) * SUSPENSION_STIFFNESS - _pitch_velocity * SUSPENSION_DAMPING) * delta
	_visual.rotation.z += _roll_velocity * delta
	_visual.rotation.x += _pitch_velocity * delta
	if _visual_detail_rig:
		_visual_detail_rig.rotation.z = _visual.rotation.z
		_visual_detail_rig.rotation.x = _visual.rotation.x

	if _brake_light_material:
		var rain_visibility := _weather_wetness * 0.34
		var brake_glow := clampf(
			maxf(
				state.brake_input + (0.35 if state.is_shifting and state.longitudinal_accel_g < -0.05 else 0.0),
				rain_visibility
			),
			0.0,
			1.0
		)
		_brake_light_material.emission_energy_multiplier = lerpf(0.75, 5.2, brake_glow)
		_brake_light_material.albedo_color = Color("#8f101d").lerp(Color("#ff3042"), brake_glow)
	if _headlight_material:
		_headlight_material.emission_energy_multiplier = (
			lerpf(1.7, 2.6, clampf(state.speed_kmh / 160.0, 0.0, 1.0))
			+ _night_factor * 2.8
		)

	var steer_angle := deg_to_rad(state.steering_angle_deg)
	for i in range(_wheel_nodes.size()):
		var wheel := _wheel_nodes[i]
		var is_front := i < 2
		var wheel_steer := -steer_angle if is_front else 0.0
		wheel.rotation.y = lerpf(wheel.rotation.y, wheel_steer, 1.0 - exp(-14.0 * delta))
		wheel.rotation.x += state.wheel_angular_speed * delta

		var suspension_load := absf(state.lateral_accel_g) * 0.014 + absf(state.longitudinal_accel_g) * 0.010
		var suspension_wave := sin(Time.get_ticks_msec() * 0.013 + float(i)) * 0.010
		wheel.position.y = _wheel_rest_y[i] + suspension_wave - suspension_load * (1.0 if i % 2 == 0 else -1.0)

# Distance-based visual mesh replacement; never touches the physics body.
func _update_gt_lod(delta: float) -> void:
	if not is_instance_valid(_visual) or not _visual.has_meta("gt_variant"):
		return
	_gt_lod_timer += delta
	if _gt_lod_timer < 0.25:
		return
	_gt_lod_timer = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var distance := global_position.distance_to(camera.global_position)
	var target := _gt_lod
	match _gt_lod:
		0:
			if distance > 65.0: target = 2
			elif distance > 28.0: target = 1
		1:
			if distance < 22.0: target = 0
			elif distance > 65.0: target = 2
		2:
			if distance < 22.0: target = 0
			elif distance < 55.0: target = 1
	if target == _gt_lod:
		return
	_switch_gt_lod(target)

func _switch_gt_lod(target: int) -> void:
	var variant := int(_visual.get_meta("gt_variant"))
	var path := "res://assets/vehicles/gt_r%d/gt_r%d_lod%d.glb" % [variant, variant, target]
	if not ResourceLoader.exists(path):
		return
	var replacement := (load(path) as PackedScene).instantiate() as Node3D
	var next_wheels := AssetLibrary3D.car_wheels(replacement)
	if next_wheels.size() != 4:
		replacement.free()
		return
	replacement.transform = _visual.transform
	replacement.set_meta("gt_art_candidate", true)
	replacement.set_meta("gt_variant", variant)
	RaceCarVisual3D.add_gt_light_markers(replacement)
	RaceCarVisual3D.satin_finish(replacement)
	var old := _visual
	remove_child(old)
	replacement.name = "RaceCarVisual"
	add_child(replacement)
	_visual = replacement
	for i in range(4):
		var rest := next_wheels[i].position.y
		next_wheels[i].rotation = _wheel_nodes[i].rotation
		next_wheels[i].position.y = rest + _wheel_nodes[i].position.y - _wheel_rest_y[i]
		_wheel_rest_y[i] = rest
	_wheel_nodes.assign(next_wheels)
	old.queue_free()
	_gt_lod = target
