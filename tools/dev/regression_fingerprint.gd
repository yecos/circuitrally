extends SceneTree
## Huella de regresión para refactorizaciones que NO deben cambiar el juego.
##
##   godot --headless --fixed-fps 60 --path . --script tools/dev/regression_fingerprint.gd -- sim   salida.txt
##   godot --headless --fixed-fps 60 --path . --script tools/dev/regression_fingerprint.gd -- world salida.txt
##
## Generar una huella antes y otra después del cambio y compararlas con diff.
## "sim" registra trayectorias de coches; "world" registra mallas, luces, colisiones
## y entorno sin depender de la jerarquía de nodos.

const TRACK_ASSEMBLY := "res://core/integration/track_assembly.gd"

var _lines: PackedStringArray = []

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("Uso: -- sim|world archivo_salida")
		quit(2)
		return
	if args[0] == "sim":
		await _simulation()
	else:
		await _world()
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	file.store_string("\n".join(_lines) + "\n")
	file.close()
	print("HGE_FINGERPRINT ", args[0], " lines=", _lines.size(), " md5=", "\n".join(_lines).md5_text())
	quit(0)

func _simulation() -> void:
	for layout in ["default", "red_blue_pro"]:
		var world := Node3D.new()
		get_root().add_child(world)
		current_scene = world
		var track := TrackSpline.new()
		track.auto_build_layout = layout
		if ResourceLoader.exists(TRACK_ASSEMBLY):
			load(TRACK_ASSEMBLY).attach(track)
		world.add_child(track)
		await physics_frame

		var cars: Array[ArcadeCarController3D] = []
		for i in range(4):
			var car: ArcadeCarController3D
			if i == 0:
				car = ArcadeCarController3D.new()
				car.input_enabled = false
				car.autopilot_enabled = true
				car.autopilot_target_speed = 34.0
			else:
				var ai := AIRacer3D.new()
				ai.speed_mps = 26.0 + float(i) * 3.0
				ai.lane_offset = (float(i) - 2.0) * 0.9
				ai.drift_bias = 0.15 * float(i)
				ai.line_variation = 0.2
				car = ai
			car.track = track
			world.add_child(car)
			var spawn := track.get_world_transform_at_ratio(0.06 - float(i) * 0.016)
			spawn.origin += Vector3.UP * car.ride_height
			car.global_transform = spawn
			car.reset_dynamics()
			cars.append(car)

		for frame in range(60 * 30):
			await physics_frame
			if frame % 30 != 0:
				continue
			for i in range(cars.size()):
				var car := cars[i]
				_lines.append("%s f=%d car=%d pos=%s v=%.5f lat=%.5f yaw=%.5f rpm=%.3f gear=%d fuel=%.5f tire=%.6f dmg=%.5f hits=%d off=%s rec=%d" % [
					layout, frame, i, _v(car.global_position), car.longitudinal_speed,
					car.lateral_speed_body, car.yaw_rate, car.engine_rpm, car.current_gear,
					car.fuel_liters, car.tire_health, car.damage, car.impact_count,
					car.is_offroad, car.autopilot_recoveries])
		world.queue_free()
		await process_frame
		await process_frame

func _world() -> void:
	var world := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_root().add_child(world)
	current_scene = world
	await process_frame
	await physics_frame
	await process_frame
	world.set_process(false)
	for preset in ["day", "golden_hour", "night"]:
		for rain in [0.0, 1.0]:
			world.set_time_of_day(preset)
			world.set_rain_intensity(rain)
			var section: PackedStringArray = []
			_collect(world, section, preset == "day" and rain == 0.0)
			section.sort()
			_lines.append("## %s rain=%.1f nodes=%d" % [preset, rain, section.size()])
			_lines.append_array(section)
	world.queue_free()
	await process_frame
	await process_frame

func _collect(node: Node, out: PackedStringArray, full: bool) -> void:
	# Coches y banderas se mueven durante el arranque: se registran sin posición.
	var line := ""
	if node is WorldEnvironment:
		var env := (node as WorldEnvironment).environment
		for info in env.get_property_list():
			if int(info.usage) & PROPERTY_USAGE_STORAGE and not (env.get(info.name) is Object):
				out.append("ENV %s=%s" % [info.name, env.get(info.name)])
		var sky := env.sky.sky_material as ProceduralSkyMaterial
		out.append("SKY %s %s %s %s" % [sky.sky_top_color, sky.sky_horizon_color, sky.ground_horizon_color, sky.ground_bottom_color])
	elif node is Light3D:
		var light := node as Light3D
		line = "LIGHT %s color=%s energy=%.4f" % [_name(node), light.light_color, light.light_energy]
		if light is OmniLight3D:
			line += " range=%.2f" % (light as OmniLight3D).omni_range
		if light is SpotLight3D:
			line += " range=%.2f" % (light as SpotLight3D).spot_range
	elif full and node is GeometryInstance3D:
		var geo := node as GeometryInstance3D
		line = "GEO %s %s aabb=%s lod=%.1f" % [node.get_class(), _name(node), _aabb(geo.get_aabb()), geo.visibility_range_end]
		if node is MeshInstance3D and geo.material_override is BaseMaterial3D:
			line += " mat=%s" % (geo.material_override as BaseMaterial3D).albedo_color
		if node is Label3D:
			line += " text=%s" % (node as Label3D).text
	elif full and node is CollisionShape3D:
		var shape := (node as CollisionShape3D).shape
		line = "COL %s size=%s" % [_name(node), (shape as BoxShape3D).size if shape is BoxShape3D else shape]
	elif full and node is Control:
		var control := node as Control
		line = "UI %s %s pos=%s size=%s" % [node.get_class(), _name(node), control.position, control.size]
	if line != "":
		if node is Node3D and not _is_animated(node):
			line += " at=%s rot=%s" % [_v((node as Node3D).global_position), _v((node as Node3D).global_basis.get_euler())]
		out.append(line)
	for child in node.get_children():
		_collect(child, out, full)

func _is_animated(node: Node) -> bool:
	var current := node
	while current != null:
		if current is ArcadeCarController3D or current.name == &"MarshalFlag":
			return true
		current = current.get_parent()
	return false

func _name(node: Node) -> String:
	var value := String(node.name)
	return "-" if value.begins_with("@") else value

func _v(value: Vector3) -> String:
	return "(%.4f,%.4f,%.4f)" % [value.x, value.y, value.z]

func _aabb(value: AABB) -> String:
	return _v(value.position) + _v(value.size)
