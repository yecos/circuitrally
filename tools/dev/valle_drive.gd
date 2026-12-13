extends SceneTree
## Timed drive with the same camera and vehicle as the playable scene.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var stage = load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	if stage.loading:
		await stage.loaded
	stage.instruments = stage.Instruments.VALLE if OS.get_cmdline_user_args().has("hud") else stage.Instruments.NONE
	stage._apply_instruments()
	stage._spawn(395.0)
	for i in range(45):
		await process_frame
	stage.player.autopilot_enabled = true
	var samples: Array[float] = []
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < 18000000:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append((now-last)*0.001)
		last = now
	samples.sort()
	var n := samples.size()
	print("DRIVE ",root.size," frames=",n," end_m=",stage.distance," median_ms=",samples[n/2]," p95_ms=",samples[int(n*0.95)]," max_ms=",samples[-1]," loaded=",stage.built.has(3))
	var ok: bool = stage.distance > 500.0 and stage.built.has(3)
	# Keep readbacks and braking outside the timed interval.
	if OS.get_cmdline_user_args().has("capture"):
		stage.instruments = stage.Instruments.VALLE
		stage._apply_instruments()
		root.size = Vector2i(1280,720)
		for i in range(12):
			await process_frame
		await RenderingServer.frame_post_draw
		var output := "res://.godot/valle14/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
		var result := root.get_texture().get_image().save_png(output+"drive.png")
		stage.player.autopilot_enabled = false
		Input.action_press("brake_reverse")
		for i in range(12):
			await physics_frame
		await RenderingServer.frame_post_draw
		var braking: bool = stage.player.state.brake_input > 0.2
		Input.action_release("brake_reverse")
		var stopped := root.get_texture().get_image().save_png(output+"brake.png")
		print("DRIVE_CAPTURE brake=",braking," lights=",stage.brake_glow.size())
		ok = ok and result==OK and stopped==OK and braking
	quit(0 if ok else 1)
