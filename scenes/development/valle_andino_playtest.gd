extends Node3D
## Experimental free drive. Uses existing gameplay and road height contracts.
var route: RallyRoute
var world: RallyWorld3D
var player: ArcadeCarController3D
var camera: RaceCamera3D
var label: Label
var centered := true
var distance := 5.0
var built := {}
var check_time := 0.0
var tree_mesh: Mesh
const ROOT := "res://assets/" + "rally/valle_andino/" # Optional private pack, validated at runtime.
var catalogs := {}
var meshes := {}
var occupied: Array[Vector4] = []
var rng := RandomNumberGenerator.new()
var full_art := false
var smoke := false
var smoke_time := 0.0
var smoke_start := Vector3.ZERO
const EVENT_DRESSING = preload("res://presentation/tracks/rally/rally_event_dressing.gd")
var event_counts := {}
var safety_counts := {}
var fallback_safety_meshes := {}
## Rivales con los otros modelos GT: las libreas de rival eligen GT-R2, GT-R3 y GT-R4.
const RIVAL_COUNT := 5
const RIVAL_GAP := 30.0
var rivals: Array[AIRacer3D] = []
var hud: RaceHUD
var race_state: RaceState
var stage_time := 0.0
var sector_start_time := 0.0

## Se emite cuando termina la carga y empieza la carrera.
signal loaded
## Verdadero mientras se muestra la pantalla de carga: la carrera aún no corre.
var loading := true
## Modelos GT precargados: los rivales cambian de nivel de detalle en carrera y cargar
## un GLB de 7-11 MB en ese momento congelaba el juego unos 400 ms.
var _preloaded_models: Array[PackedScene] = []
var _loading_layer: CanvasLayer
var _loading_label: Label
var _loading_bar: ProgressBar
## Fotogramas que se dibujan detrás de la pantalla de carga para compilar los materiales.
const WARMUP_FRAMES := 30
## Streaming de tramos en segundo plano (RallyWorld3D.prepare_segment en WorkerThreadPool).
var _threads_ready := false
var _seg_tasks := {}
var _seg_ready := {}
var _seg_inbox: Array = []
var _seg_mutex := Mutex.new()
var _stream_from := 0
var _stream_to := -1

func _ready() -> void:
	InputActions.register_defaults()
	smoke = OS.get_cmdline_user_args().has("smoke")
	_build_loading_screen()
	call_deferred("_load_stage")

## Construye la escena por pasos con la pantalla de carga delante, precarga los coches GT
## y calienta los gráficos antes de empezar, para que la carrera no dé tirones.
func _load_stage() -> void:
	await _loading_step("Preparando la ruta", 0.04)
	add_child(LightingRig3D.new())
	route = RallyRoute.new()
	add_child(route)
	world = RallyWorld3D.attach(route)
	await _loading_step("Generando el terreno", 0.10)
	world.build_base()
	world.prepare_threads()
	_load_art_catalogs()
	var models := _gt_model_paths()
	for i in range(models.size()):
		await _loading_step("Cargando coches GT (%d de %d)" % [i + 1, models.size()], 0.30 + 0.35 * float(i) / float(models.size()))
		_preloaded_models.append(load(models[i]) as PackedScene)
	await _loading_step("Construyendo el tramo de salida", 0.68)
	player = ArcadeCarController3D.new()
	player.track = route
	add_child(player)
	# Use existing GT-R1 visual selection and presentation stack.
	VehiclePresenter3D.attach(player, player.state, Color("#ef4052"), route)
	camera = RaceCamera3D.new()
	camera.target = player
	camera.state = player.state
	camera.far = 12000.0
	add_child(camera)
	_apply_camera()
	var ui := CanvasLayer.new()
	ui.layer = 21
	add_child(ui)
	label = Label.new()
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.offset_left = -420.0
	label.offset_right = 420.0
	label.offset_top = -26.0
	label.offset_bottom = -6.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	ui.add_child(label)
	_spawn(5.0)
	_spawn_rivals()
	_build_hud()
	_set_cars_running(false)
	# Sin pantalla (CI) no hay nada que compilar: se salta el calentamiento.
	if DisplayServer.get_name() != "headless":
		await _loading_step("Preparando gráficos", 0.80)
		await _warm_up_graphics()
	await _loading_step("Listo", 1.0)
	_threads_ready = true
	_set_cars_running(true)
	stage_time = 0.0
	sector_start_time = 0.0
	loading = false
	_loading_layer.queue_free()
	print("VALLE_PLAYTEST_READY length=", route.stage_length(), " segments=", world.segment_count(), " gt_models=", _preloaded_models.size())
	# Marca que tools/ci/check_build.sh espera de la escena principal.
	print("HGE_GODOT_RUNTIME_READY")
	loaded.emit()
	if smoke:
		call_deferred("_smoke")

