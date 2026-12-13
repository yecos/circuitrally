class_name RaceCamera3D
extends Camera3D

## Valores por defecto según los referentes del Hub (studio/gdd/10-camaras.md):
## persecución baja y centrada, horizonte visible y coche en el tercio inferior.
@export var height: float = 3.6
@export var follow_distance: float = 5.6
@export var look_ahead: float = 4.0
## Altura sobre el coche del punto al que mira la cámara, en metros.
@export var look_height: float = 0.6
@export var position_smoothing: float = 6.4
@export var target_smoothing: float = 8.2
@export var base_fov: float = 58.0
@export var speed_fov_gain: float = 8.0
@export var drift_look_gain: float = 0.08
@export var drift_follow_gain: float = 0.025
@export var drift_follow_limit: float = 0.35
@export var drift_look_limit: float = 0.85
@export var drift_fov_gain: float = 2.4
@export var brake_push_gain: float = 0.85
@export var acceleration_pull_gain: float = 0.52
@export var max_camera_roll_deg: float = 0.75
@export var speed_shake_strength: float = 0.055
@export var offroad_shake_strength: float = 0.13

## The close chase rig rides with the car, keeping only angular and suspension lag.
var lock_translation := false
var speed_look_gain := 2.8
var _anchor := Vector3.ZERO

func reset_anchor(at: Vector3) -> void:
	_anchor = at

var target: Node3D
var state: VehicleState
var _smoothed_target: Vector3
var _smoothed_roll: float = 0.0
## Grados que se sacude la cámara con el golpe más fuerte (unos 80 km/h contra un muro).
@export var impact_shake_strength_deg: float = 1.6
var _impact_shake: float = 0.0
var _listening_state: VehicleState

func _on_impact_registered(impact_speed_mps: float, _impulse_ns: float) -> void:
	_impact_shake = maxf(_impact_shake, clampf((impact_speed_mps - 2.0) / 20.0, 0.0, 1.0))

func _ready() -> void:
	current = true
	fov = base_fov
	# La cámara se mueve en cada fotograma; no debe interpolarse ella misma.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	if target:
		_smoothed_target = target.global_position

func _process(delta: float) -> void:
	if target == null or state == null:
		return
	if state != _listening_state:
		if _listening_state != null and _listening_state.impact_registered.is_connected(_on_impact_registered):
			_listening_state.impact_registered.disconnect(_on_impact_registered)
		state.impact_registered.connect(_on_impact_registered)
		_listening_state = state

	# Posición del coche interpolada entre pasos de física: movimiento suave a cualquier FPS.
	var target_transform := target.get_global_transform_interpolated()
	var target_position := target_transform.origin
	if lock_translation:
		var travel := target_position - _anchor
		global_position += travel
		_smoothed_target += travel
	_anchor = target_position
	var forward := -target_transform.basis.z.normalized()
	var right := target_transform.basis.x.normalized()
	var lateral_velocity := state.lateral_speed_body
	var drift_target_offset := clampf(lateral_velocity * drift_look_gain, -drift_look_limit, drift_look_limit)
	var drift_camera_offset := clampf(lateral_velocity * drift_follow_gain, -drift_follow_limit, drift_follow_limit)

	var speed_ratio: float = clampf(state.speed_kmh / 170.0, 0.0, 1.0)
	var accel_pull := clampf(state.longitudinal_accel_g, -1.2, 1.2)
	var dynamic_distance := follow_distance
	dynamic_distance += maxf(0.0, accel_pull) * acceleration_pull_gain
	dynamic_distance -= maxf(0.0, -accel_pull) * brake_push_gain

	var shake_strength := speed_shake_strength * pow(speed_ratio, 2.0)
	if state.is_offroad:
		shake_strength += offroad_shake_strength * clampf(state.speed_kmh / 90.0, 0.0, 1.0)
	var clock := Time.get_ticks_msec() * 0.001
	var shake_x := sin(clock * 24.0 + state.speed_kmh * 0.017) * shake_strength
	var shake_y := sin(clock * 31.0 + 1.7) * shake_strength * 0.65

	var desired_position := (
		target_position
		+ Vector3.UP * (height + shake_y)
		- forward * dynamic_distance
		+ right * (drift_camera_offset + shake_x)
	)
	var desired_target := (
		target_position
		+ forward * (look_ahead + speed_ratio * speed_look_gain)
		+ right * drift_target_offset
		+ Vector3.UP * look_height
	)

	var position_weight := 1.0 - exp(-position_smoothing * delta)
	var target_weight := 1.0 - exp(-target_smoothing * delta)

	global_position = global_position.lerp(desired_position, position_weight)
	_smoothed_target = _smoothed_target.lerp(desired_target, target_weight)
	look_at(_smoothed_target, Vector3.UP)

	var roll_target := clampf(
		-state.lateral_accel_g * deg_to_rad(0.95)
		- state.steering_input * deg_to_rad(0.55),
		-deg_to_rad(max_camera_roll_deg),
		deg_to_rad(max_camera_roll_deg)
	)
	_smoothed_roll = lerp_angle(_smoothed_roll, roll_target, 1.0 - exp(-5.5 * delta))
	rotate_object_local(Vector3.FORWARD, _smoothed_roll)

	# Sacudida corta al chocar, proporcional a la fuerza del golpe.
	if _impact_shake > 0.001:
		var wave := clock * 47.0
		rotate_object_local(Vector3.RIGHT, deg_to_rad(sin(wave) * impact_shake_strength_deg * _impact_shake))
		rotate_object_local(Vector3.UP, deg_to_rad(sin(wave * 1.37 + 0.8) * impact_shake_strength_deg * 0.7 * _impact_shake))
		_impact_shake = move_toward(_impact_shake, 0.0, delta * 2.8)

	var target_fov := (
		base_fov
		+ pow(speed_ratio, 0.82) * speed_fov_gain
		+ state.drift_intensity * drift_fov_gain
	)
	if state.is_shifting:
		target_fov += 0.45
	fov = lerp(fov, target_fov, 1.0 - exp(-5.2 * delta))
