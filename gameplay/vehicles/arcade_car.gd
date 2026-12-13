class_name ArcadeCarController3D
extends CharacterBody3D

# ---------------------------------------------------------------------------
# Driver / legacy tuning surface
# ---------------------------------------------------------------------------

@export var input_enabled: bool = true
@export var top_speed: float = 44.0
@export var reverse_speed: float = 11.0
@export var acceleration: float = 15.0
@export var brake_force: float = 58.0
@export var rolling_drag: float = 8.0
@export var lateral_grip: float = 14.0
@export var steering_rate: float = 1.8
@export var offroad_drag: float = 30.0
@export var turbo_force: float = 16.0
## Altura del origen del coche sobre el asfalto. El origen es la base del coche: la caja de
## colisión y los modelos tienen las ruedas a la altura 0, así que solo hace falta el hueco
## hasta el fondo del neumático (los GT bajan 0,065-0,071 m por debajo del origen).
@export var ride_height: float = 0.07
## Metros que retrocede el coche al volver a la pista con la acción "respawn" (tecla X).
@export var respawn_back_distance_m: float = 50.0

# ---------------------------------------------------------------------------
# Chassis / tire model
# ---------------------------------------------------------------------------

@export_group("Vehicle Dynamics")
@export var vehicle_mass: float = 1380.0
@export var yaw_inertia: float = 2500.0
@export var wheelbase: float = 2.62
@export var cg_to_front: float = 1.18
@export var cg_height: float = 0.48
@export var tire_mu: float = 1.6
@export var front_cornering_stiffness: float = 82000.0
@export var rear_cornering_stiffness: float = 90000.0
@export var max_steer_low_speed_deg: float = 29.0
@export var max_steer_high_speed_deg: float = 5.0
## Rapidez con la que el giro máximo baja de max_steer_low_speed_deg a max_steer_high_speed_deg
## al ganar velocidad: más bajo = menos giro ya a velocidad media (teclado: A/D giran a fondo).
@export var steer_speed_curve: float = 0.55
## Velocidad (m/s) en la que el giro llega a max_steer_high_speed_deg. Separada de top_speed para
## que bajar la velocidad punta no cambie cuánto gira el coche a cada velocidad.
@export var steering_speed_reference: float = 48.0
@export var aero_drag_coefficient_area: float = 0.72
## Carga aerodinámica (Cl·A, m²): empuja el coche contra el suelo y da más agarre cuanto más
## rápido va, sin añadir resistencia. 0 = sin carga.
@export var downforce_area: float = 5.5
## Agarre del eje delantero respecto al trasero (1 = igual). Más alto = el morro entra mejor en
## la curva en lugar de empujar de frente.
@export var front_grip_bias: float = 0.95
@export var rolling_resistance_coefficient: float = 0.016
@export var stability_assist: float = 0.24
@export var max_controlled_slip_deg: float = 32.0
@export var spin_recovery_strength: float = 15.0
## 0 = tope de derrape fijo. Más alto = el límite de ángulo empieza a actuar antes y de forma progresiva.
@export_range(0.0, 0.8) var slip_limit_softness: float = 0.35
## 0 = el giro se recorta en seco al llegar a su límite. Más alto = se reconduce suavemente (1/s).
@export var yaw_cap_smoothing: float = 14.0
## Asistencia de derrape (1/s). 0 = desactivada. Con gas y ya derrapando, acerca el ángulo
## al que pide el volante: hacia la curva = drift_max_slip_deg, contravolante = drift_min_slip_deg.
@export var drift_assist_strength: float = 5.0
@export var drift_min_slip_deg: float = 10.0
@export var drift_max_slip_deg: float = 28.0
## Ángulo a partir del cual se considera que el coche ya está derrapando.
@export var drift_entry_slip_deg: float = 5.0
@export var drift_min_speed_mps: float = 9.0
## Dos modos: en agarre (normal) la ayuda de estabilidad es grip_stability_assist y no hay
## asistencia de derrape; el modo derrape empieza con el freno de mano o si el coche se cruza
## más de drift_mode_entry_slip_deg, usa stability_assist y termina al enderezarse.
@export var grip_stability_assist: float = 0.45
## Control de tracción en modo agarre: parte del agarre trasero que puede usar el motor
## (0.72 = sin control, como en modo derrape). Más bajo = acelerar en curva no suelta la trasera.
@export var grip_traction_limit: float = 0.45
@export var drift_mode_entry_slip_deg: float = 25.0
## Derrape de gas: grados que suma el acelerador a fondo al ángulo objetivo (y resta al levantar).
@export var drift_throttle_angle_deg: float = 10.0
## Parte de la velocidad que pierde un derrape asistido y que se conserva (0 = ninguna).
@export_range(0.0, 1.0) var drift_speed_retention: float = 0.65
## Freno de mano: agarre lateral que conserva la trasera (1 = sin efecto), fuerza con la que
## frena la trasera (N) y rapidez con la que se aplica y se suelta (1/s).
@export var handbrake_rear_grip: float = 0.15
@export var handbrake_brake_force_n: float = 5200.0
@export var handbrake_rate: float = 12.0
## Agarre de cada superficie respecto al asfalto (1).
@export var surface_grip_cobblestone: float = 0.88
@export var surface_grip_gravel: float = 0.72
@export var surface_grip_offroad: float = 0.45

@export_group("Collision Physics")
@export var car_restitution: float = 0.18
@export var static_restitution: float = 0.10
@export var collision_friction: float = 0.24
@export var collision_yaw_transfer: float = 0.28
@export var impact_damage_threshold_mps: float = 4.0
## Daño que recibe la pieza golpeada por cada m/s por encima del umbral (ver VehicleDamage).
@export var impact_damage_scale: float = 0.045
## Daño por segundo de la chapa al rozar con fuerza contra otro coche o un muro.
@export var scrape_damage_rate: float = 0.05
## Velocidad (m/s) con la que se separan dos coches que siguen tocándose tras el golpe,
## para que no se queden pegados.
@export var contact_separation_speed: float = 1.2
## Grados que tira la dirección con una suspensión delantera rota.
@export var damage_steering_pull_deg: float = 1.5

@export_group("Driver Feel")
@export var throttle_rise_rate: float = 3.8
@export var throttle_release_rate: float = 7.5
@export var brake_rise_rate: float = 9.0
@export var brake_release_rate: float = 11.0
@export var steering_input_rate: float = 4.8
@export var steering_return_rate: float = 8.5
@export var countersteer_input_rate: float = 8.5
@export var input_deadzone: float = 0.015

# ---------------------------------------------------------------------------
# Engine / transmission
# ---------------------------------------------------------------------------

@export_group("Powertrain")
@export var idle_rpm: float = 1050.0
@export var redline_rpm: float = 7600.0
@export var upshift_rpm_full_throttle: float = 7050.0
@export var upshift_rpm_light_throttle: float = 5600.0
@export var downshift_rpm: float = 2850.0
@export var max_engine_torque_nm: float = 335.0
@export var final_drive: float = 4.10
@export var driveline_efficiency: float = 0.90
@export var wheel_radius: float = 0.31
@export var reverse_ratio: float = 3.20
@export var gear_ratios: Array[float] = [3.20, 2.25, 1.70, 1.35, 1.10]
@export var upshift_times: Array[float] = [0.24, 0.20, 0.18, 0.17]
@export var downshift_time: float = 0.18
@export var shift_lockout_time: float = 0.14
@export var downshift_blip_rpm: float = 260.0

# ---------------------------------------------------------------------------
# Consumables
# ---------------------------------------------------------------------------

@export_group("Race Systems")
@export var fuel_capacity_liters: float = 42.0
@export var fuel_burn_per_second: float = 0.035
@export var tire_wear_rate: float = 0.00032
@export var pit_service_rate: float = 0.55

# ---------------------------------------------------------------------------
# Public runtime state
# ---------------------------------------------------------------------------

var track: TrackSpline

## Contrato de solo lectura para la presentación. Se actualiza con publish_state().
var state: VehicleState = VehicleState.new()

var speed_kmh: float = 0.0
var signed_speed_kmh: float = 0.0
var is_offroad: bool = false
var slip_amount: float = 0.0
var drift_intensity: float = 0.0
var vehicle_slip_angle_deg: float = 0.0
var front_slip_angle_deg: float = 0.0
var rear_slip_angle_deg: float = 0.0
var lateral_accel_g: float = 0.0
var longitudinal_accel_g: float = 0.0
var front_tire_saturation: float = 0.0
var rear_tire_saturation: float = 0.0

var last_impact_speed_mps: float = 0.0
var last_impact_impulse_ns: float = 0.0
var impact_count: int = 0

