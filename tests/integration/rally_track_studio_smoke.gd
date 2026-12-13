extends SceneTree
## Rally Track Studio (RALLY-07): abre, teletransporta a cualquier km, carga los
## segmentos de ese punto, dibuja minimapa y perfil desde la ruta real, cambia de
## vista e iluminación y se cierra sin dejar nodos huérfanos.

func _init() -> void:
	var packed := load("res://scenes/development/rally_track_studio.tscn") as PackedScene
	var studio := packed.instantiate()
	get_root().add_child(studio)
	current_scene = studio
	if not studio.is_ready:
		await studio.studio_ready
	assert(studio.route.data != null and studio.route.data.curves.size() >= 100)

	# Minimapa y perfil desde la ruta real.
	assert(studio.minimap.point_count() > 1000)
	assert(studio.profile.data == studio.route.data)

	# Capas de ayuda.
	assert(studio.overlay_count("Sectores") == 12, "%d" % studio.overlay_count("Sectores"))
	assert(studio.overlay_count("Curvas") >= 100)
	assert(studio.overlay_count("Segmentos") == studio.route.data.segments.size() * 2)

	# Teletransporte a cualquier km: cámara junto a la ruta y su segmento cargado.
	for km: float in [0.3, 9.85, 13.6, 18.95, 24.9]:
		var d := km * 1000.0
		studio.teleport(d)
		await process_frame
		var p: Vector3 = studio.route.frame_at_distance(d).point
		assert(studio.camera.global_position.distance_to(p) < 30.0, "km %s" % km)
		var seg: int = studio.streamer.segment_at(d)
		assert(studio.streamer.is_built(0, seg), "segmento %d sin cargar en el km %s" % [seg, km])
		assert(absf(studio.current_distance - d) < 40.0, "km %s: %s" % [km, studio.current_distance])
	studio.teleport(14200.0)
	await process_frame
	var text: String = studio.info_text()
	assert(text.contains("Cumbre") and text.contains("km 14."), text)

	# Al pulsar el minimapa se va al punto de la ruta más cercano.
	var target: Vector3 = studio.route.frame_at_distance(6000.0).point
	# Las lambdas capturan por valor: el resultado va en un array.
	var picked: Array[float] = []
	studio.minimap.distance_picked.connect(func(d: float) -> void: picked.append(d))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = studio.minimap.to_map(Vector2(target.x, target.z))
	studio.minimap._gui_input(click)
	assert(picked.size() == 1 and absf(picked[0] - 6000.0) < 60.0, "minimapa: %s" % [picked])

	# Vista cenital, capas, iluminación y medición.
	studio.set_top_view(true)
	await process_frame
	assert(get_root().get_camera_3d() == studio.top_camera)
	studio.set_top_view(false)
	studio.set_overlay("Curvas", false)
	studio.weather.set_time_of_day("night")
	studio.start_measure()
	studio._measure_left = 0.3
	var waited := 0
	while studio.last_measure.is_empty() and waited < 600:
		await process_frame
		waited += 1
	assert(not studio.last_measure.is_empty())

	print("HGE_RALLY_TRACK_STUDIO_SMOKE_OK load_ms=", studio.load_ms,
		" segments=", studio.streamer.built_segments(0), " measure=", studio.last_measure)
	studio.queue_free()
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert(orphans == 0, "nodos huérfanos: %d" % orphans)
	quit(0)
