extends SceneTree
## Art Studio funciona sin carrera: escenarios, libreas, clima, sonido y medidas.

func _init() -> void:
	var studio: Node3D = (load("res://scenes/development/art_studio.tscn") as PackedScene).instantiate()
	get_root().add_child(studio)
	current_scene = studio
	await process_frame
	assert(studio.presenter != null and studio.state.active, "Art Studio has no vehicle")
	assert(get_nodes_in_group("race_cars").is_empty(), "Art Studio must not simulate vehicles")

	for layout in [1, 2, 0]:
		studio.set_scenery(layout)
		await process_frame
		assert((studio._track != null) == (layout > 0), "Scenery selection failed")
	for livery in range(-1, 5):
		studio.set_livery(livery)
		await process_frame
	assert(get_nodes_in_group("vehicle_presenters").size() == 1, "Old vehicles were not removed")

	studio.weather.set_time_of_day("night")
	studio.weather.set_rain_intensity(0.8)
	assert(is_equal_approx(studio._samples[0].get_shader_parameter("wetness"), 0.8), "Material samples ignore rain")
	studio.set_simulated_speed(90.0)
	studio.state.engine_rpm = 6000.0
	studio.state.drift_intensity = 0.8
	studio.state.impact_registered.emit(22.0, 25000.0)
	for _i in range(20):
		await process_frame
	assert(is_equal_approx(studio.state.speed_kmh, 90.0), "Presentation changed the simulated state")

	studio.measure_performance()
	studio._measure_left = 0.05
	while studio._measure_left > 0.0:
		await process_frame
	assert(studio.last_measure.frames > 0, "Performance measure is empty")
	print("HGE_ART_STUDIO_OK")
	studio.queue_free()
	await process_frame
	await process_frame
	quit(0)