var engine_rpm: float = 1050.0
var current_gear: int = 1
var pending_gear: int = 1
var is_shifting: bool = false
var throttle_input: float = 0.0
var brake_input: float = 0.0
var steering_input: float = 0.0
var steering_angle_deg: float = 0.0

var fuel_liters: float = 42.0
var tire_health: float = 1.0
## Daño por piezas. damage es su media ponderada; ponerlo a 0 repara el coche entero.
var damage_model: VehicleDamage = VehicleDamage.new()
var damage: float = 0.0:
	set(value):
		if value <= 0.0 and damage_model != null:
			damage_model.repair_all()
		damage = clampf(value, 0.0, 1.0)
var in_pit_lane: bool = false
var pit_servicing: bool = false
var replay_mode: bool = false

var autopilot_enabled: bool = false
var autopilot_target_speed: float = 27.0
var autopilot_lookahead: float = 0.018
var autopilot_recoveries: int = 0
var respawn_count: int = 0
var _respawn_was_pressed: bool = false

# ---------------------------------------------------------------------------
# Dynamic state in the car body frame
# longitudinal_speed: +forward, lateral_speed_body: +right, yaw_rate: +right turn
# ---------------------------------------------------------------------------

var longitudinal_speed: float = 0.0
var lateral_speed_body: float = 0.0
var yaw_rate: float = 0.0
var longitudinal_accel: float = 0.0
var lateral_accel: float = 0.0

var _previous_longitudinal_speed: float = 0.0
var _shift_timer: float = 0.0
var _shift_total_time: float = 0.0
var _shift_lockout_timer: float = 0.0
var _shift_from_gear: int = 1
var _shift_committed: bool = false
var _shift_kick: float = 0.0
var _stationary_reverse_hold: float = 0.0
## Freno de mano (acción "handbrake", Espacio), 0..1 con una rampa corta.
var handbrake_input: float = 0.0
## Superficie bajo el coche: "asphalt", "cobblestone", "gravel" (de RallyRoute) o "asphalt".
var surface_type: String = "asphalt"
## Verdadero en modo derrape (ver grip_stability_assist).
var drift_mode: bool = false
var _drift_exit_timer: float = 0.0
var _surface_timer: float = 0.0
var _route_distance_hint: float = -1.0
var _steering_reversal_target: float = 0.0
var _autopilot_stuck_time: float = 0.0
var _pre_move_velocity: Vector3 = Vector3.ZERO
var _resolved_vehicle_collision_frames: Dictionary = {}
var _contact_event_frames: Dictionary = {}

var _replay_saved: Dictionary = {}

const AIR_DENSITY := 1.225
const GRAVITY_ACCEL := 9.81

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	fuel_liters = fuel_capacity_liters
	engine_rpm = idle_rpm
	_build_collision()
	publish_state()

func _physics_process(delta: float) -> void:
	if replay_mode:
		velocity = Vector3.ZERO
		state.active = false
		return
	if not input_enabled and not autopilot_enabled:
		state.active = false
		return

	var throttle := 0.0
	var brake_reverse := 0.0
	var steer := 0.0
	var boost := false
	var pit_requested := false
	var handbrake_target := 0.0

	if autopilot_enabled:
		var controls := _autopilot_controls()
		throttle = float(controls.throttle)
		brake_reverse = float(controls.brake)
		steer = float(controls.steer)
		boost = bool(controls.boost)
	else:
		throttle = Input.get_action_strength("accelerate")
		brake_reverse = Input.get_action_strength("brake_reverse")
		handbrake_target = Input.get_action_strength("handbrake")
		steer = Input.get_axis("steer_left", "steer_right")
		boost = Input.is_action_pressed("boost")
		pit_requested = Input.is_action_pressed("pit_service")
		# Flanco de pulsación propio: is_action_just_pressed puede perder pulsaciones en la física.
		var respawn_pressed := Input.is_action_pressed("respawn")
		var respawn_requested := respawn_pressed and not _respawn_was_pressed
		_respawn_was_pressed = respawn_pressed
		if respawn_requested and respawn_on_track():
			return

	# Human and AI drivers pass through the same pedal/steering response model.
	_update_driver_inputs(delta, throttle, brake_reverse, steer)
	handbrake_input = move_toward(handbrake_input, handbrake_target, handbrake_rate * delta)
	_update_surface_type(delta)

	in_pit_lane = track != null and track.is_in_pit_zone(global_position)
	is_offroad = track != null and not track.is_on_track(global_position, -0.20)

	_update_transmission(delta, not autopilot_enabled and handbrake_input < 0.05)
	_step_vehicle_dynamics(delta, boost)
	_apply_world_motion(delta)
	_update_surface_height()
	_update_race_state(delta, pit_requested, boost)

	if autopilot_enabled:
		_update_autopilot_recovery(delta)
	publish_state()
	state.active = true

## Copia la simulación al contrato que lee la presentación.
func publish_state() -> void:
	state.ride_height = ride_height
	state.speed_kmh = speed_kmh
	state.longitudinal_speed = longitudinal_speed
	state.lateral_speed_body = lateral_speed_body
	state.planar_velocity = _world_planar_velocity() if is_inside_tree() else Vector3.ZERO
	state.longitudinal_accel_g = longitudinal_accel_g
	state.lateral_accel_g = lateral_accel_g
	state.wheel_angular_speed = longitudinal_speed / maxf(0.05, wheel_radius)
	state.vehicle_slip_angle_deg = vehicle_slip_angle_deg
	state.drift_intensity = drift_intensity
	state.engine_rpm = engine_rpm
	state.idle_rpm = idle_rpm
	state.redline_rpm = redline_rpm
	state.current_gear = current_gear
	state.is_shifting = is_shifting
	state.shift_kick = _shift_kick
	state.throttle_input = throttle_input
	state.brake_input = brake_input
	state.steering_input = steering_input
	state.steering_angle_deg = steering_angle_deg
	state.fuel_ratio = fuel_liters / maxf(0.001, fuel_capacity_liters)
	state.tire_health = tire_health
	state.damage = damage
	state.part_damage = damage_model.parts
	state.engine_heat = damage_model.engine_heat
	state.is_offroad = is_offroad
	state.in_pit_lane = in_pit_lane
	state.pit_servicing = pit_servicing

## Detiene la simulación para que una repetición coloque el coche.
func begin_replay() -> void:
	_replay_saved = {
		"transform": global_transform,
		"velocity": velocity,
		"input_enabled": input_enabled,
		"autopilot_enabled": autopilot_enabled
	}
	replay_mode = true
	input_enabled = false
	autopilot_enabled = false
	# La repetición coloca el coche en cada fotograma: sin interpolación de física.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func set_replay_pose(pose: Transform3D) -> void:
	if not replay_mode:
		return
	global_transform = pose
	velocity = Vector3.ZERO

## Devuelve el coche al instante anterior a la repetición.
func end_replay() -> void:
	if _replay_saved.is_empty():
		return
	global_transform = _replay_saved.transform
	velocity = _replay_saved.velocity
	input_enabled = _replay_saved.input_enabled
	autopilot_enabled = _replay_saved.autopilot_enabled
	replay_mode = false
	_replay_saved = {}
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	if is_inside_tree():
		reset_physics_interpolation()

func _update_driver_inputs(
	delta: float,
	throttle_target: float,
	brake_target: float,
	steer_target: float
) -> void:
	throttle_target = clampf(throttle_target, 0.0, 1.0)
	brake_target = clampf(brake_target, 0.0, 1.0)
	steer_target = clampf(steer_target, -1.0, 1.0)

	var throttle_rate := throttle_rise_rate if throttle_target > throttle_input else throttle_release_rate
	var brake_rate := brake_rise_rate if brake_target > brake_input else brake_release_rate
	throttle_input = move_toward(throttle_input, throttle_target, throttle_rate * delta)
	brake_input = move_toward(brake_input, brake_target, brake_rate * delta)

	if absf(steer_target) < input_deadzone:
		steer_target = 0.0

	# Analog inputs get a little extra precision around center. Keyboard input still
	# reaches full lock, but the temporal ramp prevents A/D from behaving like switches.
	if absf(steer_target) > 0.0:
		steer_target = signf(steer_target) * pow(absf(steer_target), 1.08)

	if (
		absf(steer_target) > 0.10
		and absf(steering_input) > 0.10
		and signf(steer_target) != signf(steering_input)
	):
		_steering_reversal_target = signf(steer_target)

	if (
		_steering_reversal_target != 0.0
		and (
			absf(steer_target) < 0.10
			or signf(steer_target) != signf(_steering_reversal_target)
		)
	):
		_steering_reversal_target = 0.0

	var steering_rate := steering_input_rate
	if is_zero_approx(steer_target):
		steering_rate = steering_return_rate
	elif _steering_reversal_target != 0.0:
		steering_rate = countersteer_input_rate

	steering_input = move_toward(steering_input, steer_target, steering_rate * delta)

	if (
		_steering_reversal_target != 0.0
		and absf(steering_input - steer_target) < 0.06
	):
		_steering_reversal_target = 0.0