func _build_loading_screen() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 100
	add_child(_loading_layer)
	var background := ColorRect.new()
	background.color = Color("#0d1117")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(background)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(520.0, 0.0)
	box.offset_left = -260.0
	box.offset_right = 260.0
	box.offset_top = -50.0
	box.offset_bottom = 50.0
	box.add_theme_constant_override("separation", 14)
	_loading_layer.add_child(box)
	var title := Label.new()
	title.text = "VALLE ANDINO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	box.add_child(title)
	_loading_bar = ProgressBar.new()
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 1.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(520.0, 10.0)
	box.add_child(_loading_bar)
	_loading_label = Label.new()
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	box.add_child(_loading_label)

## Muestra el paso y deja que se dibuje antes de hacer el trabajo pesado.
func _loading_step(text: String, progress: float) -> void:
	_loading_label.text = text + "…"
	_loading_bar.value = progress
	await get_tree().process_frame
	await get_tree().process_frame

func _gt_model_paths() -> Array[String]:
	var paths: Array[String] = []
	for variant in range(1, 5):
		for lod in range(3):
			var path := "res://assets/vehicles/gt_r%d/gt_r%d_lod%d.glb" % [variant, variant, lod]
			if ResourceLoader.exists(path):
				paths.append(path)
	return paths

