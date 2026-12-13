extends SceneTree
## Recorre Valle Andino con ventana y render real, con el streaming activo, y mide el
## tiempo de cada fotograma. Necesita ventana (no --headless).
##   godot --path . --script tools/dev/rally_stream_drive.gd -- [desde] [hasta] [m/s] [sin]
## Con «sin» al final no coloca los recursos del catálogo, para comparar.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var from := float(args[0]) if args.size() > 0 else 0.0
	var to := float(args[1]) if args.size() > 1 else 25000.0
	var speed := float(args[2]) if args.size() > 2 else 45.0
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	# Render a la resolución real de la pantalla, sin escalar desde 1280 × 720.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	scene.add_child(LightingRig3D.new())
	var route := RallyRoute.new()
	scene.add_child(route)
	await process_frame
	var t0 := Time.get_ticks_msec()
	var world := RallyWorld3D.attach(route)
	world.with_props = args.size() < 4 or args[3] != "sin"
	world.build_base()
	var streamer := RallyStreamer.new()
	scene.add_child(streamer)
	streamer.setup(route)
	streamer.add_layer(RallyVisualLayer.create(world))
	var car := Node3D.new()
	scene.add_child(car)
	car.global_position = route.frame_at_distance(from).point
	streamer.focus.append(car)
	streamer.load_now()
	print("RALLY_STREAM_DRIVE load_ms=", Time.get_ticks_msec() - t0, " gpu=", RenderingServer.get_video_adapter_name())
	var camera := Camera3D.new()
	camera.far = 8000.0
	scene.add_child(camera)
	camera.make_current()
	for i in range(30):
		await process_frame
	streamer.stats.misses = 0
	print("RALLY_STREAM_DRIVE render=", root.get_visible_rect().size, " window=", DisplayServer.window_get_size())
	var times := PackedFloat32Array()
	var spikes: Array[String] = []
	var draw_calls := 0
	var primitives := 0
	var d := from
	var last := Time.get_ticks_usec()
	while d < to:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1_000_000.0
		last = now
		times.append(dt * 1000.0)
		if dt > 0.0333 and times.size() > 1:
			spikes.append("%.0fm:%.0fms" % [d, dt * 1000.0])
		draw_calls = maxi(draw_calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		primitives = maxi(primitives, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		d = minf(to, d + speed * minf(dt, 0.1))
		var f := route.frame_at_distance(d)
		var p: Vector3 = f.point
		var fwd: Vector3 = f.forward
		car.global_position = p
		camera.global_position = p - fwd * 7.0 + Vector3.UP * 2.6
		camera.look_at(p + fwd * 20.0 + Vector3.UP, Vector3.UP)
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in times:
		total += t
	var n := sorted.size()
	var over_33 := 0
	for t in times:
		if t > 33.3:
			over_33 += 1
	print("RALLY_STREAM_DRIVE frames=", n, " avg_ms=", snappedf(total / n, 0.01),
		" p50=", snappedf(sorted[n / 2], 0.01), " p99=", snappedf(sorted[int(n * 0.99)], 0.01),
		" max=", snappedf(sorted[n - 1], 0.01), " over_33ms=", over_33,
		" misses=", streamer.stats.misses, " commits=", streamer.stats.commits,
		" max_commit_ms=", snappedf(int(streamer.stats.max_commit_us) / 1000.0, 0.01))
	print("RALLY_STREAM_DRIVE window=", DisplayServer.window_get_size(), " viewport=", root.get_visible_rect().size,
		" max_draw_calls=", draw_calls, " max_primitives=", primitives, " spikes=", spikes)
	scene.queue_free()
	for i in range(3):
		await process_frame
	quit(0)
