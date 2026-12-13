extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var state := VehicleState.new()
	var fx := VehicleEffects3D.new()
	fx.state = state
	scene.add_child(fx)
	fx.set_physics_process(false)
	await process_frame
	state.active = true
	state.speed_kmh = 105.0
	state.brake_input = 1.0
	for i in 32:
		fx.position = Vector3(sin(i * 0.1), 0.0, -0.45 * i)
		fx._physics_process(0.016)
	for mesh in fx._ribbons:
		assert(mesh.get_surface_count() == 1)
		assert(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == 64)
	assert(fx._tire_smoke_gpu.emitting)
	assert(fx._right_smoke.emitting and fx._right_smoke.position.x > fx._tire_smoke_gpu.position.x)
	assert(fx._right_smoke.draw_pass_1 is QuadMesh)
	assert(fx._right_smoke.draw_pass_1.material.albedo_texture != null)
	if DisplayServer.get_name() != "headless":
		var camera := Camera3D.new()
		scene.add_child(camera)
		camera.position = Vector3(1, 10, -2)
		camera.look_at(Vector3(0, 0, -7))
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.GRAY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		camera.environment = env
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/circuit-huellas.png")
	fx.position.z -= 80.0
	fx._physics_process(0.016)
	fx.position.z -= 0.55
	fx._physics_process(0.016)
	assert(fx._ribbons[0].get_surface_count() == 2)
	state.is_offroad = true
	fx._physics_process(0.016)
	assert(not fx._tire_smoke_gpu.emitting and fx._offroad_dust_gpu.emitting)
	state.is_offroad = false
	fx.wetness = 1.0
	fx._physics_process(0.016)
	assert(not fx._tire_smoke_gpu.emitting and fx._wet_spray_gpu.emitting)
	assert(not fx._right_smoke.emitting)
	state.active = false
	fx._physics_process(23.0)
	assert(fx._ribbons[0].get_surface_count() == 0)
	var audio := VehicleFxAudio3D.new()
	scene.add_child(audio)
	audio.trigger_impact(0.85)
	audio.trigger_impact(0.12)
	assert(is_equal_approx(audio.impact_envelope, 0.85))
	print("HGE_VEHICLE_FEEDBACK_OK")
	scene.queue_free()
	quit()