## Congela al jugador y a los rivales (con sus presentadores) mientras se carga.
func _set_cars_running(running: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if running else Node.PROCESS_MODE_DISABLED
	player.process_mode = mode
	for ai in rivals:
		ai.process_mode = mode

## Dibuja la salida y cada modelo GT delante de la cámara, tapados por la pantalla de
## carga, para que Godot compile sus materiales antes de la carrera.
func _warm_up_graphics() -> void:
	var holder := Node3D.new()
	holder.name = "GraphicsWarmUp"
	add_child(holder)
	var forward := -camera.global_transform.basis.z.normalized()
	var right := camera.global_transform.basis.x.normalized()
	for i in range(_preloaded_models.size()):
		var model := _preloaded_models[i].instantiate() as Node3D
		holder.add_child(model)
		model.scale = Vector3.ONE * 0.7
		model.global_position = camera.global_position + forward * (9.0 + 3.0 * floorf(float(i) / 4.0)) + right * (float(i % 4) - 1.5) * 2.6
	for _i in range(WARMUP_FRAMES):
		await get_tree().process_frame
	holder.queue_free()
	await get_tree().process_frame

## HUD de carrera (presentation/ui/race_hud.gd) en modo tramo.
func _build_hud() -> void:
	race_state = RaceState.new()
	race_state.phase = "race"
	race_state.flag = "green"
	race_state.total_laps = 1
	hud = RaceHUD.new()
	hud.name = "RaceHUD"
	hud.race = race_state
	hud.vehicle = player.state
	hud.track = route
	hud.follow = player
	for ai in rivals:
		hud.rival_markers.append(ai)
	hud.field_size = rivals.size() + 1
	hud.stage_title = "VALLE ANDINO"
	hud.stage_length_m = route.stage_length()
	var splits: Array[float] = []
	for i in range(1, route.data.sectors.size()):
		splits.append(float(route.data.sectors[i].start) / route.stage_length())
	hud.split_fractions = splits
	hud.controls_text = "W/S CONDUCIR  ·  A/D GIRAR  ·  ESPACIO FRENO DE MANO  ·  SHIFT TURBO  ·  X VOLVER A LA PISTA  ·  C CÁMARA  ·  P PILOTO  ·  F1–F6 SECTOR  ·  R RECUPERAR"
	add_child(hud)

func _update_hud() -> void:
	if hud == null:
		return
	hud.stage_distance_m = distance
	var sectors := route.data.sectors
	for i in range(sectors.size()):
		if distance < float(sectors[i].end) or i == sectors.size() - 1:
			if race_state.sector != i + 1 and stage_time > 1.0:
				race_state.last_sector_time = stage_time - sector_start_time
				sector_start_time = stage_time
			race_state.sector = i + 1
			hud.stage_sector_index = i + 1
			hud.stage_sector_name = str(sectors[i].get("name", ""))
			break
	var ahead := 0
	for ai in rivals:
		if is_instance_valid(ai) and route.distance_at(ai.global_position, distance) > distance:
			ahead += 1
	race_state.position = ahead + 1

## B: cámara según los referentes (valores por defecto de RaceCamera3D). A: la cámara anterior, alta y lejana.
func _apply_camera() -> void:
	camera.height = 3.6 if centered else 6.8
	camera.follow_distance = 5.6 if centered else 10.6
	camera.look_ahead = 4.0 if centered else 9.8
	camera.look_height = 0.6 if centered else 0.40
	camera.base_fov = 58.0 if centered else 46.5
	camera.speed_fov_gain = 8.0 if centered else 9.0
	camera.drift_follow_gain = 0.025 if centered else 0.075
	camera.drift_follow_limit = 0.35 if centered else 1.05
	camera.drift_look_gain = 0.08 if centered else 0.26
	camera.drift_look_limit = 0.85 if centered else 3.0
	camera.max_camera_roll_deg = 0.75 if centered else 2.4

func _spawn(d: float) -> void:
	distance = clampf(d, 5.0, route.stage_length()-5.0)
	_stream(distance, true)
	player.global_transform = route.spawn_transform(distance, player.ride_height)
	player.rotation.x = 0.0
	player.rotation.z = 0.0
	player.reset_dynamics()
	var forward := -player.global_transform.basis.z.normalized()
	camera.global_position = player.global_position + Vector3.UP * camera.height - forward * camera.follow_distance
	camera._smoothed_target = player.global_position + forward * camera.look_ahead
	camera._smoothed_roll = 0.0
	camera.look_at(camera._smoothed_target, Vector3.UP)

## Coloca los rivales escalonados por delante del jugador, alternando carril.
func _spawn_rivals() -> void:
	var styles := ["smooth", "balanced", "late_braker", "drifter", "aggressive"]
	for i in range(RIVAL_COUNT):
		var ai: AIRacer3D
		if i < rivals.size():
			ai = rivals[i]
		else:
			ai = AIRacer3D.new()
			ai.name = "Rival%d" % (i + 1)
			ai.track = route
			ai.speed_mps = 22.0 + float(i) * 0.8
			ai.driver_skill = clampf(0.82 + float(i) * 0.03, 0.0, 1.0)
			ai.aggression = clampf(0.38 + float(i) * 0.12, 0.0, 1.0)
			ai.driving_style = styles[i]
			ai.line_phase = float(i) * 1.37
			ai.lane_offset = 0.9 if i % 2 == 0 else -0.9
			add_child(ai)
			VehiclePresenter3D.attach(ai, ai.state, VehicleLiveries.rival(i), route)
			rivals.append(ai)
		var d := clampf(distance + RIVAL_GAP * float(i + 1), 5.0, route.stage_length() - 5.0)
		ai.progress_ratio = d / route.get_length()
		var spawn := route.spawn_transform(d, ai.ride_height)
		spawn.origin += spawn.basis.x * ai.lane_offset
		ai.global_transform = spawn
		ai.reset_dynamics()

func _segment_at(d: float) -> int:
	for s: Dictionary in route.data.segments:
		if d <= float(s.end):
			return int(s.index)
	return world.segment_count()-1

## Construye los tramos alrededor de d. Con immediate (salida, teletransportes) o antes de
## preparar los hilos, los construye al momento. Si no, calcula sus mallas en segundo
## plano (RallyWorld3D.prepare_segment) y _pump_segments() los monta uno por fotograma.
func _stream(d: float, immediate := false) -> void:
	var index := _segment_at(d)
	_stream_from = maxi(0, index - 1)
	_stream_to = mini(world.segment_count() - 1, index + 2)
	for s: int in range(_stream_from, _stream_to + 1):
		if built.has(s):
			continue
		if immediate or not _threads_ready:
			_finish_segment(s, _take_or_build(s))
		elif not _seg_tasks.has(s) and not _seg_ready.has(s):
			_start_segment_task(s)
	for s: int in built.keys():
		if s < _stream_from or s > _stream_to:
			world.free_segment(s)
			built.erase(s)
			safety_counts.erase(s)
			event_counts.erase(s)
	for s: int in _seg_ready.keys():
		if s < _stream_from or s > _stream_to:
			_seg_ready.erase(s)

## Decoración, barreras y evento del tramo: baratos (menos de 20 ms), en el hilo principal.
func _finish_segment(s: int, node: Node3D) -> void:
	_decorate(node, s)
	_decorate_safety(node, s)
	event_counts[s] = EVENT_DRESSING.build(route, node, s)
	built[s] = true

## Lo ya calculado en segundo plano, si está; si no, lo construye al momento.
func _take_or_build(s: int) -> Node3D:
	if _seg_tasks.has(s):
		WorkerThreadPool.wait_for_task_completion(int(_seg_tasks[s]))
		_seg_tasks.erase(s)
		_collect_segments()
	if _seg_ready.has(s):
		var prepared: Dictionary = _seg_ready[s]
		_seg_ready.erase(s)
		return world.commit_segment(prepared)
	return world.build_segment(s)

func _start_segment_task(s: int) -> void:
	var task := func() -> void:
		var prepared: Dictionary = world.prepare_segment(s)
		_seg_mutex.lock()
		_seg_inbox.append(prepared)
		_seg_mutex.unlock()
	_seg_tasks[s] = WorkerThreadPool.add_task(task, false, "Valle Andino tramo %d" % s)

func _collect_segments() -> void:
	_seg_mutex.lock()
	var arrived := _seg_inbox.duplicate()
	_seg_inbox.clear()
	_seg_mutex.unlock()
	for prepared: Dictionary in arrived:
		var s := int(prepared.index)
		if not built.has(s) and s >= _stream_from and s <= _stream_to:
			_seg_ready[s] = prepared
	for s: int in _seg_tasks.keys():
		var id := int(_seg_tasks[s])
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_seg_tasks.erase(s)

## Cada fotograma: recoge lo calculado y monta como mucho un tramo, el más cercano.
## Si el jugador ya está en un tramo sin montar, lo termina al momento.
func _pump_segments() -> void:
	if not _threads_ready:
		return
	_collect_segments()
	var current := _segment_at(distance)
	if not built.has(current) and current >= _stream_from and current <= _stream_to:
		_finish_segment(current, _take_or_build(current))
		return
	if _seg_ready.is_empty():
		return
	var best := -1
	for s: int in _seg_ready.keys():
		if best < 0 or absi(s - current) < absi(best - current):
			best = s
	var prepared: Dictionary = _seg_ready[best]
	_seg_ready.erase(best)
	if not built.has(best):
		_finish_segment(best, world.commit_segment(prepared))

## Ningún hilo puede seguir usando la ruta cuando se cierra la escena.
func _exit_tree() -> void:
	for id in _seg_tasks.values():
		WorkerThreadPool.wait_for_task_completion(int(id))
	_seg_tasks.clear()
	_seg_ready.clear()
	_seg_inbox.clear()

func _load_art_catalogs() -> void:
	for family: String in ["architecture","vegetation","natural","infrastructure"]:
		var path := ROOT+family+"/catalog.json"
		if not FileAccess.file_exists(path):
			catalogs.clear()
			return
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for a: Dictionary in data.assets:
			for lod: Dictionary in a.lods:
				if not FileAccess.file_exists(str(lod.file)):
					catalogs.clear()
					return
			catalogs[a.name] = a
	full_art = catalogs.size() == 24
	print("VALLE_ART_MODE full=",full_art," models=",catalogs.size())

func _decorate(node: Node3D, index: int) -> void:
	if full_art:
		decorate(node,index)
		return

	# Internal procedural placeholder scenery; no unverified external models.
	if tree_mesh == null:
		var mesh := SphereMesh.new()
		mesh.radial_segments = 7
		mesh.rings = 4
		mesh.radius = 1.0
		mesh.height = 2.8
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#416746")
		mat.roughness = 1.0
		mesh.material = mat
		tree_mesh = mesh
	var seg: Dictionary = route.data.segments[index]
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = 55129 + index
	var transforms: Array[Transform3D] = []
	for step in range(int(seg.start)+15,int(seg.end)-15,18):
		var frame := route.data.sample_at(float(step))
		if (int(frame.flags) & (RallyRouteData.FLAG_BRIDGE | RallyRouteData.FLAG_TUNNEL)) != 0:
			continue
		for side: float in [-1.0,1.0]:
			var right: Vector3 = frame.right
			var p: Vector3 = frame.point
			p += right * side * (float(frame.width)*0.5 + 8.0 + local_rng.randf_range(0.0,12.0))
			if route.is_on_track(p, 4.0):
				continue
			p.y = route.terrain_height(p) + 2.0
			var scale := local_rng.randf_range(1.0,2.0)
			transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(scale,scale,scale)),p))
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = tree_mesh
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i,transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	node.add_child(instance)