func _step_vehicle_dynamics(delta: float, boost: bool) -> void:
	var speed_abs := absf(longitudinal_speed)
	var direction_sign := 1.0 if longitudinal_speed >= -0.05 else -1.0

	var damage_factor := damage_model.power_factor()
	var wear_grip := lerpf(0.66, 1.0, clampf(tire_health, 0.0, 1.0))
	var grip_scale := pow(maxf(0.25, lateral_grip / 14.0), 0.34)
	var surface_mu := tire_mu * wear_grip * grip_scale * _surface_grip_factor()
	if is_offroad:
		surface_mu *= surface_grip_offroad
	_update_drift_mode(delta, speed_abs)
	var assist_level := stability_assist if drift_mode else grip_stability_assist

	var normalized_speed := clampf(speed_abs / maxf(1.0, steering_speed_reference), 0.0, 1.0)
	var max_steer := deg_to_rad(lerpf(max_steer_low_speed_deg, max_steer_high_speed_deg, pow(normalized_speed, steer_speed_curve)))
	var steer_target := steering_input * max_steer
	# Una suspensión dañada tuerce la rueda: el coche tira hacia ese lado al avanzar.
	steer_target += deg_to_rad(damage_model.steering_pull_deg(damage_steering_pull_deg)) * smoothstep(2.0, 12.0, speed_abs)
	var steering_response := steering_rate * 3.25
	var steering_angle := deg_to_rad(steering_angle_deg)
	steering_angle = move_toward(steering_angle, steer_target, steering_response * delta)
	steering_angle_deg = rad_to_deg(steering_angle)

	# Reverse is intentionally more stable and kinematic at low speed.
	# It also handles the launch from standstill after R is engaged.
	if current_gear == -1 and brake_input > 0.01 and longitudinal_speed <= 0.25:
		_step_reverse_dynamics(delta, steering_angle, surface_mu)
		return
	if longitudinal_speed < -0.15:
		_step_reverse_dynamics(delta, steering_angle, surface_mu)
		return

	var rear_distance := maxf(0.1, wheelbase - cg_to_front)
	var speed_for_slip := maxf(2.2, speed_abs)

	var front_slip := atan2(
		lateral_speed_body + cg_to_front * yaw_rate,
		speed_for_slip
	) - steering_angle
	var rear_slip := atan2(
		lateral_speed_body - rear_distance * yaw_rate,
		speed_for_slip
	)

	front_slip_angle_deg = rad_to_deg(front_slip)
	rear_slip_angle_deg = rad_to_deg(rear_slip)
	vehicle_slip_angle_deg = rad_to_deg(atan2(lateral_speed_body, maxf(1.0, speed_abs)))

	var static_front_load := vehicle_mass * GRAVITY_ACCEL * rear_distance / wheelbase
	var static_rear_load := vehicle_mass * GRAVITY_ACCEL * cg_to_front / wheelbase

	var transfer := vehicle_mass * longitudinal_accel * cg_height / wheelbase
	var front_normal := clampf(static_front_load - transfer, vehicle_mass * GRAVITY_ACCEL * 0.25, vehicle_mass * GRAVITY_ACCEL * 0.72)
	var rear_normal := vehicle_mass * GRAVITY_ACCEL - front_normal

	# La carga aerodinámica se reparte entre los ejes como el peso.
	var downforce := 0.5 * AIR_DENSITY * downforce_area * longitudinal_speed * longitudinal_speed
	var front_share := rear_distance / wheelbase
	var max_front_force := surface_mu * (front_normal + downforce * front_share) * front_grip_bias * damage_model.front_grip_factor()
	var max_rear_force := surface_mu * (rear_normal + downforce * (1.0 - front_share)) * damage_model.rear_grip_factor()
	# Agarre total equivalente para las ayudas que limitan el giro.
	var grip_mu := surface_mu * (1.0 + downforce / (vehicle_mass * GRAVITY_ACCEL))

	var raw_front_lateral := -front_cornering_stiffness * front_slip
	var raw_rear_lateral := -rear_cornering_stiffness * rear_slip

	var drive_force := _drivetrain_force(boost) * damage_factor
	var brake_force_total := _braking_force()
	var brake_front := brake_force_total * 0.64
	var brake_rear := brake_force_total * 0.36
	# Freno de mano: bloquea la trasera (frena y pierde agarre lateral) y desembraga.
	if handbrake_input > 0.01:
		drive_force *= 1.0 - handbrake_input
		if longitudinal_speed > 0.65:
			brake_rear += handbrake_input * handbrake_brake_force_n
		max_rear_force *= lerpf(1.0, handbrake_rear_grip, handbrake_input)

	var longitudinal_front := -signf(maxf(0.01, longitudinal_speed)) * brake_front
	var longitudinal_rear := drive_force - signf(maxf(0.01, longitudinal_speed)) * brake_rear

	# Friction circle: longitudinal demand consumes part of the available tire force.
	# RWD drive is limited below 100% utilization so power-oversteer is progressive,
	# rather than instantly deleting every bit of rear lateral grip.
	longitudinal_front = clampf(longitudinal_front, -max_front_force * 0.96, max_front_force * 0.96)
	if drive_force > 0.0 and brake_force_total <= 0.01 and handbrake_input <= 0.01:
		# El control de tracción solo actúa al girar: en recta el motor tiene toda su fuerza.
		var traction := 0.72 if drift_mode else lerpf(0.72, grip_traction_limit, clampf(absf(steering_input), 0.0, 1.0))
		longitudinal_rear = clampf(longitudinal_rear, 0.0, max_rear_force * traction)
	else:
		longitudinal_rear = clampf(longitudinal_rear, -max_rear_force * 0.96, max_rear_force * 0.96)

	var front_lat_limit := sqrt(maxf(0.0, max_front_force * max_front_force - longitudinal_front * longitudinal_front))
	var rear_lat_limit := sqrt(maxf(0.0, max_rear_force * max_rear_force - longitudinal_rear * longitudinal_rear))

	var front_lateral := 0.0
	var rear_lateral := 0.0
	if front_lat_limit > 1.0:
		front_lateral = -front_lat_limit * tanh(
			front_cornering_stiffness * front_slip / front_lat_limit
		)
	if rear_lat_limit > 1.0:
		rear_lateral = -rear_lat_limit * tanh(
			rear_cornering_stiffness * rear_slip / rear_lat_limit
		)

	# Gentle stability assist keeps sustained drifts controllable without cancelling them.
	if speed_abs > 9.0 and absf(vehicle_slip_angle_deg) > 5.0:
		# Con freno de mano la ayuda de estabilidad se aparta para dejar girar la trasera.
		var assist := clampf(assist_level, 0.0, 0.55) * (1.0 - 0.75 * handbrake_input)
		rear_lateral = clampf(
			rear_lateral - lateral_speed_body * vehicle_mass * assist,
			-rear_lat_limit,
			rear_lat_limit
		)

	var aero_drag := 0.5 * AIR_DENSITY * aero_drag_coefficient_area * longitudinal_speed * absf(longitudinal_speed) * damage_model.drag_factor()
	var rolling_force := rolling_resistance_coefficient * vehicle_mass * GRAVITY_ACCEL
	if speed_abs < 0.20:
		rolling_force *= clampf(speed_abs / 0.20, 0.0, 1.0)
	var rolling_drag_force := signf(longitudinal_speed) * rolling_force

	if is_offroad:
		rolling_drag_force += signf(longitudinal_speed) * offroad_drag * 95.0

	var force_x := longitudinal_rear + longitudinal_front - aero_drag - rolling_drag_force - front_lateral * sin(steering_angle)
	var force_y := rear_lateral + front_lateral * cos(steering_angle)

	var accel_x := force_x / vehicle_mass + lateral_speed_body * yaw_rate
	var accel_y := force_y / vehicle_mass - longitudinal_speed * yaw_rate
	var yaw_moment := cg_to_front * front_lateral * cos(steering_angle) - rear_distance * rear_lateral
	var yaw_accel := yaw_moment / maxf(100.0, yaw_inertia)

	# Mild electronic stability control. The requested bicycle-model yaw is
	# limited by the lateral acceleration the tires can physically generate.
	if speed_abs > 8.0:
		var kinematic_yaw := longitudinal_speed / maxf(0.5, wheelbase) * tan(steering_angle)
		var grip_yaw_limit := grip_mu * GRAVITY_ACCEL / maxf(5.0, speed_abs) * 0.94
		var desired_yaw_rate := clampf(kinematic_yaw, -grip_yaw_limit, grip_yaw_limit)
		var countersteering := (
			absf(steering_angle) > deg_to_rad(1.0)
			and absf(yaw_rate) > deg_to_rad(3.0)
			and signf(steering_angle) != signf(yaw_rate)
		)
		var esc_strength := assist_level * smoothstep(3.0, 16.0, absf(vehicle_slip_angle_deg)) * (1.0 - 0.75 * handbrake_input)
		if countersteering:
			esc_strength *= 1.42
		yaw_accel += (desired_yaw_rate - yaw_rate) * esc_strength * 5.5

		# When yaw exceeds what the current grip can sustain, individual-wheel
		# braking in a real ESC would create a correcting moment. This models that
		# moment without adding lateral tire force beyond the friction circle.
		var drift_yaw_limit := grip_yaw_limit * 1.34 + 0.08
		if absf(yaw_rate) > drift_yaw_limit:
			var bounded_yaw := clampf(yaw_rate, -drift_yaw_limit, drift_yaw_limit)
			var yaw_recovery := 6.2 if countersteering else 5.2
			yaw_accel += (bounded_yaw - yaw_rate) * yaw_recovery

	_previous_longitudinal_speed = longitudinal_speed
	longitudinal_speed += accel_x * delta
	lateral_speed_body += accel_y * delta
	yaw_rate += yaw_accel * delta

	# Final ESC envelope. It still allows a large drift angle, but prevents the
	# car from rotating faster than the available lateral grip can support.
	if speed_abs > 5.0:
		var planar_speed := maxf(
			5.0,
			sqrt(longitudinal_speed * longitudinal_speed + lateral_speed_body * lateral_speed_body)
		)
		var physical_yaw_cap := grip_mu * GRAVITY_ACCEL / planar_speed * 1.48 + 0.10
		physical_yaw_cap = minf(physical_yaw_cap, deg_to_rad(65.0))
		var capped_yaw := clampf(yaw_rate, -physical_yaw_cap, physical_yaw_cap)
		if yaw_cap_smoothing > 0.0:
			yaw_rate = lerpf(yaw_rate, capped_yaw, 1.0 - exp(-yaw_cap_smoothing * delta))
		else:
			yaw_rate = capped_yaw

		var max_lateral_speed := tan(deg_to_rad(max_controlled_slip_deg)) * maxf(5.0, absf(longitudinal_speed))
		# Con suavidad, el límite empieza antes y crece de forma progresiva en lugar de actuar como un muro.
		var soft_lateral_start := max_lateral_speed * (1.0 - clampf(slip_limit_softness, 0.0, 0.8))
		if absf(lateral_speed_body) > soft_lateral_start:
			var target_lateral := signf(lateral_speed_body) * soft_lateral_start
			var limit_weight := 1.0
			if slip_limit_softness > 0.0:
				limit_weight = smoothstep(soft_lateral_start, max_lateral_speed, absf(lateral_speed_body))
			var countersteer_recovery := (
				absf(steering_angle) > deg_to_rad(1.0)
				and absf(yaw_rate) > deg_to_rad(3.0)
				and signf(steering_angle) != signf(yaw_rate)
			)
			var recovery_strength := spin_recovery_strength * (1.30 if countersteer_recovery else 1.0)
			lateral_speed_body = lerpf(
				lateral_speed_body,
				target_lateral,
				1.0 - exp(-recovery_strength * limit_weight * delta)
			)

		_apply_drift_assist(delta)

	# Aerodynamic / chassis yaw damping grows with speed.
	var physical_slip_damping := smoothstep(4.0, 20.0, absf(vehicle_slip_angle_deg))
	var yaw_damping := 0.48 + speed_abs * 0.014 + physical_slip_damping * 0.30
	yaw_rate = move_toward(yaw_rate, 0.0, yaw_damping * delta)

	if throttle_input <= 0.01 and brake_input <= 0.01 and speed_abs < 1.1:
		longitudinal_speed = move_toward(longitudinal_speed, 0.0, 1.4 * delta)
		lateral_speed_body = move_toward(lateral_speed_body, 0.0, 2.8 * delta)
		yaw_rate = move_toward(yaw_rate, 0.0, 1.2 * delta)

	longitudinal_speed = clampf(longitudinal_speed, -reverse_speed, top_speed * (1.08 if boost else 1.0))
	# Motor roto o sobrecalentado: el coche no pasa de una velocidad menor (sin frenazo en seco).
	var damaged_top_speed := top_speed * (1.08 if boost else 1.0) * damage_model.top_speed_factor()
	if longitudinal_speed > damaged_top_speed:
		longitudinal_speed = move_toward(longitudinal_speed, damaged_top_speed, 3.0 * delta)
	lateral_speed_body = clampf(lateral_speed_body, -18.0, 18.0)
	yaw_rate = clampf(yaw_rate, -2.8, 2.8)

	longitudinal_accel = accel_x
	lateral_accel = accel_y
	longitudinal_accel_g = accel_x / GRAVITY_ACCEL
	lateral_accel_g = accel_y / GRAVITY_ACCEL
	vehicle_slip_angle_deg = rad_to_deg(
		atan2(lateral_speed_body, maxf(1.0, absf(longitudinal_speed)))
	)

	front_tire_saturation = absf(raw_front_lateral) / maxf(1.0, max_front_force)
	rear_tire_saturation = absf(raw_rear_lateral) / maxf(1.0, max_rear_force)

	var slip_angle_rad := absf(atan2(lateral_speed_body, maxf(1.0, absf(longitudinal_speed))))
	var slip_component := smoothstep(0.060, 0.30, slip_angle_rad)
	var rear_breakaway := smoothstep(0.90, 1.45, rear_tire_saturation)
	var speed_component := smoothstep(7.0, 19.0, speed_abs)
	drift_intensity = clampf(maxf(slip_component, rear_breakaway * 0.68) * speed_component, 0.0, 1.0)
	slip_amount = clampf(absf(vehicle_slip_angle_deg) / 28.0, 0.0, 1.0)

