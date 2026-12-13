extends SceneTree
## Daño por piezas: cada golpe daña la zona tocada y cada pieza cambia la conducción.

const P := VehicleState.Part
const DT := 1.0 / 60.0

func _init() -> void:
	var world := Node3D.new()
	world.name = "DamagePartsTest"
	get_root().add_child(world)
	current_scene = world

	# Golpe recto contra un muro: aunque la física dé la esquina como contacto, el coche
	# no gira y se dañan el frontal y el radiador, nada de atrás.
	var front_car := _car(world, Vector3(0, 0.48, 0))
	await process_frame
	_hit(front_car, Vector3(0, 0, -25.0), Vector3(0, 0, 1), Vector3(0.7, 0.48, -1.5))
	var front := front_car.damage_model
	var front_report := front.to_dictionary()
	assert(absf(front_car.yaw_rate) < 0.01, "Un golpe recto no debe hacer girar el coche")
	assert(front.get_part(P.BUMPER_FL) > 0.5 and front.get_part(P.BUMPER_FR) > 0.5, "El parachoques delantero debe hundirse")
	assert(front.get_part(P.RADIATOR) > 0.5, "Un golpe fuerte de frente debe romper el radiador")
	assert(front.get_part(P.BUMPER_RL) < 0.01 and front.get_part(P.GEARBOX) < 0.01, "Un golpe de frente no daña la trasera")

	# Golpe por detrás: caja de cambios y parachoques trasero.
	var rear_car := _car(world, Vector3(10, 0.48, 0))
	await process_frame
	_hit(rear_car, Vector3(0, 0, 18.0), Vector3(0, 0, -1), Vector3(10.0, 0.48, 1.5))
	assert(rear_car.damage_model.get_part(P.BUMPER_RR) > 0.2, "El parachoques trasero debe dañarse")
	assert(rear_car.damage_model.get_part(P.GEARBOX) > 0.05, "Un golpe trasero llega a la caja de cambios")
	assert(rear_car.damage_model.get_part(P.RADIATOR) < 0.01, "Un golpe trasero no daña el radiador")

	# Golpe en el costado derecho, cerca de la rueda delantera.
	var side_car := _car(world, Vector3(20, 0.48, 0))
	await process_frame
	_hit(side_car, Vector3(18.0, 0, 0), Vector3(-1, 0, 0), Vector3(20.775, 0.48, -0.9))
	var side := side_car.damage_model
	assert(side.get_part(P.SIDE_R) > 0.2 and side.get_part(P.SUSPENSION_FR) > 0.2, "El costado y la suspensión derecha deben dañarse")
	assert(side.get_part(P.SIDE_L) < 0.01, "El lado contrario queda intacto")

	# Suspensión delantera derecha rota: el coche tira a la derecha.
	var heading_ok := _straight_drift({})
	var heading_bent := _straight_drift({P.SUSPENSION_FR: 1.0})
	assert(absf(heading_ok) < 0.5, "Un coche intacto va recto")
	assert(heading_bent > 3.0, "Con la suspensión derecha rota el coche debe tirar a la derecha")

	# Motor roto: menos potencia y menos velocidad punta.
	var accel_ok := _zero_to_hundred({})
	var accel_broken := _zero_to_hundred({P.ENGINE: 1.0})
	var top_ok := _speed_after({}, 20.0)
	var top_broken := _speed_after({P.ENGINE: 1.0}, 20.0)
	assert(accel_broken > accel_ok * 1.1, "Con el motor roto el coche debe acelerar peor")
	assert(top_broken < top_ok * 0.8, "Con el motor roto el coche debe correr bastante menos")

	# Radiador roto: el motor se calienta, pierde potencia y acaba dañándose.
	var hot := ArcadeCarController3D.new()
	hot.damage_model.parts[P.RADIATOR] = 1.0
	var overheat_time := -1.0
	var t := 0.0
	while t < 40.0:
		hot.damage_model.update_heat(1.0, DT)
		t += DT
		if overheat_time < 0.0 and hot.damage_model.engine_heat >= 0.999:
			overheat_time = t
	assert(overheat_time > 5.0 and overheat_time < 20.0, "El motor debe sobrecalentarse en unos segundos, no al instante")
	assert(hot.damage_model.get_part(P.ENGINE) > 0.1, "Sobrecalentado, el motor se daña")
	assert(hot.damage_model.power_factor() < 0.55, "Sobrecalentado, el motor pierde potencia")
	hot.free()

	# Caja de cambios rota: cambios lentos.
	var shift_ok := _first_upshift({})
	var shift_broken := _first_upshift({P.GEARBOX: 1.0})
	assert(shift_broken > shift_ok * 2.5, "Con la caja rota los cambios deben tardar mucho más")

	# El estado publicado lleva las piezas para el HUD.
	front_car.publish_state()
	assert(front_car.state.part(P.RADIATOR) > 0.5 and front_car.state.part_damage.size() == VehicleState.PART_COUNT, "VehicleState debe publicar el daño de cada pieza")

	# damage = 0 repara todo (lo usan el laboratorio y la recuperación de la IA).
	front_car.damage = 0.0
	assert(front_car.damage_model.total() == 0.0 and front_car.damage_model.engine_heat == 0.0, "damage = 0 debe reparar todas las piezas")

	# Dos coches que siguen tocándose se separan en lugar de quedarse pegados.
	var a := _car(world, Vector3(40, 0.48, 0))
	var b := _car(world, Vector3(41.6, 0.48, 0))
	await process_frame
	a._set_world_planar_velocity(Vector3(0.5, 0, -20.0))
	b._set_world_planar_velocity(Vector3(0.0, 0, -20.0))
	a._pre_move_velocity = Vector3(0.5, 0, -20.0)
	b._pre_move_velocity = Vector3(0.0, 0, -20.0)
	a._contact_event_frames[b.get_instance_id()] = Engine.get_physics_frames()
	a._resolve_vehicle_impact(b, Vector3(-1, 0, 0), Vector3(41.0, 0.48, 0.0))
	var parting := b._world_planar_velocity().x - a._world_planar_velocity().x
	assert(parting >= 1.0, "Dos coches en contacto deben separarse")

	print(
		"HGE_DAMAGE_PARTS_OK front_bumper=", front_report.bumper_fl,
		" radiator=", front_report.radiator,
		" engine=", front_report.engine,
		" side_r=", snappedf(side.get_part(P.SIDE_R), 0.01),
		" pull_deg=", snappedf(heading_bent, 0.1),
		" 0-100=", snappedf(accel_ok, 0.01), "/", snappedf(accel_broken, 0.01),
		" vmax20s=", snappedf(top_ok, 0.1), "/", snappedf(top_broken, 0.1),
		" overheat_s=", snappedf(overheat_time, 0.1),
		" shift_s=", snappedf(shift_ok, 0.01), "/", snappedf(shift_broken, 0.01),
		" parting_mps=", snappedf(parting, 0.01)
	)
	world.free()
	quit(0)