func _process(delta: float) -> void:
	if loading or not is_instance_valid(player):
		return
	check_time += delta
	_pump_segments()
	if race_state:
		stage_time += delta
		race_state.current_lap_time = stage_time
	if check_time >= 0.2:
		check_time = 0.0
		distance = route.distance_at(player.global_position,distance)
		_stream(distance)
		if full_art:
			update_lods()
		_update_hud()
	# La línea de estado aparece cuando se desvanece la ayuda de controles del HUD.
	label.visible = stage_time > RaceHUD.CONTROLS_VISIBLE_SECONDS + 1.0
	if not smoke:
		var sector := route.data.sector_at(distance)
		label.text = "%s  ·  Cámara %s  ·  %s  ·  Arte: %s  ·  C/P/F1–F6/R/N  ·  ESC salir" % [sector.name,"B referentes" if centered else "A anterior","AUTO" if player.autopilot_enabled else "MANUAL","24 modelos originales" if full_art else "paquete no instalado"]

func _unhandled_key_input(event: InputEvent) -> void:
	if loading or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_C:
			centered = not centered
			_apply_camera()
		KEY_P:
			player.autopilot_enabled = not player.autopilot_enabled
		KEY_R:
			_spawn(distance)
		KEY_N:
			_spawn_rivals()
		KEY_ESCAPE:
			get_tree().quit()
		_:
			if event.physical_keycode >= KEY_F1 and event.physical_keycode <= KEY_F6:
				var idx := int(event.physical_keycode - KEY_F1)
				_spawn(float(route.data.sectors[idx].start)+5.0)