func _step_reverse_dynamics(delta: float, steering_angle: float, surface_mu: float) -> void:
	var fuel_factor := 1.0 if fuel_liters > 0.01 else 0.0
	var reverse_throttle := brake_input if current_gear == -1 and handbrake_input < 0.05 else 0.0

	var reverse_drive := max_engine_torque_nm * reverse_ratio * final_drive * driveline_efficiency / wheel_radius
	reverse_drive *= reverse_throttle * fuel_factor * (acceleration / 25.0)
	if is_shifting:
		reverse_drive *= _shift_torque_factor()

	var braking := 0.0
	if throttle_input > 0.01:
		braking = throttle_input * _max_brake_force_newtons()
	# El freno de mano también frena cuando el coche va hacia atrás.
	if handbrake_input > 0.01:
		braking = maxf(braking, handbrake_input * handbrake_brake_force_n)

	var rolling := rolling_resistance_coefficient * vehicle_mass * GRAVITY_ACCEL
	var net_force := -reverse_drive + braking + rolling
	var accel_x := net_force / vehicle_mass
	longitudinal_speed += accel_x * delta
	longitudinal_speed = clampf(longitudinal_speed, -reverse_speed, 0.0)

	var target_yaw := -longitudinal_speed / maxf(0.5, wheelbase) * tan(steering_angle)
	yaw_rate = lerpf(yaw_rate, target_yaw, 1.0 - exp(-5.5 * surface_mu * delta))
	lateral_speed_body = move_toward(lateral_speed_body, 0.0, 8.0 * surface_mu * delta)

	longitudinal_accel = accel_x
	lateral_accel = 0.0
	longitudinal_accel_g = accel_x / GRAVITY_ACCEL
	lateral_accel_g = 0.0
	drift_intensity = 0.0
	slip_amount = 0.0
	front_slip_angle_deg = 0.0
	rear_slip_angle_deg = 0.0
	vehicle_slip_angle_deg = 0.0