func _car(world: Node3D, position: Vector3) -> ArcadeCarController3D:
	var car := ArcadeCarController3D.new()
	car.input_enabled = false
	world.add_child(car)
	car.position = position
	return car

func _hit(car: ArcadeCarController3D, velocity: Vector3, normal: Vector3, contact: Vector3) -> void:
	car._set_world_planar_velocity(velocity)
	car._pre_move_velocity = velocity
	car._resolve_static_impact(normal, contact, 1000 + car.get_instance_id())

func _driving_car(parts: Dictionary, kmh: float) -> ArcadeCarController3D:
	var car := ArcadeCarController3D.new()
	for index: int in parts:
		car.damage_model.parts[index] = parts[index]
	car.longitudinal_speed = kmh / 3.6
	car.current_gear = 3 if kmh > 60.0 else 1
	car.pending_gear = car.current_gear
	car.engine_rpm = car._rpm_for_speed(car.longitudinal_speed, car.current_gear)
	return car

## Grados que gira el coche en 2 s a 80 km/h sin tocar el volante.
func _straight_drift(parts: Dictionary) -> float:
	var car := _driving_car(parts, 80.0)
	var heading := 0.0
	for _i in range(int(2.0 / DT)):
		car._update_driver_inputs(DT, 0.5, 0.0, 0.0)
		car._update_transmission(DT, false)
		car._step_vehicle_dynamics(DT, false)
		heading += car.yaw_rate * DT
	car.free()
	return rad_to_deg(heading)

func _zero_to_hundred(parts: Dictionary) -> float:
	var car := _driving_car(parts, 0.0)
	var t := 0.0
	while t < 30.0:
		car._update_driver_inputs(DT, 1.0, 0.0, 0.0)
		car._update_transmission(DT, false)
		car._step_vehicle_dynamics(DT, false)
		t += DT
		if car.longitudinal_speed * 3.6 >= 100.0:
			break
	car.free()
	return t

func _speed_after(parts: Dictionary, seconds: float) -> float:
	var car := _driving_car(parts, 0.0)
	for _i in range(int(seconds / DT)):
		car._update_driver_inputs(DT, 1.0, 0.0, 0.0)
		car._update_transmission(DT, false)
		car._step_vehicle_dynamics(DT, false)
	var kmh := car.longitudinal_speed * 3.6
	car.free()
	return kmh

func _first_upshift(parts: Dictionary) -> float:
	var car := _driving_car(parts, 0.0)
	car._update_driver_inputs(DT, 1.0, 0.0, 0.0)
	car._begin_shift(2)
	var duration := car._shift_total_time
	car.free()
	return duration
