extends SceneTree
## Recorre una ruta de rally completa con un rival en piloto automático y la física
## actual. Mide tiempos por sector, salidas de pista, recuperaciones y saltos.
##
##   godot --headless --fixed-fps 60 --path . --script tools/dev/rally_full_drive.gd -- [velocidad_mps] [desde_m]
##
## --fixed-fps 60 simula más rápido que el tiempo real con el mismo paso de física.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var target_speed := float(args[0]) if args.size() > 0 else 30.0
	var from_distance := float(args[1]) if args.size() > 1 else 5.0
	var world := Node3D.new()
	get_root().add_child(world)
	current_scene = world
	var route := RallyRoute.new()
	world.add_child(route)
	await process_frame
	await physics_frame

	var ai := AIRacer3D.new()
	ai.track = route
	ai.progress_ratio = from_distance / route.get_length()
	ai.speed_mps = target_speed
	world.add_child(ai)
	ai.global_transform = route.spawn_transform(from_distance, ai.ride_height)
	ai.reset_dynamics()

	var data := route.data
	var sector_times: Array[float] = []
	var next_sector := 0
	while next_sector < data.sectors.size() and float(data.sectors[next_sector].end) <= from_distance:
		next_sector += 1
	var time := 0.0
	var dt := 1.0 / 60.0
	var hint := from_distance
	var best := from_distance
	var offroad := 0.0
	var max_step := 0.0
	var max_height_error := 0.0
	var last_y := ai.global_position.y
	var vmax := 0.0
	var stalls: Array[float] = []
	var stall_timer := 0.0
	var wall := Time.get_ticks_msec()
	while best < data.finish_distance and time < 60.0 * 40.0:
		await physics_frame
		time += dt
		var d := data.closest_distance(route.to_local(ai.global_position), hint)
		hint = d
		if d > best:
			best = d
			stall_timer = 0.0
		else:
			stall_timer += dt
			if stall_timer > 8.0:
				stalls.append(best)
				stall_timer = 0.0
		if ai.is_offroad:
			offroad += dt
		else:
			max_height_error = maxf(max_height_error, absf(ai.global_position.y - ai.ride_height - route.get_drivable_surface_height(ai.global_position)))
		max_step = maxf(max_step, absf(ai.global_position.y - last_y))
		last_y = ai.global_position.y
		vmax = maxf(vmax, ai.speed_kmh)
		if next_sector < data.sectors.size() and best >= float(data.sectors[next_sector].end):
			sector_times.append(time)
			print("  S%02d %-22s %s  vmax=%.0f  offroad=%.1fs  recoveries=%d" % [next_sector + 1, data.sectors[next_sector].name, _clock(time), vmax, offroad, ai.autopilot_recoveries])
			next_sector += 1
	var finished := best >= data.finish_distance
	print("RALLY_FULL_DRIVE finished=%s time=%s distance=%.1f offroad=%.1fs recoveries=%d stalls=%s max_step=%.3f max_height_error=%.3f wall_s=%.1f" % [
		finished, _clock(time), best - from_distance, offroad, ai.autopilot_recoveries, stalls, max_step, max_height_error,
		(Time.get_ticks_msec() - wall) / 1000.0])
	world.queue_free()
	await process_frame
	quit(0 if finished else 1)

func _clock(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
