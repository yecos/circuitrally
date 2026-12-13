extends SceneTree
## Capturas de Valle Andino con las mallas de F4A. Necesita ventana (no --headless).
##   godot --path . --script tools/dev/rally_world_capture.gd -- carpeta [distancia:vista ...]
## Vistas: chase (detrás del coche), side (lateral alta), aerial (cenital oblicua).

const DEFAULT_SHOTS := ["300:chase", "1500:chase", "5300:side", "9800:aerial", "10300:chase",
	"13400:chase", "15000:side", "18600:side", "18640:chase", "22000:chase", "24900:aerial"]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if args.size() > 0 else "user://rally_capture"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var shots: Array = args.slice(1) if args.size() > 1 else DEFAULT_SHOTS
	root.size = Vector2i(1600, 900)
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	scene.add_child(LightingRig3D.new())
	var route := RallyRoute.new()
	scene.add_child(route)
	await process_frame
	var world := RallyWorld3D.attach(route)
	world.build_base()
	print("base ", world.stats.base_ms, " ms")
	var camera := Camera3D.new()
	camera.far = 12000.0
	camera.fov = 62.0
	scene.add_child(camera)
	camera.make_current()
	for shot: String in shots:
		var parts := shot.split(":")
		var d := float(parts[0])
		var view := parts[1] if parts.size() > 1 else "chase"
		var seg := _segment_at(route.data, d)
		for s in range(maxi(0, seg - 1), mini(world.segment_count(), seg + 2)):
			world.build_segment(s)
		var f := route.data.sample_at(d)
		var p: Vector3 = f.point
		var fwd: Vector3 = f.forward
		var right: Vector3 = f.right
		match view:
			"side":
				camera.position = p - fwd * 30.0 + Vector3(right.x, 0, right.z).normalized() * 45.0 + Vector3.UP * 22.0
				camera.look_at(p + fwd * 30.0, Vector3.UP)
			"aerial":
				camera.position = p - fwd * 160.0 + Vector3.UP * 170.0
				camera.look_at(p + fwd * 60.0, Vector3.UP)
			_:
				camera.position = p - fwd * 9.0 + Vector3.UP * 3.2
				camera.look_at(p + fwd * 25.0 + Vector3.UP * 1.0, Vector3.UP)
		for i in range(12):
			await process_frame
		var image := root.get_texture().get_image()
		var path := "%s/%05d_%s.png" % [out_dir, int(d), view]
		image.save_png(path)
		print("RALLY_CAPTURE ", path)
		# Libera lo que ya no hace falta para la siguiente captura.
		for s in range(world.segment_count()):
			if absi(s - seg) > 1 and world.is_segment_built(s):
				world.free_segment(s)
	print("RALLY_CAPTURE_DONE")
	quit(0)

func _segment_at(data: RallyRouteData, d: float) -> int:
	for s in data.segments:
		if d <= float(s.end):
			return int(s.index)
	return data.segments.size() - 1