## Mantiene un derrape ya iniciado cerca del ángulo que pide el volante, de forma progresiva.
## Solo actúa con gas: al soltar el acelerador el coche sale del derrape con la física normal.
func _apply_drift_assist(delta: float) -> void:
	if not drift_mode or drift_assist_strength <= 0.0 or (throttle_input < 0.25 and handbrake_input < 0.3):
		return
	var forward_speed := absf(longitudinal_speed)
	if longitudinal_speed < drift_min_speed_mps:
		return
	var slip_deg := absf(rad_to_deg(atan2(lateral_speed_body, maxf(1.0, forward_speed))))
	if slip_deg < drift_entry_slip_deg or absf(yaw_rate) < deg_to_rad(2.0):
		return
	# +1 = volante hacia la curva, -1 = contravolante a fondo.
	var steer_into := clampf(steering_input * signf(yaw_rate), -1.0, 1.0)
	var target_deg := lerpf(drift_min_slip_deg, drift_max_slip_deg, (steer_into + 1.0) * 0.5)
	# Derrape de gas: pisar a fondo abre el ángulo y levantar lo cierra (0,6 = neutro).
	target_deg = clampf(target_deg + (throttle_input - 0.6) / 0.4 * drift_throttle_angle_deg,
		drift_min_slip_deg * 0.5, max_controlled_slip_deg)
	var target_lateral := signf(lateral_speed_body) * tan(deg_to_rad(target_deg)) * forward_speed
	var weight := maxf(smoothstep(0.25, 0.75, throttle_input), handbrake_input) \
		* smoothstep(drift_entry_slip_deg, drift_entry_slip_deg + 6.0, slip_deg)
	lateral_speed_body = lerpf(lateral_speed_body, target_lateral, 1.0 - exp(-drift_assist_strength * weight * delta))
	# Un derrape bien llevado apenas pierde velocidad (sin freno ni freno de mano).
	if drift_speed_retention > 0.0 and brake_input < 0.05 and longitudinal_speed < _previous_longitudinal_speed:
		longitudinal_speed = lerpf(longitudinal_speed, _previous_longitudinal_speed,
			drift_speed_retention * weight * (1.0 - handbrake_input))

## Entra en modo derrape con el freno de mano o si el coche se cruza mucho; sale cuando lleva
## 0,35 s casi recto sin freno de mano.
func _update_drift_mode(delta: float, speed_abs: float) -> void:
	var slip := absf(vehicle_slip_angle_deg)
	if speed_abs > drift_min_speed_mps and (handbrake_input > 0.5 or slip > drift_mode_entry_slip_deg):
		drift_mode = true
	if drift_mode and slip < 5.0 and handbrake_input < 0.1:
		_drift_exit_timer += delta
		if _drift_exit_timer > 0.35 or speed_abs < drift_min_speed_mps * 0.5:
			drift_mode = false
			_drift_exit_timer = 0.0
	else:
		_drift_exit_timer = 0.0

## Superficie bajo el coche. Solo RallyRoute la define; se consulta unas 7 veces por segundo.
func _update_surface_type(delta: float) -> void:
	_surface_timer -= delta
	if _surface_timer > 0.0:
		return
	_surface_timer = 0.15
	var route := track as RallyRoute
	if route == null or route.data == null:
		surface_type = "asphalt"
		return
	_route_distance_hint = route.distance_at(global_position, _route_distance_hint)
	surface_type = str(route.data.sample_at(_route_distance_hint).get("surface", "asphalt"))

func _surface_grip_factor() -> float:
	match surface_type:
		"cobblestone":
			return surface_grip_cobblestone
		"gravel":
			return surface_grip_gravel
	return 1.0

func _drivetrain_force(boost: bool) -> float:
	if current_gear <= 0 or is_shifting and not _shift_committed:
		return 0.0
	if fuel_liters <= 0.01:
		return 0.0

	var ratio := _gear_ratio(current_gear)
	if ratio <= 0.0:
		return 0.0

	var torque := _engine_torque_nm(engine_rpm)
	torque *= throttle_input
	torque *= acceleration / 25.0
	torque *= _shift_torque_factor()

	if boost and longitudinal_speed > 4.0:
		torque *= 1.0 + clampf(turbo_force / 100.0, 0.0, 0.25)

	return torque * ratio * final_drive * driveline_efficiency / maxf(0.05, wheel_radius)

func _engine_torque_nm(rpm: float) -> float:
	var normalized := clampf((rpm - idle_rpm) / maxf(1.0, redline_rpm - idle_rpm), 0.0, 1.0)
	# Broad naturally-aspirated style curve: builds through midrange, softens near redline.
	var curve := 0.64 + 0.42 * sin(pow(normalized, 0.82) * PI * 0.92)
	curve -= smoothstep(0.88, 1.0, normalized) * 0.18
	return max_engine_torque_nm * clampf(curve, 0.48, 1.02)

func _braking_force() -> float:
	if brake_input <= 0.01:
		return 0.0
	if longitudinal_speed <= 0.65:
		return 0.0
	return brake_input * _max_brake_force_newtons()

func _max_brake_force_newtons() -> float:
	return 14500.0 * clampf(brake_force / 38.0, 0.45, 1.65)

func _update_transmission(delta: float, allow_reverse: bool) -> void:
	_shift_kick = move_toward(_shift_kick, 0.0, delta * 5.0)
	_shift_lockout_timer = maxf(0.0, _shift_lockout_timer - delta)

	if is_shifting:
		_shift_timer = maxf(0.0, _shift_timer - delta)

		var shift_target_rpm := _rpm_for_speed(longitudinal_speed, pending_gear)
		var is_downshift := pending_gear > 0 and _shift_from_gear > pending_gear
		if is_downshift:
			var blip_shape := sin(clampf(1.0 - _shift_timer / maxf(0.001, _shift_total_time), 0.0, 1.0) * PI)
			shift_target_rpm += downshift_blip_rpm * blip_shape

		var shift_rpm_response := 14.0 if is_downshift else 9.0
		engine_rpm = lerpf(
			engine_rpm,
			clampf(shift_target_rpm, idle_rpm, redline_rpm + 150.0),
			1.0 - exp(-shift_rpm_response * delta)
		)

		var commit_at := _shift_total_time * 0.48
		if not _shift_committed and _shift_timer <= commit_at:
			current_gear = pending_gear
			_shift_committed = true

		if _shift_timer <= 0.0:
			is_shifting = false
			_shift_committed = true
			_shift_lockout_timer = shift_lockout_time
		return

	_update_engine_rpm(delta)

	if allow_reverse and brake_input > 0.08 and absf(longitudinal_speed) < 0.45:
		_stationary_reverse_hold += delta
	else:
		_stationary_reverse_hold = 0.0

	if allow_reverse and _stationary_reverse_hold >= 0.10 and current_gear != -1 and not is_shifting:
		_begin_shift(-1)
		return

	if throttle_input > 0.08 and longitudinal_speed >= -0.45 and current_gear <= 0 and not is_shifting:
		_begin_shift(1)
		return

	if current_gear <= 0 or is_shifting:
		return
	if _shift_lockout_timer > 0.0:
		return

	var throttle_shift_target := lerpf(upshift_rpm_light_throttle, upshift_rpm_full_throttle, throttle_input)
	if engine_rpm >= throttle_shift_target and current_gear < gear_ratios.size():
		_begin_shift(current_gear + 1)
		return

	if current_gear > 1 and engine_rpm <= downshift_rpm:
		var lower_rpm := _rpm_for_speed(longitudinal_speed, current_gear - 1)
		if lower_rpm < redline_rpm * 0.91:
			_begin_shift(current_gear - 1)

func _begin_shift(new_gear: int) -> void:
	if is_shifting or new_gear == current_gear:
		return
	_shift_from_gear = current_gear
	pending_gear = clampi(new_gear, -1, gear_ratios.size())

	if current_gear > 0 and pending_gear > current_gear:
		var index := clampi(current_gear - 1, 0, upshift_times.size() - 1)
		_shift_total_time = upshift_times[index] if not upshift_times.is_empty() else 0.20
	else:
		_shift_total_time = downshift_time

	if pending_gear == -1 or current_gear == -1:
		_shift_total_time = maxf(_shift_total_time, 0.22)
	# Caja de cambios dañada: cada cambio tarda más (hasta 3,5 veces con la caja rota).
	_shift_total_time *= damage_model.shift_time_factor()

	_shift_timer = _shift_total_time
	_shift_committed = false
	is_shifting = true
	_shift_kick = 1.0

func _shift_torque_factor() -> float:
	if not is_shifting:
		return 1.0
	if _shift_total_time <= 0.001:
		return 1.0
	var progress := 1.0 - _shift_timer / _shift_total_time
	if progress < 0.42:
		return lerpf(1.0, 0.06, progress / 0.42)
	if progress < 0.68:
		return 0.06
	return lerpf(0.06, 1.0, (progress - 0.68) / 0.32)

func _update_engine_rpm(delta: float) -> void:
	var target := _rpm_for_speed(longitudinal_speed, current_gear)
	if absf(longitudinal_speed) < 1.0 and throttle_input > 0.02 and current_gear > 0:
		target = maxf(target, idle_rpm + throttle_input * 1200.0)

	var response := 13.0 if not is_shifting else 8.0
	engine_rpm = lerpf(engine_rpm, target, 1.0 - exp(-response * delta))
	engine_rpm = clampf(engine_rpm, idle_rpm, redline_rpm + 150.0)

