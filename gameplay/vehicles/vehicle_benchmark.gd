class_name VehicleBenchmark
extends RefCounted
## Medidas repetibles del modelo de conducción, sin pista ni gráficos.
##
## Avanza el vehículo real con un paso fijo: dos ejecuciones con los mismos parámetros
## dan exactamente el mismo resultado en cualquier equipo.

const STEP := 1.0 / 120.0

## Parámetros exportados del coche que se copian para medir una configuración.
static func tuning_of(car: ArcadeCarController3D) -> Dictionary:
	var values := {}
	for property in car.get_property_list():
		var usage := int(property.usage)
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_EDITOR and property.type == TYPE_FLOAT:
			values[String(property.name)] = car.get(property.name)
	return values

static func run(tuning: Dictionary = {}) -> Dictionary:
	var car := ArcadeCarController3D.new()
	for key: String in tuning:
		car.set(key, tuning[key])
	var result := {}
	_measure_acceleration(car, result)
	_measure_braking(car, result)
	_measure_step_steer(car, result)
	_measure_drift(car, result)
	car.free()
	return result

static func _step(car: ArcadeCarController3D, allow_reverse: bool = false) -> void:
	car._update_transmission(STEP, allow_reverse)
	car._step_vehicle_dynamics(STEP, false)

static func _start_at(car: ArcadeCarController3D, speed_mps: float) -> void:
	car.reset_dynamics()
	car.current_gear = 3
	car.pending_gear = 3
	car.longitudinal_speed = speed_mps
	car.engine_rpm = car._rpm_for_speed(speed_mps, 3)

static func _measure_acceleration(car: ArcadeCarController3D, result: Dictionary) -> void:
	car.reset_dynamics()
	car.throttle_input = 1.0
	var elapsed := 0.0
	var zero_to_hundred := -1.0
	var shifts: Array[float] = []
	var shift_elapsed := 0.0
	var was_shifting := false
	while elapsed < 14.0:
		_step(car, true)
		elapsed += STEP
		if car.is_shifting:
			shift_elapsed += STEP
		elif was_shifting:
			shifts.append(shift_elapsed)
			shift_elapsed = 0.0
		was_shifting = car.is_shifting
		if zero_to_hundred < 0.0 and car.longitudinal_speed * 3.6 >= 100.0:
			zero_to_hundred = elapsed
	result["zero_to_hundred_s"] = zero_to_hundred
	result["speed_after_14s_kmh"] = car.longitudinal_speed * 3.6
	result["shifts_s"] = shifts

static func _measure_braking(car: ArcadeCarController3D, result: Dictionary) -> void:
	_start_at(car, 100.0 / 3.6)
	car.brake_input = 1.0
	var elapsed := 0.0
	var distance := 0.0
	while elapsed < 8.0 and car.longitudinal_speed > 0.4:
		var before := car.longitudinal_speed
		_step(car)
		distance += maxf(0.0, (before + car.longitudinal_speed) * 0.5) * STEP
		elapsed += STEP
	result["braking_time_s"] = elapsed
	result["braking_distance_m"] = distance

## Giro brusco a 80 km/h: estabilidad de la dirección.
static func _measure_step_steer(car: ArcadeCarController3D, result: Dictionary) -> void:
	_start_at(car, 80.0 / 3.6)
	car.throttle_input = 0.45
	car.steering_input = 0.75
	var slip := 0.0
	var yaw := 0.0
	for _i in range(int(2.0 / STEP)):
		_step(car)
		slip = maxf(slip, absf(car.vehicle_slip_angle_deg))
		yaw = maxf(yaw, absf(rad_to_deg(car.yaw_rate)))
	result["step_slip_deg"] = slip
	result["step_yaw_deg_s"] = yaw

static func _measure_drift(car: ArcadeCarController3D, result: Dictionary) -> void:
	_start_at(car, 24.0)
	car.throttle_input = 0.82
	car.steering_input = 0.68
	var slip := 0.0
	var yaw := 0.0
	var area := 0.0
	for _i in range(int(2.0 / STEP)):
		_step(car)
		slip = maxf(slip, absf(car.vehicle_slip_angle_deg))
		yaw = maxf(yaw, absf(rad_to_deg(car.yaw_rate)))
		area += car.drift_intensity * STEP
	var recovery := -1.0
	car.throttle_input = 0.0
	car.steering_input = -0.45 if car.yaw_rate > 0.0 else 0.45
	for i in range(int(3.0 / STEP)):
		_step(car)
		if absf(car.vehicle_slip_angle_deg) < 5.0:
			recovery = float(i) * STEP
			break
	result["drift_slip_deg"] = slip
	result["drift_yaw_deg_s"] = yaw
	result["drift_area"] = area
	result["drift_recovery_s"] = recovery
