extends SceneTree
## Garantiza el contrato entre departamentos: la presentación refleja la simulación
## y nunca la modifica.

func _init() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	current_scene = world
	var track := TrackSpline.new()
	TrackAssembly.attach(track)
	world.add_child(track)
	await physics_frame

	# Dos coches iguales que no chocan entre sí: uno con presentación y otro sin ella.
	var cars: Array[ArcadeCarController3D] = []
	for i in range(2):
		var car := ArcadeCarController3D.new()
		car.track = track
		car.input_enabled = false
		car.autopilot_enabled = true
		car.autopilot_target_speed = 36.0
		car.collision_layer = 2
		car.collision_mask = 1
		world.add_child(car)
		var spawn := track.get_world_transform_at_ratio(0.12)
		spawn.origin += Vector3.UP * car.ride_height
		car.global_transform = spawn
		car.reset_dynamics()
		cars.append(car)
	var plain := cars[0]
	var presented := cars[1]
	var presenter := VehiclePresenter3D.attach(presented, presented.state, Color.RED, track)
	presenter.set_environment_visuals(1.0, 1.0)

	for frame in range(60 * 10):
		await physics_frame
		if frame == 120:
			# Los efectos de un impacto tampoco pueden empujar el coche.
			presented.state.impact_registered.emit(20.0, 9000.0)
	assert(plain.longitudinal_speed > 5.0, "Contract test car did not move")
	assert(plain.global_transform == presented.global_transform, "Presentation changed the vehicle trajectory")
	assert(plain.engine_rpm == presented.engine_rpm and plain.yaw_rate == presented.yaw_rate, "Presentation changed the vehicle dynamics")

	# El contrato contiene los valores de la simulación.
	var state := presented.state
	assert(state.active, "Simulated vehicle published as inactive")
	assert(state.speed_kmh == presented.speed_kmh and state.engine_rpm == presented.engine_rpm, "VehicleState is out of date")
	assert(is_equal_approx(state.fuel_ratio * presented.fuel_capacity_liters, presented.fuel_liters), "Fuel ratio is wrong")

	# Una repetición mueve el coche y después lo devuelve a su estado.
	var before := presented.global_transform
	presented.begin_replay()
	await physics_frame
	assert(not state.active, "Replay kept the vehicle state active")
	presented.set_replay_pose(Transform3D(Basis.IDENTITY, Vector3(5.0, 2.0, 5.0)))
	assert(presented.global_position.is_equal_approx(Vector3(5.0, 2.0, 5.0)), "Replay pose ignored")
	presented.end_replay()
	assert(presented.global_transform == before and presented.autopilot_enabled, "Replay did not restore the vehicle")

	# El clima compartido llega a la pista sin tocar la física.
	var mu := presented.tire_mu
	var weather := WeatherController.new()
	world.add_child(weather)
	weather.state.changed.connect(func() -> void: track.set_surface_wetness(weather.state.surface_wetness))
	weather.set_rain_intensity(0.8)
	assert(is_equal_approx(track.surface_wetness, 0.8), "Shared wetness did not reach the track")
	assert(presented.tire_mu == mu, "Weather changed the tire model")

	print("HGE_CONTRACTS_OK speed_kmh=", snappedf(plain.speed_kmh, 0.1), " trajectory=identical")
	world.queue_free()
	await process_frame
	await process_frame
	quit(0)
