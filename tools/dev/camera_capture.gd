extends SceneTree
## Capturas de la cámara de carrera en Valle Andino con el coche en marcha (piloto automático).
## Necesita ventana (no --headless).
##   godot --path . --script tools/dev/camera_capture.gd -- carpeta preset[,preset...] [distancia ...]
## Presets: anterior (cámara previa) y referentes (studio/gdd/10-camaras.md).

const PRESETS := {
	"anterior": {"height": 6.8, "follow_distance": 10.6, "look_ahead": 9.8, "base_fov": 46.5, "speed_fov_gain": 9.0, "look_height": 0.40},
	"referentes": {},  # Valores por defecto de RaceCamera3D.
}
const DEFAULT_DISTANCES := [400.0, 5600.0, 10300.0, 18640.0]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if args.size() > 0 else "user://camera_capture"
	var presets: PackedStringArray = (args[1] if args.size() > 1 else "anterior,referentes").split(",")
	var distances: Array = []
	for i in range(2, args.size()):
		distances.append(float(args[i]))
	if distances.is_empty():
		distances = DEFAULT_DISTANCES
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.size = Vector2i(1600, 900)
	var scene: Node = load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in range(10):
		await process_frame
	# La escena muestra una pantalla de carga: espera a que termine.
	if scene.get("loading"):
		await scene.loaded
	var camera: RaceCamera3D = scene.camera
	var defaults := {}
	for key in PRESETS.anterior.keys():
		defaults[key] = camera.get(key)
	for d: float in distances:
		for preset in presets:
			var values: Dictionary = PRESETS.get(preset, {})
			for key in defaults.keys():
				camera.set(key, values.get(key, defaults[key]))
			scene._spawn(d)
			scene.player.autopilot_enabled = true
			for i in range(150):
				await process_frame
			var path := "%s/%05d_%s.png" % [out_dir, int(d), preset]
			root.get_texture().get_image().save_png(path)
			print("CAMERA_CAPTURE ", path, " speed=", int(scene.player.speed_kmh))
	print("CAMERA_CAPTURE_DONE")
	quit(0)