func _rpm_for_speed(speed_mps: float, gear: int) -> float:
	if gear == 0:
		return idle_rpm
	var ratio := _gear_ratio(gear)
	if ratio <= 0.0:
		return idle_rpm
	var wheel_rpm := absf(speed_mps) / maxf(0.05, TAU * wheel_radius) * 60.0
	return maxf(idle_rpm, wheel_rpm * ratio * final_drive)

func _gear_ratio(gear: int) -> float:
	if gear == -1:
		return reverse_ratio
	if gear <= 0 or gear > gear_ratios.size():
		return 0.0
	return gear_ratios[gear - 1]

func gear_display() -> String:
	if current_gear < 0:
		return "R"
	if current_gear == 0:
		return "N"
	return str(current_gear)

func reset_transmission() -> void:
	current_gear = 1
	pending_gear = 1
	engine_rpm = idle_rpm
	is_shifting = false
	_shift_timer = 0.0
	_shift_total_time = 0.0
	_shift_lockout_timer = 0.0
	_shift_from_gear = 1
	_shift_committed = true
	_shift_kick = 0.0
	_stationary_reverse_hold = 0.0

func reset_dynamics() -> void:
	velocity = Vector3.ZERO
	longitudinal_speed = 0.0
	lateral_speed_body = 0.0
	yaw_rate = 0.0
	longitudinal_accel = 0.0
	lateral_accel = 0.0
	longitudinal_accel_g = 0.0
	lateral_accel_g = 0.0
	speed_kmh = 0.0
	signed_speed_kmh = 0.0
	slip_amount = 0.0
	drift_intensity = 0.0
	vehicle_slip_angle_deg = 0.0
	front_slip_angle_deg = 0.0
	rear_slip_angle_deg = 0.0
	front_tire_saturation = 0.0
	rear_tire_saturation = 0.0
	last_impact_speed_mps = 0.0
	last_impact_impulse_ns = 0.0
	impact_count = 0
	throttle_input = 0.0
	brake_input = 0.0
	handbrake_input = 0.0
	drift_mode = false
	_drift_exit_timer = 0.0
	steering_input = 0.0
	steering_angle_deg = 0.0
	_steering_reversal_target = 0.0
	_autopilot_stuck_time = 0.0
	_resolved_vehicle_collision_frames.clear()
	_contact_event_frames.clear()
	reset_transmission()
	publish_state()
	# Tras colocar el coche en otro sitio, que no se dibuje deslizándose desde el anterior.
	if is_inside_tree():
		reset_physics_interpolation()

func _apply_world_motion(delta: float) -> void:
	var forward := -global_transform.basis.z.normalized()
	var right := global_transform.basis.x.normalized()

	rotate_y(-yaw_rate * delta)
	forward = -global_transform.basis.z.normalized()
	right = global_transform.basis.x.normalized()

	velocity = forward * longitudinal_speed + right * lateral_speed_body
	velocity.y = 0.0
	_pre_move_velocity = velocity
	move_and_slide()
	_apply_collision_response()

	# Recover body-frame state after collision response.
	forward = -global_transform.basis.z.normalized()
	right = global_transform.basis.x.normalized()
	longitudinal_speed = velocity.dot(forward)
	lateral_speed_body = velocity.dot(right)

	signed_speed_kmh = longitudinal_speed * 3.6
	speed_kmh = absf(signed_speed_kmh)

func _update_surface_height() -> void:
	var surface_height := TerrainProfile.height_at(global_position.x, global_position.z)
	if track != null and track.contains_surface_corridor(global_position, 0.6):
		surface_height = track.get_drivable_surface_height(global_position)
	global_position.y = surface_height + ride_height
	rotation.x = 0.0
	rotation.z = 0.0

func _update_race_state(delta: float, pit_requested: bool, boost: bool) -> void:
	_update_resources(delta, throttle_input, boost)
	_update_pit_service(delta, pit_requested)

func _update_resources(delta: float, throttle: float, boost: bool) -> void:
	if fuel_liters > 0.0 and throttle > 0.01:
		var rpm_load := clampf(engine_rpm / maxf(1.0, redline_rpm), 0.2, 1.1)
		var burn := fuel_burn_per_second * throttle * lerpf(0.75, 1.35, rpm_load)
		burn *= 1.35 if boost else 1.0
		fuel_liters = maxf(0.0, fuel_liters - burn * delta)

	damage_model.update_heat(throttle_input, delta)
	damage = damage_model.total()

	if speed_kmh > 8.0:
		var wear_load := 0.10 + drift_intensity * 4.0 + (1.8 if is_offroad else 0.0)
		tire_health = maxf(
			0.0,
			tire_health - tire_wear_rate * wear_load * delta * maxf(0.35, speed_kmh / 80.0)
		)

func _update_pit_service(delta: float, pit_requested: bool) -> void:
	pit_servicing = in_pit_lane and pit_requested and speed_kmh < 12.0
	if not pit_servicing:
		return
	fuel_liters = minf(fuel_capacity_liters, fuel_liters + fuel_capacity_liters * pit_service_rate * delta)
	tire_health = minf(1.0, tire_health + pit_service_rate * delta)
	damage_model.repair(pit_service_rate * 0.45, delta)
	damage = damage_model.total()

func _apply_collision_response() -> void:
	var count := get_slide_collision_count()
	if count <= 0:
		return

	for i in range(count):
		var collision := get_slide_collision(i)
		if collision == null:
			continue

		var normal: Vector3 = collision.get_normal()
		normal.y = 0.0
		if normal.length_squared() < 0.0001:
			continue
		normal = normal.normalized()

		var contact: Vector3 = collision.get_position()
		var collider := collision.get_collider()
		var collider_id := collision.get_collider_id()

		if collider is ArcadeCarController3D:
			_resolve_vehicle_impact(collider as ArcadeCarController3D, normal, contact)
		elif collider is RigidBody3D:
			_resolve_rigidbody_impact(collider as RigidBody3D, normal, contact, collider_id)
		else:
			_resolve_static_impact(normal, contact, collider_id)

func _world_planar_velocity() -> Vector3:
	var forward := -global_transform.basis.z.normalized()
	var right := global_transform.basis.x.normalized()
	var result := forward * longitudinal_speed + right * lateral_speed_body
	result.y = 0.0
	return result

func _set_world_planar_velocity(world_velocity: Vector3) -> void:
	var planar := world_velocity
	planar.y = 0.0
	velocity = planar

	var forward := -global_transform.basis.z.normalized()
	var right := global_transform.basis.x.normalized()
	longitudinal_speed = planar.dot(forward)
	lateral_speed_body = planar.dot(right)
	signed_speed_kmh = longitudinal_speed * 3.6
	speed_kmh = absf(signed_speed_kmh)

func _resolve_vehicle_impact(
	other: ArcadeCarController3D,
	normal: Vector3,
	contact: Vector3
) -> void:
	if other == null or not is_instance_valid(other):
		return

	var physics_frame := Engine.get_physics_frames()
	var other_id := other.get_instance_id()
	if int(_resolved_vehicle_collision_frames.get(other_id, -1)) == physics_frame:
		return

	_resolved_vehicle_collision_frames[other_id] = physics_frame
	other._resolved_vehicle_collision_frames[get_instance_id()] = physics_frame

	var separation := global_position - other.global_position
	separation.y = 0.0
	if separation.length_squared() > 0.0001 and separation.dot(normal) < 0.0:
		normal = -normal

	var velocity_a := _pre_move_velocity
	velocity_a.y = 0.0
	var velocity_b := other._world_planar_velocity()
	var relative_velocity := velocity_a - velocity_b
	var relative_normal_speed := relative_velocity.dot(normal)

	if relative_normal_speed >= -0.05:
		return

	var inv_mass_a := 1.0 / maxf(1.0, vehicle_mass)
	var inv_mass_b := 1.0 / maxf(1.0, other.vehicle_mass)
	var inv_mass_sum := inv_mass_a + inv_mass_b

	var previous_contact_frame := int(_contact_event_frames.get(other_id, -100000))
	var is_new_impact := physics_frame - previous_contact_frame > 10
	_contact_event_frames[other_id] = physics_frame
	other._contact_event_frames[get_instance_id()] = physics_frame

	var restitution := clampf(
		(car_restitution + other.car_restitution) * 0.5,
		0.0,
		0.42
	)
	# Tras el golpe, si siguen tocándose, se separan a una velocidad mínima en lugar de
	# quedarse pegados y arrastrándose el uno al otro.
	var separating_speed := -restitution * relative_normal_speed
	var friction := minf(collision_friction, other.collision_friction)
	if not is_new_impact:
		separating_speed = maxf(
			-restitution * 0.12 * relative_normal_speed,
			(contact_separation_speed + other.contact_separation_speed) * 0.5
		)
		friction *= 0.5
	var normal_impulse_magnitude := (
		(separating_speed - relative_normal_speed) / maxf(0.000001, inv_mass_sum)
	)
	var normal_impulse := normal * normal_impulse_magnitude

	var tangent_velocity := relative_velocity - normal * relative_normal_speed
	var tangent_impulse := Vector3.ZERO
	if tangent_velocity.length_squared() > 0.0001:
		var tangent := tangent_velocity.normalized()
		var tangent_impulse_magnitude := (
			-relative_velocity.dot(tangent) / maxf(0.000001, inv_mass_sum)
		)
		var friction_limit := normal_impulse_magnitude * friction
		tangent_impulse_magnitude = clampf(
			tangent_impulse_magnitude,
			-friction_limit,
			friction_limit
		)
		tangent_impulse = tangent * tangent_impulse_magnitude

	var impulse := normal_impulse + tangent_impulse
	var new_velocity_a := velocity_a + impulse * inv_mass_a
	var new_velocity_b := velocity_b - impulse * inv_mass_b

	_set_world_planar_velocity(new_velocity_a)
	other._set_world_planar_velocity(new_velocity_b)
	_pre_move_velocity = new_velocity_a
	other._pre_move_velocity = new_velocity_b

	var lever_a := _contact_lever(contact, normal, other)
	var lever_b := other._contact_lever(contact, -normal, self)
	_apply_contact_yaw_impulse(lever_a, impulse)
	other._apply_contact_yaw_impulse(lever_b, -impulse)

	var closing_speed := absf(relative_normal_speed)
	if is_new_impact and closing_speed > 1.0:
		_register_impact(closing_speed, impulse.length(), lever_a)
		other._register_impact(closing_speed, impulse.length(), lever_b)
	elif not is_new_impact:
		var rub := tangent_velocity.length()
		_register_scrape(lever_a, rub)
		other._register_scrape(lever_b, rub)