func _smoke() -> void:
	player.input_enabled = false
	for i in range(route.data.sectors.size()):
		var d := float(route.data.sectors[i].start)+5.0
		_spawn(d)
		await get_tree().physics_frame
		assert(absf(route.distance_at(player.global_position,d)-d)<2.0)
		assert(built.has(_segment_at(d)))
		assert(safety_counts.has(_segment_at(d)))
		print("VALLE_SECTOR_OK ",i+1," ",d," safety=",safety_counts[_segment_at(d)])
	_spawn(route.stage_length()-5.0)
	assert(built.has(world.segment_count()-1))
	assert(int(event_counts[world.segment_count()-1].gates)==1)
	# Verify actual registered barrier geometry on a protected segment.
	_spawn(10310.0)
	await get_tree().physics_frame
	var safety_total := 0
	for segment: int in built:
		safety_total += int(safety_counts[segment].colliders)
	assert(safety_total > 0)
	print("VALLE_SAFETY_OK colliders=", safety_total)
	_spawn(5.0)
	assert(int(event_counts[0].gates)==1)
	assert(int(event_counts[0].service)==1)
	centered = false
	_apply_camera()
	assert(is_equal_approx(camera.drift_follow_limit,1.05))
	centered = true
	_apply_camera()
	assert(is_equal_approx(camera.drift_follow_limit,0.35))
	player.input_enabled = true
	var start := player.global_position
	Input.action_press("accelerate")
	for i in range(180):
		await get_tree().physics_frame
	Input.action_release("accelerate")
	assert(player.global_position.distance_to(start)>2.0)
	print("HGE_VALLE_PLAYTEST_OK distance_moved=",player.global_position.distance_to(start)," full_art=",full_art)
	get_tree().quit()

func mesh_for(asset: String,lod: int) -> Mesh:
	var key := "%s:%d" % [asset,lod]
	if meshes.has(key):
		return meshes[key]
	var path: String = catalogs[asset].lods[lod].file
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path,state)!=OK:
		return null
	var obj := doc.generate_scene(state)
	var children := obj.find_children("*","MeshInstance3D",true,false)
	if children.is_empty():
		obj.free()
		return null
	var mi := children[0] as MeshInstance3D
	var result := mi.mesh
	obj.free()
	meshes[key] = result
	return result

