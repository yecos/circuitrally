extends SceneTree
## Streaming de Valle Andino (RALLY-05): un coche a 252 km/h cruza la escalera de
## horquillas en tiempo real. El segmento bajo el coche está siempre montado, el
## hilo principal no se bloquea, las colisiones siguen a un rival lejano que las
## mallas no cargan y al terminar no quedan nodos huérfanos.

const SPEED := 70.0
const FROM := 8400.0
const TO := 10900.0
const MAX_FRAME_MS := 16.0

## Capa de colisiones de prueba (las reales llegarán con RALLY-04B, #43).
class FakeCollisionLayer extends SegmentStreamLayer:
	var root: Node3D
	var nodes := {}
	func _init(parent: Node3D) -> void:
		layer_name = "collision"
		follows_rivals = true
		root = parent
	func prepare_segment(index: int) -> Variant:
		OS.delay_msec(20)
		return index
	func commit_segment(index: int, prepared: Variant) -> void:
		var body := StaticBody3D.new()
		body.name = "Collision_%d" % int(prepared)
		root.add_child(body)
		nodes[index] = body
	func release_segment(index: int) -> void:
		(nodes[index] as Node).queue_free()
		nodes.erase(index)

func _init() -> void:
	var scene := Node3D.new()
	get_root().add_child(scene)
	current_scene = scene
	var route := RallyRoute.new()
	scene.add_child(route)
	await process_frame
	var world := RallyWorld3D.attach(route)
	world.build_base()
	var visual := RallyVisualLayer.create(world)
	var collision := FakeCollisionLayer.new(scene)
	var car := Node3D.new()
	scene.add_child(car)
	var rival := Node3D.new()
	scene.add_child(rival)
	rival.global_position = route.frame_at_distance(20000.0).point
	car.global_position = route.frame_at_distance(FROM).point

	var streamer := RallyStreamer.new()
	streamer.name = "RallyStreamer"
	scene.add_child(streamer)
	var layer_list: Array[SegmentStreamLayer] = [visual, collision]
	streamer.setup(route, layer_list)
	streamer.focus.append(car)
	streamer.rivals.append(rival)

	# Pantalla de carga: la ventana inicial, bloqueando.
	var t0 := Time.get_ticks_msec()
	streamer.load_now()
	var load_ms := Time.get_ticks_msec() - t0
	var start_seg := streamer.segment_at(FROM)
	assert(streamer.is_built(0, start_seg) and streamer.is_built(0, start_seg + 1), "ventana inicial sin montar")
	var rival_seg := streamer.segment_at(20000.0)
	assert(streamer.is_built(1, rival_seg), "las colisiones no siguen al rival")
	assert(not streamer.is_built(0, rival_seg), "las mallas no deben seguir al rival")

	# Recorrido en tiempo real.
	streamer.stats.misses = 0
	streamer.stats.max_frame_us = 0
	var d := FROM
	var last := Time.get_ticks_usec()
	var worst_gap_ms := 0.0
	var frames := 0
	var max_built := 0
	while d < TO:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1_000_000.0
		last = now
		worst_gap_ms = maxf(worst_gap_ms, dt * 1000.0)
		d += SPEED * minf(dt, 0.1)
		car.global_position = route.frame_at_distance(d).point
		frames += 1
		max_built = maxi(max_built, streamer.built_segments(0).size())
	var stats := streamer.stats.duplicate()
	assert(int(stats.misses) == 0, "segmento sin montar bajo el coche: %s" % stats)
	assert(int(stats.releases) >= 3, "no se liberan segmentos: %s" % stats)
	assert(int(stats.max_frame_us) < MAX_FRAME_MS * 1000.0, "el hilo principal se bloquea: %s" % stats)
	assert(max_built <= 9, "demasiados segmentos montados: %d" % max_built)
	assert(not streamer.is_built(0, start_seg - 2))
	# El rival sigue teniendo colisiones aunque el coche esté lejos.
	assert(streamer.is_built(1, rival_seg))

	# Liberación limpia: sin tareas pendientes ni nodos huérfanos.
	streamer.queue_free()
	await process_frame
	for i in range(2):
		await process_frame
	scene.queue_free()
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert(orphans == 0, "nodos huérfanos: %d" % orphans)
	print("HGE_RALLY_STREAMING_SMOKE_OK load_ms=", load_ms, " frames=", frames,
		" commits=", stats.commits, " releases=", stats.releases, " discarded=", stats.discarded,
		" max_frame_ms=", snappedf(int(stats.max_frame_us) / 1000.0, 0.01),
		" max_commit_ms=", snappedf(int(stats.max_commit_us) / 1000.0, 0.01),
		" worst_gap_ms=", snappedf(worst_gap_ms, 0.1), " prepare_ms_max=", snappedf(float(stats.prepare_ms_max), 1.0),
		" max_built=", max_built)
	quit(0)