func _resolve_rigidbody_impact(
	other: RigidBody3D,
	normal: Vector3,
	contact: Vector3,
	collider_id: int
) -> void:
	if other == null or not is_instance_valid(other):
		return

	var velocity_a := _pre_move_velocity
	velocity_a.y = 0.0
	var velocity_b := other.linear_velocity
	velocity_b.y = 0.0

	var relative_velocity := velocity_a - velocity_b
	var relative_normal_speed := relative_velocity.dot(normal)
	if relative_normal_speed >= -0.05:
		return

	var physics_frame := Engine.get_physics_frames()
	var previous_contact_frame := int(_contact_event_frames.get(collider_id, -100000))
	var is_new_impact := physics_frame - previous_contact_frame > 10
	_contact_event_frames[collider_id] = physics_frame

	var inv_mass_a := 1.0 / maxf(1.0, vehicle_mass)
	var inv_mass_b := 1.0 / maxf(0.01, other.mass)
	var inv_mass_sum := inv_mass_a + inv_mass_b
	var restitution := clampf(car_restitution, 0.0, 0.36)
	if not is_new_impact:
		restitution *= 0.12

	var normal_impulse_magnitude := (
		-(1.0 + restitution) * relative_normal_speed / maxf(0.000001, inv_mass_sum)
	)
	var normal_impulse := normal * normal_impulse_magnitude

	var tangent_velocity := relative_velocity - normal * relative_normal_speed
	var tangent_impulse := Vector3.ZERO
	if tangent_velocity.length_squared() > 0.0001:
		var tangent := tangent_velocity.normalized()
		var tangent_impulse_magnitude := (
			-relative_velocity.dot(tangent) / maxf(0.000001, inv_mass_sum)
		)
		var friction_limit := normal_impulse_magnitude * collision_friction
		tangent_impulse_magnitude = clampf(
			tangent_impulse_magnitude,
			-friction_limit,
			friction_limit
		)
		tangent_impulse = tangent * tangent_impulse_magnitude

	var impulse := normal_impulse + tangent_impulse
	var new_velocity_a := velocity_a + impulse * inv_mass_a
	_set_world_planar_velocity(new_velocity_a)
	_pre_move_velocity = new_velocity_a

	var local_contact := contact - other.global_position
	other.apply_impulse(-impulse, local_contact)
	var lever := _contact_lever(contact, normal, null)
	_apply_contact_yaw_impulse(lever, impulse)
	if is_new_impact and absf(relative_normal_speed) > 1.0:
		_register_impact(absf(relative_normal_speed), impulse.length(), lever)

func _resolve_static_impact(
	normal: Vector3,
	contact: Vector3,
	collider_id: int
) -> void:
	var incoming_velocity := _pre_move_velocity
	incoming_velocity.y = 0.0
	var normal_speed := incoming_velocity.dot(normal)

	if normal_speed >= -0.05:
		return

	var physics_frame := Engine.get_physics_frames()
	var previous_contact_frame := int(_contact_event_frames.get(collider_id, -100000))
	var is_new_impact := physics_frame - previous_contact_frame > 10
	_contact_event_frames[collider_id] = physics_frame

	var restitution := static_restitution if is_new_impact else static_restitution * 0.08
	var mass := maxf(1.0, vehicle_mass)
	# Rozando el muro, el coche se aparta despacio en lugar de quedarse pegado a él.
	var leaving_speed := -restitution * normal_speed
	if not is_new_impact:
		leaving_speed = maxf(leaving_speed, contact_separation_speed * 0.5)
	var normal_impulse_magnitude := (leaving_speed - normal_speed) * mass
	var normal_impulse := normal * normal_impulse_magnitude

	var tangent_velocity := incoming_velocity - normal * normal_speed
	var tangent_impulse := Vector3.ZERO
	if tangent_velocity.length_squared() > 0.0001:
		var tangent := tangent_velocity.normalized()
		var tangent_impulse_magnitude := -incoming_velocity.dot(tangent) * mass
		var friction_limit := normal_impulse_magnitude * collision_friction
		tangent_impulse_magnitude = clampf(
			tangent_impulse_magnitude,
			-friction_limit,
			friction_limit
		)
		tangent_impulse = tangent * tangent_impulse_magnitude

	var impulse := normal_impulse + tangent_impulse
	var outgoing_velocity := incoming_velocity + impulse / mass
	_set_world_planar_velocity(outgoing_velocity)
	_pre_move_velocity = outgoing_velocity
	var lever := _contact_lever(contact, normal, null)
	_apply_contact_yaw_impulse(lever, impulse)
	if is_new_impact and absf(normal_speed) > 1.0:
		_register_impact(absf(normal_speed), impulse.length(), lever)
	elif not is_new_impact:
		_register_scrape(lever, tangent_velocity.length())

const BODY_HALF_WIDTH := 0.775
const BODY_HALF_LENGTH := 1.5

## Brazo (desde el centro del coche) en el que actúa un golpe. Si el golpe llega de frente a
## una cara de la carrocería, se toca toda la cara y no la esquina que devuelve la física:
## se usa el centro de la zona en contacto (con la esquina, un golpe recto hacía girar el coche).
func _contact_lever(contact: Vector3, normal: Vector3, other: Node3D) -> Vector3:
	var lever := contact - global_position
	lever.y = 0.0
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var flat_normal := Vector3(normal.x, 0.0, normal.z).normalized()
	var face := maxf(absf(flat_normal.dot(forward)), absf(flat_normal.dot(right)))
	# Solo golpes casi rectos (menos de unos 8 grados); en diagonal manda la esquina.
	var face_weight := smoothstep(0.985, 0.998, face)
	if face_weight <= 0.0:
		return lever

	var tangent := Vector3(-flat_normal.z, 0.0, flat_normal.x)
	var half_t := absf(tangent.dot(right)) * BODY_HALF_WIDTH + absf(tangent.dot(forward)) * BODY_HALF_LENGTH
	var center_t := 0.0
	if other != null:
		var offset := (other.global_position - global_position).dot(tangent)
		var other_right := other.global_transform.basis.x.normalized()
		var other_forward := -other.global_transform.basis.z.normalized()
		var other_half := absf(tangent.dot(other_right)) * BODY_HALF_WIDTH + absf(tangent.dot(other_forward)) * BODY_HALF_LENGTH
		var low := maxf(-half_t, offset - other_half)
		var high := minf(half_t, offset + other_half)
		if high > low:
			center_t = (low + high) * 0.5
	var face_lever := tangent * center_t + flat_normal * lever.dot(flat_normal)
	return lever.lerp(face_lever, face_weight)

## Punto del golpe en el coche: x de -1 (izquierda) a 1 y z de -1 (detrás) a 1 (delante).
func _local_hit_point(lever: Vector3) -> Vector2:
	var forward := -global_transform.basis.z.normalized()
	var right := global_transform.basis.x.normalized()
	return Vector2(lever.dot(right) / BODY_HALF_WIDTH, lever.dot(forward) / BODY_HALF_LENGTH)