func decorate(parent: Node3D,idx: int) -> void:
	var seg: Dictionary = route.data.segments[idx]
	var groups := {}
	occupied.clear()
	rng.seed = 198421+idx*137
	var d := float(seg.start)+8.0
	while d < float(seg.end)-8.0:
		var f := route.data.sample_at(d)
		var sector := int(f.sector)
		if (int(f.flags)&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL))!=0:
			d += 12.0
			continue
		for side: int in [-1,1]:
			var cliff := RallyRouteData.FLAG_CLIFF_LEFT if side<0 else RallyRouteData.FLAG_CLIFF_RIGHT
			if (int(f.flags)&cliff)!=0:
				continue
			match sector:
				1:
					if int(d/8.0)%5!=0:
						var building := "town_shop_ochre" if rng.randf()<0.25 else "town_house_teal"
						if idx==0 and d>95.0 and d<104.0 and side==1:
							building="town_church"
						place(groups,f,side,building,6.7,1,1.0,true)
					place(groups,f,side,"broad_tree",18.0+rng.randf_range(0.0,8.0),2,0.9,false)
				2:
					for off in [4.0,6.8,9.6,12.4,15.2,18.0,20.8]:
						place(groups,f,side,"coffee_bush",off,2,rng.randf_range(0.85,1.15),false)
					if rng.randf()<0.5:
						place(groups,f,side,"plantain",21.0,2,1.0,false)
					if rng.randf()<0.25:
						place(groups,f,side,"wax_palm",26.0,2,1.0,false)
					if int(d/12.0)%12==0:
						place(groups,f,side,"coffee_finca_two_story",11.0,1,1.0,true)
				3:
					place(groups,f,side,"moss_boulder",6.0+rng.randf_range(0.0,7.0),2,1.0,false)
					place(groups,f,side,"cloud_tree",20.0+rng.randf_range(0.0,12.0),2,1.0,false)
					place(groups,f,side,"fern",4.0,2,1.0,false)
				4:
					place(groups,f,side,"frailejon",4.5,2,1.0,false)
					place(groups,f,side,"tussock_grass",8.0,2,1.0,false)
					place(groups,f,side,"moss_boulder",14.0,2,1.0,false)
				5:
					place(groups,f,side,"rock_outcrop",16.0,2,1.0,false)
					place(groups,f,side,"fern",5.0,2,1.0,false)
					place(groups,f,side,"river_boulder_cluster",10.0,2,1.0,false)
				6:
					for off in [9.0,20.0,34.0]:
						var tree := "cloud_tree" if rng.randf()<0.6 else "broad_tree"
						place(groups,f,side,tree,off,2,rng.randf_range(0.8,1.15),false)
					place(groups,f,side,"fern",4.0,2,1.0,false)
		d += 8.0 if sector==1 else (3.0 if sector==2 else 10.0)
	var total := 0
	for key: String in groups:
		var parts := key.split(":")
		var mesh := mesh_for(parts[0],2)
		if mesh==null:
			continue
		var transforms: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i,transforms[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = parts[0]+"_"+parts[2]
		mi.set_meta("asset",parts[0])
		mi.set_meta("lod",2)
		var center := Vector3.ZERO
		for tr: Transform3D in transforms:
			center += tr.origin
		mi.set_meta("center",center/float(transforms.size()))
		mi.multimesh = mm
		parent.add_child(mi)
		total += transforms.size()
	print("DECORATED ",idx," instances=",total," batches=",groups.size())

func place(groups: Dictionary,f: Dictionary,side: int,asset: String,offset: float,lod: int,scale: float,face_road: bool) -> void:
	var a: Dictionary = catalogs[asset]
	var dims: Array = a.dimensions_m_xyz
	var radius := maxf(float(dims[0]),float(dims[2]))*scale*0.52
	var right: Vector3 = f.right
	right = Vector3(right.x,0,right.z).normalized()
	var pos: Vector3 = f.point
	pos += right*float(side)*(float(f.width)*0.5+RallyRoute.SHOULDER+offset)
	# Conservative exclusion around every nearby road sample, including other bends.
	for i in route.data.samples_near(pos.x,pos.z,radius+15.0):
		var q: Vector3 = route.data.positions[i]
		if Vector2(pos.x-q.x,pos.z-q.z).length()<float(route.data.widths[i])*0.5+RallyRoute.SHOULDER+radius+1.0:
			return
	for ev: Dictionary in route.data.events:
		if str(ev.type)=="spectators" and float(f.distance)>=float(ev.start)-5.0 and float(f.distance)<=float(ev.end)+5.0 and offset<14.0:
			return
	for pf: Dictionary in route.terrain.platforms:
		if str(pf.name) not in ["parque_asistencia_salida","parque_cerrado_meta"]:
			continue
		var delta := Vector2(pos.x,pos.z)-(pf.center as Vector2)
		var axis: Vector2 = pf.axis
		if absf(delta.dot(axis))<float(pf.half_along)+radius and absf(delta.dot(Vector2(-axis.y,axis.x)))<float(pf.half_across)+radius:
			return
	pos.y = route.terrain_height(pos)
	var slope := maxf(absf(route.terrain_height(pos+Vector3(radius,0,0))-pos.y),absf(route.terrain_height(pos+Vector3(0,0,radius))-pos.y))
	if slope > maxf(0.45,radius*(0.35 if face_road else 0.85)):
		return
	for o: Vector4 in occupied:
		if Vector2(o.x-pos.x,o.z-pos.z).length() < (o.w+radius)*0.8:
			return
	occupied.append(Vector4(pos.x,pos.y,pos.z,radius))
	var yaw := rng.randf_range(-PI,PI)
	if face_road:
		var toward := -right*float(side)
		yaw = atan2(-toward.x,-toward.z)
	var basis := Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale)
	var key := "%s:%d:%d" % [asset,lod,int(float(f.distance)/40.0)]
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(basis,pos))

