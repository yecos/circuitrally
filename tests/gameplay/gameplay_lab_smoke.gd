extends SceneTree
## Gameplay Lab: conducción, rivales, choques y medidas repetibles.

func _init() -> void:
	var lab: Node3D = (load("res://scenes/development/gameplay_lab.tscn") as PackedScene).instantiate()
	get_root().add_child(lab)
	current_scene = lab
	await physics_frame

	lab.set_autopilot(true)
	for _i in range(180):
		await physics_frame
	assert(lab.player.speed_kmh > 10.0, "Autopilot did not drive")
	lab.set_autopilot(false)

	lab.launch_collision(60.0, 1160.0)
	for _i in range(90):
		await physics_frame
	assert(lab.rivals.is_empty(), "Rivals interfere with the collision test")
	assert(lab.player.impact_count > 0, "Launched car did not hit the target")
	assert(lab.target_car.global_position.distance_to(lab.player.global_position) > 1.0, "Cars overlap after the impact")
	var impact: float = lab.player.last_impact_speed_mps
	lab.clear_target()

	lab.set_layout(1)
	lab.set_rival_count(3)
	for _i in range(120):
		await physics_frame
	assert(lab.rivals.size() == 3 and lab.rivals[0].speed_kmh > 5.0, "Rivals did not drive")

	lab.run_benchmark()
	var first: Dictionary = lab.last_benchmark
	lab.run_benchmark()
	assert(first == lab.last_benchmark, "Benchmark is not repeatable")
	assert(first == VehicleBenchmark.run(), "Lab car differs from the production car")
	for parameter: String in lab._sliders:
		assert(is_equal_approx(lab._sliders[parameter].value, lab.player.get(parameter)), "Slider rounds " + parameter)
	lab._sliders["tire_mu"].value = 0.8
	lab.run_benchmark()
	assert(lab.last_benchmark.braking_distance_m > first.braking_distance_m, "Tuning does not reach the benchmark")
	lab.restore_tuning()
	lab.run_benchmark()
	assert(first == lab.last_benchmark, "Tuning was not restored")
	print("HGE_GAMEPLAY_LAB_OK impact_mps=", snappedf(impact, 0.1))
	lab.queue_free()
	await process_frame
	await process_frame
	quit(0)