func _apply_contact_yaw_impulse(lever: Vector3, impulse: Vector3) -> void:
	var planar_impulse := impulse
	planar_impulse.y = 0.0

	var torque_impulse_y := (
		lever.z * planar_impulse.x
		- lever.x * planar_impulse.z
	)
	yaw_rate += (
		-torque_impulse_y
		/ maxf(100.0, yaw_inertia)
		* collision_yaw_transfer
	)
	yaw_rate = clampf(yaw_rate, -1.8, 1.8)

func _register_impact(impact_speed: float, impulse_ns: float, lever := Vector3.ZERO) -> void:
	last_impact_speed_mps = impact_speed
	last_impact_impulse_ns = impulse_ns
	impact_count += 1

	if impact_speed > impact_damage_threshold_mps:
		var excess_speed := impact_speed - impact_damage_threshold_mps
		# Un muro o un coche pesado frenan del todo (cerca de 1,1); un coche igual, la mitad.
		var hardness := clampf(impulse_ns / maxf(1.0, vehicle_mass * impact_speed), 0.3, 1.3)
		damage_model.apply_hit(_local_hit_point(lever), excess_speed * impact_damage_scale * hardness)
		damage = damage_model.total()

	state.impact_registered.emit(impact_speed, impulse_ns)

## Roce sostenido a rub_speed m/s: daña la chapa de ese lado poco a poco.
func _register_scrape(lever: Vector3, rub_speed: float) -> void:
	if rub_speed < 3.0 or scrape_damage_rate <= 0.0:
		return
	var step := get_physics_process_delta_time()
	damage_model.apply_scrape(_local_hit_point(lever), scrape_damage_rate * step * clampf(rub_speed / 15.0, 0.0, 1.5))
	damage = damage_model.total()

func _build_collision() -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.55, 0.72, 3.0)
	collision.shape = shape
	collision.position.y = 0.36
	add_child(collision)

func _autopilot_controls() -> Dictionary:
	if track == null or track.get_length() <= 0.0:
		return {"throttle": 0.0, "brake": 1.0, "steer": 0.0, "boost": false}

	var length := track.get_length()
	var ratio := track.get_progress_ratio(global_position)
	var speed_ratio := clampf(speed_kmh / maxf(1.0, top_speed * 3.6), 0.0, 1.0)
	var near_distance := lerpf(10.0, 22.0, speed_ratio)
	var far_distance := lerpf(30.0, 58.0, speed_ratio)

	var target := track.get_world_transform_at_ratio(ratio + near_distance / length)
	var local_target := to_local(target.origin)
	var steer := clampf(
		local_target.x / maxf(2.2, absf(local_target.z) * 0.82),
		-1.0,
		1.0
	)

	var current_track := track.get_world_transform_at_ratio(ratio)
	var far_target := track.get_world_transform_at_ratio(ratio + far_distance / length)
	var current_forward := -current_track.basis.z.normalized()
	var far_forward := -far_target.basis.z.normalized()
	var heading_change := acos(clampf(current_forward.dot(far_forward), -1.0, 1.0))
	var turn_severity := clampf(heading_change / deg_to_rad(78.0), 0.0, 1.0)

	var desired_speed := lerpf(autopilot_target_speed, 7.5, pow(turn_severity, 0.72))
	if drift_intensity > 0.20 or absf(vehicle_slip_angle_deg) > 10.0:
		desired_speed *= 0.82
	if is_offroad:
		desired_speed = minf(desired_speed, 8.0)

	var current_speed := speed_kmh / 3.6
	var throttle := 1.0 if current_speed < desired_speed - 0.55 else 0.0
	var brake := 1.0 if current_speed > desired_speed + 0.45 else 0.0

	if absf(vehicle_slip_angle_deg) > 14.0:
		throttle = 0.0
	if brake > 0.0:
		throttle = 0.0

	return {
		"throttle": throttle,
		"brake": brake,
		"steer": steer,
		"boost": false
	}

## Devuelve el coche al centro de la pista, mirando hacia delante y parado, back_distance_m
## por detrás del punto de la pista más cercano. Sin argumento usa respawn_back_distance_m.
## No retrocede más allá de la salida (ni cruza la línea de meta hacia atrás en un circuito).
## Conserva el daño, el combustible y los neumáticos. Devuelve false si no hay pista.
func respawn_on_track(back_distance_m: float = -1.0) -> bool:
	if track == null or track.get_length() <= 0.0:
		return false
	if back_distance_m < 0.0:
		back_distance_m = respawn_back_distance_m
	var ratio := track.get_progress_ratio(global_position)
	var target_ratio := maxf(0.0, ratio - back_distance_m / track.get_length())
	var spawn := track.get_world_transform_at_ratio(target_ratio)
	spawn.origin += spawn.basis.y.normalized() * ride_height
	global_transform = spawn
	reset_dynamics()
	is_offroad = false
	_autopilot_stuck_time = 0.0
	respawn_count += 1
	publish_state()
	return true

func _update_autopilot_recovery(delta: float) -> bool:
	if track == null:
		return false

	var stuck := speed_kmh < 7.0 and throttle_input > 0.6
	if stuck or damage > 0.62:
		_autopilot_stuck_time += delta
	else:
		_autopilot_stuck_time = maxf(0.0, _autopilot_stuck_time - delta * 1.5)

	if _autopilot_stuck_time < 1.2:
		return false

	var ratio := track.get_progress_ratio(global_position)
	var recovery := track.get_world_transform_at_ratio(ratio + 0.012)
	recovery.origin += recovery.basis.y.normalized() * ride_height
	global_transform = recovery

	reset_dynamics()
	is_offroad = false
	damage = 0.0

	_autopilot_stuck_time = 0.0
	autopilot_recoveries += 1
	return true

func telemetry() -> Dictionary:
	return {
		"speed_kmh": snappedf(speed_kmh, 0.1),
		"signed_speed_kmh": snappedf(signed_speed_kmh, 0.1),
		"gear": gear_display(),
		"gear_index": current_gear,
		"pending_gear": pending_gear,
		"engine_rpm": snappedf(engine_rpm, 1.0),
		"shifting": is_shifting,
		"shift_time_remaining": snappedf(_shift_timer, 0.001),
		"steering_angle_deg": snappedf(steering_angle_deg, 0.1),
		"slip": snappedf(slip_amount, 0.001),
		"drift_intensity": snappedf(drift_intensity, 0.001),
		"vehicle_slip_angle_deg": snappedf(vehicle_slip_angle_deg, 0.1),
		"front_slip_angle_deg": snappedf(front_slip_angle_deg, 0.1),
		"rear_slip_angle_deg": snappedf(rear_slip_angle_deg, 0.1),
		"front_tire_saturation": snappedf(front_tire_saturation, 0.01),
		"rear_tire_saturation": snappedf(rear_tire_saturation, 0.01),
		"last_impact_speed_mps": snappedf(last_impact_speed_mps, 0.01),
		"last_impact_impulse_ns": snappedf(last_impact_impulse_ns, 1.0),
		"impact_count": impact_count,
		"vehicle_mass": snappedf(vehicle_mass, 1.0),
		"lateral_accel_g": snappedf(lateral_accel_g, 0.01),
		"longitudinal_accel_g": snappedf(longitudinal_accel_g, 0.01),
		"yaw_rate_deg_s": snappedf(rad_to_deg(yaw_rate), 0.1),
		"fuel_liters": snappedf(fuel_liters, 0.01),
		"fuel_percent": snappedf((fuel_liters / maxf(0.001, fuel_capacity_liters)) * 100.0, 0.1),
		"tire_health": snappedf(tire_health, 0.001),
		"tire_percent": snappedf(tire_health * 100.0, 0.1),
		"damage": snappedf(damage, 0.001),
		"damage_percent": snappedf(damage * 100.0, 0.1),
		"damage_parts": damage_model.to_dictionary(),
		"engine_heat": snappedf(damage_model.engine_heat, 0.001),
		"offroad": is_offroad,
		"in_pit_lane": in_pit_lane,
		"pit_servicing": pit_servicing,
		"autopilot_recoveries": autopilot_recoveries,
		"position": {
			"x": snappedf(global_position.x, 0.01),
			"y": snappedf(global_position.y, 0.01),
			"z": snappedf(global_position.z, 0.01)
		},
		"tuning": {
			"top_speed": top_speed,
			"acceleration": acceleration,
			"brake_force": brake_force,
			"lateral_grip": lateral_grip,
			"steering_rate": steering_rate,
			"turbo_force": turbo_force
		}
	}