func update_lods() -> void:
	for idx: int in built:
		var seg := world.build_segment(idx)
		for child in seg.get_children():
			if not child is MultiMeshInstance3D or not child.has_meta("asset"):
				continue
			var mi := child as MultiMeshInstance3D
			var center: Vector3 = mi.get_meta("center")
			var dist := camera.position.distance_to(center)
			var lod := 0 if dist<45.0 else (1 if dist<125.0 else 2)
			if lod!=int(mi.get_meta("lod")):
				var mesh := mesh_for(str(mi.get_meta("asset")),lod)
				if mesh!=null:
					mi.multimesh.mesh = mesh
					mi.set_meta("lod",lod)

# Experimental scene integration: the route flags determine protection on each side.
# Existing bridge parapets and tunnel walls retain their geometry; only add collision.
# World segments own these nodes, so their meshes and collision shapes stream together.
func _safety_edge(f: Dictionary, side: float, extra: float) -> Vector3:
	var right: Vector3 = f.right
	var flat := Vector3(right.x, 0.0, right.z).normalized()
	var offset := float(f.width)*0.5 + RallyRoute.SHOULDER + extra
	var p: Vector3 = f.point
	p += flat * side * offset
	p.y += right.y / maxf(0.001, Vector2(right.x,right.z).length()) * side * offset
	return p

func _safety_kind(f: Dictionary, side: float) -> String:
	var flags := int(f.flags)
	if flags & RallyRouteData.FLAG_BRIDGE:
		return "bridge"
	if flags & RallyRouteData.FLAG_TUNNEL:
		return "tunnel"
	var wall := RallyRouteData.FLAG_WALL_LEFT if side < 0 else RallyRouteData.FLAG_WALL_RIGHT
	var guard := RallyRouteData.FLAG_GUARD_LEFT if side < 0 else RallyRouteData.FLAG_GUARD_RIGHT
	var cliff := RallyRouteData.FLAG_CLIFF_LEFT if side < 0 else RallyRouteData.FLAG_CLIFF_RIGHT
	if flags & (guard | cliff):
		return "guardrail_4m"
	if flags & wall:
		return "stone_wall_4m"
	return ""

func _safety_box(body: StaticBody3D, center: Vector3, tangent: Vector3, length: float, width: float, height: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(width,height,length+0.12)
	var node := CollisionShape3D.new()
	node.shape = shape
	var lateral := tangent.cross(Vector3.UP).normalized()
	var up := lateral.cross(tangent).normalized()
	node.transform = Transform3D(Basis(lateral,up,-tangent).orthonormalized(),center+up*height*0.5)
	body.add_child(node)

func _safety_visual(groups: Dictionary, asset: String, tr: Transform3D, d: float) -> void:
	var key := "%s:%d" % [asset,int(d/40.0)]
	if not groups.has(key):
		groups[key] = []
	groups[key].append(tr)

func _safety_mesh(asset: String) -> Mesh:
	if full_art:
		return mesh_for(asset,2)
	if fallback_safety_meshes.has(asset):
		return fallback_safety_meshes[asset]
	# Fallback only for solid protections, so the collider is never invisible.
	var m := BoxMesh.new()
	m.size = Vector3(4.0,1.25,0.42) if asset=="guardrail_4m" else Vector3(4.0,2.0,0.75)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#aeb9bb") if asset=="guardrail_4m" else Color("#827d70")
	mat.roughness = 0.8
	m.material = mat
	fallback_safety_meshes[asset] = m
	return m

func _decorate_safety(parent: Node3D, idx: int) -> void:
	var seg: Dictionary = route.data.segments[idx]
	var body := StaticBody3D.new()
	body.name = "RouteProtection"
	parent.add_child(body)
	var groups := {}
	var d := float(seg.start)
	var total := 0
	while d < float(seg.end)-0.01:
		var end := minf(d+4.0,float(seg.end))
		var mid := (d+end)*0.5
		var f := route.data.sample_at(mid)
		var fa := route.data.sample_at(d)
		var fb := route.data.sample_at(end)
		for side: float in [-1.0,1.0]:
			var kind := _safety_kind(f,side)
			if kind.is_empty():
				continue
			var extra := -0.15 if kind=="bridge" else (0.40 if kind=="tunnel" else 0.90)
			var offset := float(f.width)*0.5+RallyRoute.SHOULDER+extra
			if kind!="bridge" and kind!="tunnel" and route.barrier_conflicts(f,side,offset,mid):
				continue
			var a := _safety_edge(fa,side,extra)
			var b := _safety_edge(fb,side,extra)
			var tangent := (b-a).normalized()
			var center := (a+b)*0.5
			var length := a.distance_to(b)
			if length<0.05 or absf(tangent.y)>0.8:
				continue
			var width := 0.30 if kind=="bridge" else (0.45 if kind=="tunnel" else (0.50 if kind=="guardrail_4m" else 0.85))
			var height := 0.95 if kind=="bridge" else (4.6 if kind=="tunnel" else (1.25 if kind=="guardrail_4m" else 2.0))
			if kind=="guardrail_4m" or kind=="stone_wall_4m":
				var z := tangent.cross(Vector3.UP).normalized()
				var up := z.cross(tangent).normalized()
				var visual_center := center
				if not full_art:
					visual_center += up*height*0.5
				var basis := Basis(tangent,up,z).orthonormalized().scaled_local(Vector3(length/4.0,1.0,1.0))
				_safety_visual(groups,kind,Transform3D(basis,visual_center),mid)
			_safety_box(body,center,tangent,length,width,height)
			total += 1
		d = end
	# Rural accessories are visual only, and avoid road protection and tunnel/bridge sections.
	if full_art:
		var first := ceilf(float(seg.start)/4.0)*4.0
		d = first
		while d < float(seg.end):
			var f := route.data.sample_at(d)
			var sector := int(f.sector)
			var right: Vector3 = f.right
			var flat_right := Vector3(right.x,0,right.z).normalized()
			var forward: Vector3 = f.forward
			var flat_forward := Vector3(forward.x,0,forward.z).normalized()
			for side: float in [-1.0,1.0]:
				if not _safety_kind(f,side).is_empty():
					continue
				var asset := ""
				var extra := 3.0
				if (sector==2 or sector==6) and int(d/4.0)%24<10:
					asset = "rural_fence_4m"
					extra = 2.0
				if side==1.0 and (sector==1 or sector==2) and int(d/4.0)%16==0:
					asset = "utility_pole"
					extra = 3.8
				if side==1.0 and int(d/4.0)%12==0 and absf(float(route.data.sample_at(d+24.0).curvature))>0.018:
					asset = "curve_warning"
					extra = 1.8
				if asset.is_empty():
					continue
				var pos := _safety_edge(f,side,extra)
				if route.barrier_conflicts(f,side,float(f.width)*0.5+RallyRoute.SHOULDER+extra,d):
					continue
				pos.y = route.terrain_height(pos)
				var basis := Basis(flat_forward,Vector3.UP,flat_forward.cross(Vector3.UP)).orthonormalized() if asset=="rural_fence_4m" else Basis(flat_right,Vector3.UP,-flat_forward).orthonormalized()
				_safety_visual(groups,asset,Transform3D(basis,pos),d)
			d += 4.0
	var instances := 0
	for key: String in groups:
		var asset := key.split(":")[0]
		var mesh := _safety_mesh(asset)
		if mesh==null:
			push_error("Missing safety mesh "+asset)
			continue
		var transforms: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		var center := Vector3.ZERO
		for i in range(transforms.size()):
			mm.set_instance_transform(i,transforms[i])
			center += (transforms[i] as Transform3D).origin
		var mi := MultiMeshInstance3D.new()
		mi.name = "Safety_"+key.replace(":","_")
		mi.multimesh = mm
		if full_art:
			mi.set_meta("asset",asset)
			mi.set_meta("lod",2)
			mi.set_meta("center",center/float(transforms.size()))
		parent.add_child(mi)
		instances += transforms.size()
	safety_counts[idx] = {"colliders":total,"instances":instances}
	print("VALLE_PROTECTION ",idx," colliders=",total," models=",instances)
