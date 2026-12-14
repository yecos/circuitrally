extends Node3D
## Experimental free drive. Uses existing gameplay and road height contracts.
var route: RallyRoute
var world: RallyWorld3D
var player: ArcadeCarController3D
var camera: RaceCamera3D
var speed_effect: SpeedEffect3D
const HUD = preload("res://presentation/ui/valle_hud.gd")
var label: HUD
const ART_PROFILE = preload("res://presentation/tracks/rally/rally_art_profile.gd")
var art_profile = ART_PROFILE.new()
enum View { CLOSE, CHASE, HIGH }
const CAMERA_NAMES := ["Cerca","Seguimiento","Alta"]
var view := View.CLOSE
var distance := 5.0
var built := {}
var check_time := 0.0
var tree_mesh: Mesh
const ROOT := "res://assets/" + "rally/valle_andino/" # Optional private pack, validated at runtime.
var catalogs := {}
var meshes := {}
var occupied := {}
var occupied_max_radius := 0.0
var rng := RandomNumberGenerator.new()
var full_art := false
var smoke := false
var smoke_time := 0.0
var smoke_start := Vector3.ZERO
const EVENT_DRESSING = preload("res://presentation/tracks/rally/rally_event_dressing.gd")
var event_counts := {}
const TOWN_ART = preload("res://presentation/tracks/rally/rally_town_art.gd")
const WATER_FEATURES = preload("res://presentation/tracks/rally/rally_water_features.gd")
const NATURE_MODELS = preload("res://presentation/tracks/rally/rally_nature_models.gd")
const VERGE_ART = preload("res://presentation/tracks/rally/rally_verge_art.gd")
var safety_counts := {}
var fallback_safety_meshes := {}
var quality_high := false
var hud_time := 0.0
var brake_glow: Array[OmniLight3D] = []
var frame_peak := 0.0
var frame_report := 0.0
var last_sky_distance := -10000.0
## Rivales con los otros modelos GT: las libreas de rival eligen GT-R2, GT-R3 y GT-R4.
const RIVAL_COUNT := 5
const RIVAL_GAP := 30.0
var rivals: Array[AIRacer3D] = []
var hud: RaceHUD
var copilot: RallyCopilotHud
var copilot_voice: CopilotVoice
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
const LoadingView := preload("res://presentation/ui/valle_loading.gd")
var _loading_view: LoadingView
## Fotogramas que se dibujan detrás de la pantalla de carga para compilar los materiales.
const WARMUP_FRAMES := 30
## Streaming de tramos en segundo plano: un hilo calcula las mallas y la decoración.
var _threads_ready := false
var _seg_tasks := {}
var _seg_builders := {}
var _seg_ready := {}
var _seg_inbox: Array = []
var _seg_mutex := Mutex.new()
var _stream_from := 0
var _stream_to := -1
## H alterna los instrumentos: carrera (daño y posición), Valle y ninguno.
enum Instruments { RACE, VALLE, NONE }
var instruments := Instruments.RACE

# Detached route adapter: geometry routines use only immutable data in world coordinates.
class BuildRoute extends RallyRoute:
	func terrain_height(p: Vector3) -> float:
		return terrain.height_at(p.x,p.z)
	func is_on_track(p: Vector3,extra_margin: float=0.0) -> bool:
		var d := data.closest_distance(p,-1.0)
		var f := data.sample_at(d)
		return absf(p.y-(f.point as Vector3).y)<=12.0 and absf(data.lateral_offset(p,d))<=float(f.width)*0.5+extra_margin

func _ready() -> void:
	InputActions.register_defaults()
	smoke = OS.get_cmdline_user_args().has("smoke")
	if DisplayServer.get_name() != "headless":
		get_viewport().msaa_3d = Viewport.MSAA_2X
	_build_loading_screen()
	call_deferred("_load_stage")

## Construye la escena por pasos con la pantalla de carga delante, precarga los coches GT
## y calienta los gráficos antes de empezar, para que la carrera no dé tirones.
func _load_stage() -> void:
	await _loading_step("Preparando la ruta", 0.04)
	var rig := LightingRig3D.new()
	add_child(rig)
	art_profile.attach(rig)
	_apply_quality()
	route = RallyRoute.new()
	add_child(route)
	world = RallyWorld3D.attach(route)
	# El arte propio de Valle sustituye al catálogo provisional (RALLY-08).
	world.with_props = false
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
	var presenter := VehiclePresenter3D.attach(player, player.state, Color("#ef4052"), route)
	# The GT candidate already has baked headlights/taillights. Hide the
	# temporary floating rectangular light markers for this daytime art test.
	if presenter._visual.has_meta("gt_art_candidate"):
		_finish_body(presenter._visual)
		# Local spill on the baked lenses. No floating emissive rectangles.
		for side: float in [-1.0, 1.0]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(side*0.54,0.49,1.68)
			lamp.light_color = Color("#ff2812")
			lamp.omni_range = 0.53
			lamp.omni_attenuation = 0.8
			lamp.shadow_enabled = false
			lamp.visible = false
			presenter._visual.add_child(lamp)
			lamp.position /= presenter._visual.scale
			brake_glow.append(lamp)
		for marker in presenter._visual_detail_rig.get_children():
			if marker is MeshInstance3D:
				marker.hide()
	camera = RaceCamera3D.new()
	camera.target = player
	camera.state = player.state
	camera.far = 12000.0
	add_child(camera)
	speed_effect = SpeedEffect3D.new()
	speed_effect.state = player.state
	speed_effect.target = player
	speed_effect.camera = camera
	add_child(speed_effect)
	_apply_camera()
	var ui := CanvasLayer.new()
	ui.layer = 21
	add_child(ui)
	label = HUD.new()
	label.data = route.data
	label.state = player.state
	ui.add_child(label)
	_spawn(5.0)
	_spawn_rivals()
	_build_hud()
	_apply_instruments()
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
	_loading_view = LoadingView.new()
	_loading_layer.add_child(_loading_view)

## Muestra el paso y deja que se dibuje antes de hacer el trabajo pesado.
func _loading_step(text: String, progress: float) -> void:
	_loading_view.set_step(text, progress)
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
	hud.controls_text = "W/S CONDUCIR  ·  A/D GIRAR  ·  ESPACIO FRENO DE MANO  ·  SHIFT TURBO  ·  X VOLVER A LA PISTA  ·  C CÁMARA  ·  H HUD  ·  M COPILOTO  ·  P PILOTO  ·  F1–F6 SECTOR  ·  R RECUPERAR"
	add_child(hud)
	_build_copilot()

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

func _apply_instruments() -> void:
	hud.visible = instruments == Instruments.RACE
	label.visible = instruments == Instruments.VALLE
	if label.visible:
		label.locate(distance)

func _apply_camera() -> void:
	var centered := view != View.HIGH
	var close := view == View.CLOSE
	camera.lock_translation = close
	camera.reset_anchor(player.global_position)
	camera.speed_look_gain = 0.85 if close else 2.8
	camera.speed_fov_gain = 11.0 if close else 14.0
	camera.drift_fov_gain = 1.2 if close else 2.4
	camera.position_smoothing = 10.0 if close else 6.4
	camera.target_smoothing = 11.5 if close else 8.2
	camera.acceleration_pull_gain = 0.13 if close else 0.52
	camera.brake_push_gain = 0.12 if close else 0.85
	camera.height = 2.75 if centered else 6.8
	camera.follow_distance = 6.35 if centered else 10.6
	camera.look_ahead = 4.65 if centered else 9.8
	camera.base_fov = 47.0 if centered else 46.5
	camera.drift_follow_gain = 0.025 if centered else 0.075
	camera.drift_follow_limit = 0.35 if centered else 1.05
	camera.drift_look_gain = 0.08 if centered else 0.26
	camera.drift_look_limit = 0.85 if centered else 3.0
	camera.max_camera_roll_deg = 0.75 if centered else 2.4
	camera.look_height = 0.4
	camera.speed_shake_strength=0.015 if centered else 0.055
	camera.offroad_shake_strength=0.045 if centered else 0.13
	if close:
		camera.height = 1.98
		camera.follow_distance = 4.65
		camera.look_ahead = 2.98
		camera.base_fov = 50.0
		camera.drift_follow_limit = 0.22
		camera.drift_look_limit = 0.46
		camera.max_camera_roll_deg = 0.55
		camera.speed_shake_strength = 0.008

func _spawn(d: float) -> void:
	distance = clampf(d, 5.0, route.stage_length()-5.0)
	label.locate(distance)
	art_profile.apply(route.data,distance)
	last_sky_distance=distance
	_stream(distance,true)
	player.global_transform = route.spawn_transform(distance, player.ride_height)
	player.rotation.x = 0.0
	player.rotation.z = 0.0
	player.reset_dynamics()
	var forward := -player.global_transform.basis.z.normalized()
	camera.reset_anchor(player.global_position)
	camera.fov = camera.base_fov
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

func _warm_segment_meshes(node: Node3D) -> void:
	if not full_art:
		return
	var assets := {}
	for child in node.get_children():
		if child.has_meta("asset"):
			assets[str(child.get_meta("asset"))]=true
	for asset: String in assets:
		for lod in range(3):
			mesh_for(asset,lod)

## Construye los tramos alrededor de d. Con immediate (salida, teletransportes) o antes de
## preparar los hilos, los construye al momento. Si no, calcula sus mallas en segundo
## plano (RallyWorld3D.prepare_segment) y _pump_segments() los monta uno por fotograma.
func _stream(d: float, immediate := false) -> void:
	var index := _segment_at(d)
	_stream_from = maxi(0, index - 1)
	_stream_to = mini(world.segment_count() - 1, index + 2)
	if immediate:
		_wait_for_tasks()
	# Primero el tramo actual y los de delante.
	for s: int in [index, index + 1, index + 2, index - 1]:
		if s < _stream_from or s > _stream_to or built.has(s):
			continue
		if immediate or smoke or not _threads_ready or OS.get_cmdline_user_args().has("sync-stream"):
			_take_segment(s)
		elif _seg_tasks.is_empty() and not _seg_ready.has(s):
			_start_segment_task(s)
	for s: int in built.keys():
		if s < _stream_from or s > _stream_to:
			world.free_segment(s)
			built.erase(s)
			safety_counts.erase(s)
			event_counts.erase(s)
	for s: int in _seg_ready.keys():
		if s < _stream_from or s > _stream_to:
			_discard_ready(s)

## Decoración V16 de un tramo: vegetación, barreras, agua, evento, arcenes y pueblo.
func _decorate_segment(node: Node3D, s: int) -> void:
	_decorate(node, s)
	_decorate_safety(node, s)
	WATER_FEATURES.build(route, node, s)
	event_counts[s] = EVENT_DRESSING.build(route, node, s)
	VERGE_ART.build(route, node, s)
	if full_art and s < 3:
		TOWN_ART.build(route, node, s, mesh_for)

## Monta un tramo. decor es lo que ya decoró el hilo; sin él, decora aquí.
func _finish_segment(s: int, node: Node3D, decor: Dictionary = {}) -> void:
	if decor.is_empty():
		_decorate_segment(node, s)
		_warm_segment_meshes(node)
	else:
		var holder: Node3D = decor.node
		for child in holder.get_children():
			holder.remove_child(child)
			node.add_child(child)
		holder.free()
		safety_counts[s] = decor.safety
		event_counts[s] = decor.event
	built[s] = true

## Lo ya calculado en segundo plano, si está; si no, lo construye al momento.
func _take_segment(s: int) -> void:
	if _seg_tasks.has(s):
		WorkerThreadPool.wait_for_task_completion(int(_seg_tasks[s]))
		_seg_tasks.erase(s)
		_collect_segments()
	if _seg_ready.has(s):
		_commit_ready(s)
	else:
		_finish_segment(s, world.build_segment(s))

func _commit_ready(s: int) -> void:
	var prepared: Dictionary = _seg_ready[s]
	_seg_ready.erase(s)
	_finish_segment(s, world.commit_segment(prepared), prepared.decor)

## El constructor es una copia suelta de la escena: el hilo nunca toca el árbol activo.
func _start_segment_task(s: int) -> void:
	var adapter := BuildRoute.new()
	adapter.data = route.data
	adapter.terrain = route.terrain
	var builder: Node3D = get_script().new()
	builder.route = adapter
	builder.full_art = full_art
	builder.catalogs = catalogs
	builder.meshes = meshes.duplicate()
	_seg_builders[s] = builder
	var task := func() -> void:
		var prepared: Dictionary = world.prepare_segment(s)
		prepared["decor"] = builder._build_decor(s)
		_seg_mutex.lock()
		_seg_inbox.append(prepared)
		_seg_mutex.unlock()
	_seg_tasks[s] = WorkerThreadPool.add_task(task, false, "Valle Andino tramo %d" % s)

func _build_decor(s: int) -> Dictionary:
	var holder := Node3D.new()
	_decorate_segment(holder, s)
	_warm_segment_meshes(holder)
	return {"node": holder, "safety": safety_counts[s], "event": event_counts[s], "meshes": meshes}

func _collect_segments() -> void:
	_seg_mutex.lock()
	var arrived := _seg_inbox.duplicate()
	_seg_inbox.clear()
	_seg_mutex.unlock()
	for prepared: Dictionary in arrived:
		var s := int(prepared.index)
		var builder: Node3D = _seg_builders[s]
		_seg_builders.erase(s)
		meshes.merge(prepared.decor.meshes)
		builder.route.free()
		builder.free()
		if not built.has(s) and s >= _stream_from and s <= _stream_to:
			_seg_ready[s] = prepared
		else:
			prepared.decor.node.free()
	for s: int in _seg_tasks.keys():
		var id := int(_seg_tasks[s])
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_seg_tasks.erase(s)

func _wait_for_tasks() -> void:
	for id in _seg_tasks.values():
		WorkerThreadPool.wait_for_task_completion(int(id))
	_seg_tasks.clear()
	_collect_segments()

func _discard_ready(s: int) -> void:
	_seg_ready[s].decor.node.free()
	_seg_ready.erase(s)

## Cada fotograma: recoge lo calculado y monta como mucho un tramo, el más cercano.
## Si el jugador ya está en un tramo sin montar, lo termina al momento.
func _pump_segments() -> void:
	if not _threads_ready:
		return
	_collect_segments()
	var current := _segment_at(distance)
	if not built.has(current) and current >= _stream_from and current <= _stream_to:
		_take_segment(current)
		return
	if _seg_ready.is_empty():
		return
	var best := -1
	for s: int in _seg_ready.keys():
		if best < 0 or absi(s - current) < absi(best - current):
			best = s
	if built.has(best):
		_discard_ready(best)
	else:
		_commit_ready(best)

## Ningún hilo puede seguir usando la ruta cuando se cierra la escena.
func _exit_tree() -> void:
	_wait_for_tasks()
	for s: int in _seg_ready.keys():
		_discard_ready(s)

func _apply_quality() -> void:
	if DisplayServer.get_name()!="headless":
		get_viewport().msaa_3d=Viewport.MSAA_4X if quality_high else Viewport.MSAA_DISABLED
		get_viewport().screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED if quality_high else Viewport.SCREEN_SPACE_AA_FXAA
		get_viewport().scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR if quality_high else Viewport.SCALING_3D_MODE_FSR
		get_viewport().scaling_3d_scale=1.0 if quality_high else 0.85
	if art_profile.env!=null:
		art_profile.env.ssao_enabled=quality_high
		art_profile.sun.directional_shadow_max_distance=180.0 if quality_high else 95.0
	if speed_effect:
		speed_effect.enabled=quality_high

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

## Copiloto (RALLY-09): anuncia curvas y peligros a la derecha. M lo apaga o enciende.
func _build_copilot() -> void:
	copilot_voice = CopilotVoice.new()
	add_child(copilot_voice)
	copilot = RallyCopilotHud.new()
	copilot.name = "Copilot"
	hud.add_child(copilot)
	copilot.anchor_left = 1.0
	copilot.anchor_right = 1.0
	copilot.offset_left = -RallyCopilotHud.WIDTH - 16.0
	copilot.offset_right = -16.0
	copilot.offset_top = 150.0
	copilot.offset_bottom = 150.0 + RallyCopilotHud.ROW * RallyCopilotHud.VISIBLE_AHEAD
	copilot.set_notes(RallyPacenotes.generate_default(route.data))
	copilot.note_announced.connect(func(n: Pacenote) -> void:
		if copilot.visible and hud.visible:
			copilot_voice.say(n))

func _process(delta: float) -> void:
	if loading or not is_instance_valid(player):
		return
	_pump_segments()
	if race_state:
		stage_time += delta
		race_state.current_lap_time = stage_time
	for lamp in brake_glow:
		if is_instance_valid(lamp):
			lamp.visible = player.state.brake_input > 0.03
			lamp.light_energy = player.state.brake_input*1.65
	frame_peak=maxf(frame_peak,delta*1000.0)
	frame_report+=delta
	if frame_report>=5.0:
		print("VALLE_FRAME fps=",Engine.get_frames_per_second()," peak_ms=",snappedf(frame_peak,0.1)," km=",snappedf(distance/1000.0,0.001))
		frame_report=0.0
		frame_peak=0.0
	check_time += delta
	if check_time >= 0.2:
		check_time = 0.0
		distance = route.distance_at(player.global_position,distance)
		if absf(distance-last_sky_distance)>=25.0:
			art_profile.apply(route.data,distance)
			last_sky_distance=distance
		_stream(distance)
		if full_art:
			update_lods()
		if label.visible:
			label.locate(distance)
		_update_hud()
		if copilot:
			copilot.update_position(distance, player.velocity.length())
	hud_time += delta
	if label.visible and hud_time >= 1.0/30.0:
		hud_time = 0.0
		label.automatic = player.autopilot_enabled
		if label.help:
			label.debug_text = "%s · %s · %s · %d FPS · %d modelos" % [ART_PROFILE.NAMES[art_profile.mode],CAMERA_NAMES[view], "Calidad" if quality_high else "Fluidez", Engine.get_frames_per_second(), catalogs.size()]
		label.queue_redraw()

func _unhandled_key_input(event: InputEvent) -> void:
	if loading or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F7:
			art_profile.mode = (art_profile.mode+1)%ART_PROFILE.NAMES.size()
			art_profile.apply(route.data,distance)
		KEY_F9:
			label.help = not label.help if instruments == Instruments.VALLE else true
			instruments = Instruments.VALLE
			_apply_instruments()
		KEY_F8:
			quality_high=not quality_high
			_apply_quality()
		KEY_H:
			instruments = (instruments + 1) % Instruments.size() as Instruments
			_apply_instruments()
		KEY_C:
			view = (view+1)%CAMERA_NAMES.size()
			_apply_camera()
		KEY_P:
			player.autopilot_enabled = not player.autopilot_enabled
		KEY_R:
			_spawn(distance)
		KEY_N:
			_spawn_rivals()
		KEY_M:
			copilot.visible = not copilot.visible
		KEY_ESCAPE:
			get_tree().quit()
		_:
			if event.physical_keycode >= KEY_F1 and event.physical_keycode <= KEY_F6:
				var idx := int(event.physical_keycode - KEY_F1)
				_spawn(float(route.data.sectors[idx].start)+5.0)

func mesh_for(asset: String,lod: int) -> Mesh:
	var key := "%s:%d" % [asset,lod]
	if meshes.has(key):
		return meshes[key]
	if asset=="andean_strata_rock":
		meshes[key]=NATURE_MODELS.rock(lod)
		return meshes[key]
	if asset in NATURE_MODELS.SPECIES:
		meshes[key]=NATURE_MODELS.tree(asset,lod)
		return meshes[key]
	var path: String = catalogs[asset].lods[lod].file
	var obj: Node
	if ResourceLoader.exists(path,"PackedScene"):
		var packed := ResourceLoader.load(path,"PackedScene") as PackedScene
		if packed!=null:
			obj=packed.instantiate()
	if obj==null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path,state)!=OK:
			return null
		obj=doc.generate_scene(state)
	var children := obj.find_children("*","MeshInstance3D",true,false)
	if children.is_empty():
		obj.free()
		return null
	var mi := children[0] as MeshInstance3D
	var result := mi.mesh
	if asset.begins_with("town_"):
		# Tint plaster and wooden trim per instance without duplicating textures.
		result = result.duplicate() as Mesh
		for i in range(result.get_surface_count()):
			var src := result.surface_get_material(i) as StandardMaterial3D
			if src:
				var paint := src.duplicate() as StandardMaterial3D
				paint.vertex_color_use_as_albedo = true
				result.surface_set_material(i,paint)
	obj.free()
	meshes[key] = result
	return result

func decorate(parent: Node3D,idx: int) -> void:
	var seg: Dictionary = route.data.segments[idx]
	var groups := {}
	occupied.clear()
	occupied_max_radius=0.0
	rng.seed = 198421+idx*137
	var d := float(seg.start)+8.0
	var scatter_noise := FastNoiseLite.new()
	scatter_noise.seed = 20261212
	scatter_noise.frequency = 0.024
	while d < float(seg.end)-8.0:
		var f := route.data.sample_at(d)
		var sector := int(f.sector)
		if sector>=3:
			f=route.data.sample_at(clampf(d+rng.randf_range(-3.8,3.8),float(seg.start)+4.0,float(seg.end)-4.0))
		if (int(f.flags)&(RallyRouteData.FLAG_BRIDGE|RallyRouteData.FLAG_TUNNEL))!=0:
			d += 12.0
			continue
		for side: int in [-1,1]:
			var cliff := RallyRouteData.FLAG_CLIFF_LEFT if side<0 else RallyRouteData.FLAG_CLIFF_RIGHT
			if (int(f.flags)&cliff)!=0:
				continue
			match sector:
				1:
					if int(d/8.0)%5!=0 or (idx<3 and int(f.flags)&RallyRouteData.FLAG_URBAN):
						var building := "town_shop_ochre" if rng.randf()<0.25 else "town_house_teal"
						place(groups,f,side,building,6.7,1,rng.randf_range(0.91,1.09),true)
						if idx<3:
							place(groups,f,side,building,15.5,1,1.0,true)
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
					place(groups,f,side,"andean_strata_rock" if rng.randf()<0.40 else "moss_boulder",6.0+rng.randf_range(0.0,7.0),2,rng.randf_range(0.65,1.15),false)
					place(groups,f,side,"andean_cloud_canopy" if rng.randf()<0.48 else "cloud_tree",20.0+rng.randf_range(0.0,12.0),2,1.0,false)
					place(groups,f,side,"fern",4.0,2,1.0,false)
				4:
					place(groups,f,side,"frailejon",4.5,2,1.0,false)
					place(groups,f,side,"tussock_grass",8.0,2,1.0,false)
					if rng.randf()<0.48:
						place(groups,f,side,"moss_boulder",rng.randf_range(10.0,22.0),2,rng.randf_range(0.55,1.5),false)
					for off: float in [13.0,23.0,37.0,52.0]:
						if scatter_noise.get_noise_2d(d,off*side)>-0.20:
							var plant := "frailejon" if rng.randf()<0.30 else "tussock_grass"
							place(groups,f,side,plant,off+rng.randf_range(-4.0,4.0),2,rng.randf_range(0.5,1.35),false)
				5:
					place(groups,f,side,"andean_strata_rock" if rng.randf()<0.65 else "rock_outcrop",rng.randf_range(7.5,17.0),2,rng.randf_range(0.8,1.45),false)
					place(groups,f,side,"fern",5.0,2,1.0,false)
					place(groups,f,side,"river_boulder_cluster",10.0,2,1.0,false)
				6:
					for off in [9.0,20.0,34.0]:
						var tree: String = ["andean_cloud_canopy","cloud_tree","andean_canopy","broad_tree"][rng.randi_range(0,3)]
						place(groups,f,side,tree,off,2,rng.randf_range(0.8,1.15),false)
					place(groups,f,side,"fern",4.0,2,1.0,false)
					for off: float in [4.8,7.0,12.0]:
						place(groups,f,side,"plantain" if rng.randf()<0.45 else "fern",off,2,rng.randf_range(0.75,1.2),false)
			# Small, clustered plants at the verge; larger silhouettes farther uphill.
			var guard := RallyRouteData.FLAG_GUARD_LEFT if side<0 else RallyRouteData.FLAG_GUARD_RIGHT
			var wall := RallyRouteData.FLAG_WALL_LEFT if side<0 else RallyRouteData.FLAG_WALL_RIGHT
			if sector!=2 and not (int(f.flags)&(guard|wall)):
				for off: float in [2.0,3.3,5.2]:
					var plant := "tussock_grass" if sector==4 else "fern"
					place(groups,f,side,plant,off+rng.randf_range(0.0,1.1),2,rng.randf_range(0.55,0.95),false)
			if sector==1 or sector==6:
				place(groups,f,side,"broad_tree",32.0+rng.randf_range(0.0,18.0),2,rng.randf_range(0.85,1.35),false)
			if sector==3 or sector==5:
				place(groups,f,side,"cloud_tree",34.0+rng.randf_range(0.0,24.0),2,rng.randf_range(0.85,1.25),false)
				if (int(f.flags)&wall)!=0:
					place(groups,f,side,"rock_cut_embankment",rng.randf_range(4.0,7.0),2,rng.randf_range(0.8,1.35),false)
			if sector in [1,3,5,6]:
				for off: float in [48.0,64.0,83.0,105.0,130.0]:
					if scatter_noise.get_noise_2d(d,off*side)>-0.10 and rng.randf()<0.72:
						var tree: String = "broad_tree" if sector==1 else ["cloud_tree","andean_cloud_canopy","andean_canopy"][rng.randi_range(0,2)]
						place(groups,f,side,tree,off+rng.randf_range(-6.0,6.0),2,rng.randf_range(0.65,1.55),false)
			# Exposed banks support clusters of rock and scrub. Keep the placement
			# checks for alternate bends, spectators and reserved platforms.
			if sector in [3,5,6] and scatter_noise.get_noise_2d(d,side*67.0)>-0.18:
				var rock_scale := 0.45 + 0.24*sin(d*0.14+side)
				place(groups,f,side,"andean_strata_rock",4.8,2,rock_scale,false)
				place(groups,f,side,"fern",3.0,2,0.8,false)
		d += 8.0 if sector==1 else (3.0 if sector==2 else 10.0)
	var total := 0
	for key: String in groups:
		var parts := key.split(":")
		var mesh := mesh_for(parts[0],2)
		if mesh==null:
			continue
		var transforms: Array = groups[key]
		if parts[0] in ["town_shop_ochre","town_house_teal"]:
			TOWN_ART.awnings(parent,transforms,catalogs[parts[0]].dimensions_m_xyz,parts[0]=="town_shop_ochre")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.use_colors = parts[0].begins_with("town_")
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i,transforms[i])
			if mm.use_colors:
				var palette := [Color.WHITE,Color("#e1f2ef"),Color("#ffd7ae"),Color("#ffc0a4"),Color("#f7efd5")]
				var tr: Transform3D = transforms[i]
				mm.set_instance_color(i,palette[absi(hash(tr.origin))%palette.size()])
		var mi := MultiMeshInstance3D.new()
		mi.name = parts[0]+"_"+parts[2]
		mi.set_meta("asset",parts[0])
		mi.set_meta("lod",2)
		var center := Vector3.ZERO
		for tr: Transform3D in transforms:
			center += tr.origin
		center/=float(transforms.size())
		for i in range(transforms.size()):
			var local: Transform3D=transforms[i]
			local.origin-=center
			mm.set_instance_transform(i,local)
		mi.position=center
		mi.set_meta("center",center)
		var small: bool=parts[0] in ["fern","tussock_grass","coffee_bush","frailejon","plantain"]
		mi.visibility_range_end=190.0 if small else 520.0
		mi.visibility_range_end_margin=25.0
		if small:
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.multimesh = mm
		parent.add_child(mi)
		total += transforms.size()
	print("DECORATED ",idx," instances=",total," batches=",groups.size())

func place(groups: Dictionary,f: Dictionary,side: int,asset: String,offset: float,lod: int,scale: float,face_road: bool) -> void:
	var dims: Array = [6.0,3.6,4.8] if asset=="andean_strata_rock" else (NATURE_MODELS.dimensions(asset) if asset in NATURE_MODELS.SPECIES else catalogs[asset].dimensions_m_xyz)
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
		if str(pf.name) not in ["parque_asistencia_salida","parque_cerrado_meta","iglesia","plaza_principal"]:
			continue
		var delta := Vector2(pos.x,pos.z)-(pf.center as Vector2)
		var axis: Vector2 = pf.axis
		if absf(delta.dot(axis))<float(pf.half_along)+radius and absf(delta.dot(Vector2(-axis.y,axis.x)))<float(pf.half_across)+radius:
			return
	pos.y = route.terrain_height(pos)
	var slope := maxf(absf(route.terrain_height(pos+Vector3(radius,0,0))-pos.y),absf(route.terrain_height(pos+Vector3(0,0,radius))-pos.y))
	if slope > maxf(0.45,radius*(0.35 if face_road else (1.30 if asset=="andean_strata_rock" else 0.85))):
		return
	var cell := Vector2i(floori(pos.x/8.0),floori(pos.z/8.0))
	var reach := ceili((radius+occupied_max_radius)/8.0)+1
	for x in range(cell.x-reach,cell.x+reach+1):
		for z in range(cell.y-reach,cell.y+reach+1):
			for o: Vector4 in occupied.get(Vector2i(x,z),[]):
				if Vector2(o.x-pos.x,o.z-pos.z).length() < (o.w+radius)*0.8:
					return
	if not occupied.has(cell):
		occupied[cell]=[]
	occupied[cell].append(Vector4(pos.x,pos.y,pos.z,radius))
	occupied_max_radius=maxf(occupied_max_radius,radius)
	if asset=="andean_strata_rock":
		pos.y-=0.22*scale + minf(slope*0.50,scale*0.9)
	var yaw := rng.randf_range(-PI,PI)
	if face_road:
		var toward := -right*float(side)
		yaw = atan2(-toward.x,-toward.z)
	var basis := Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale)
	if asset=="andean_strata_rock":
		# Vary the exposed silhouette without expanding the reserved footprint.
		var lean := sin(pos.x*0.71+pos.z*0.39)
		basis = basis.scaled_local(Vector3(1.0,0.77+0.29*lean,0.85-0.15*lean))
	var key := "%s:%d:%d" % [asset,lod,int(float(f.distance)/40.0)]
	if not groups.has(key):
		groups[key] = []
	groups[key].append(Transform3D(basis,pos))

func update_lods() -> void:
	var swaps:=0
	for idx: int in built:
		var seg := world.build_segment(idx)
		for child in seg.get_children():
			if not child is MultiMeshInstance3D or not child.has_meta("asset"):
				continue
			var mi := child as MultiMeshInstance3D
			var center: Vector3 = mi.get_meta("center")
			var dist := camera.position.distance_to(center)
			var prev := int(mi.get_meta("lod"))
			var lod := 0 if dist<(52.0 if prev==0 else 40.0) else (1 if dist<(140.0 if prev<=1 else 115.0) else 2)
			if lod!=int(mi.get_meta("lod")):
				var asset:=str(mi.get_meta("asset"))
				var mesh: Mesh=meshes.get("%s:%d" % [asset,lod])
				if mesh!=null:
					mi.multimesh.mesh = mesh
					mi.set_meta("lod",lod)
					swaps+=1
					if swaps>=12:
						return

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
				if (sector==2 or sector==6) and int(d/4.0)%24<10 and d<route.stage_length()-65.0 and not (int(f.flags)&RallyRouteData.FLAG_SPECTATORS):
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
	view = View.HIGH
	_apply_camera()
	assert(is_equal_approx(camera.drift_follow_limit,1.05))
	view = View.CHASE
	_apply_camera()
	assert(is_equal_approx(camera.drift_follow_limit,0.35))
	view = View.CLOSE
	_apply_camera()
	assert(camera.lock_translation and camera.follow_distance < 5.0)
	player.input_enabled = true
	var start := player.global_position
	Input.action_press("accelerate")
	for i in range(180):
		await get_tree().physics_frame
	Input.action_release("accelerate")
	assert(player.global_position.distance_to(start)>2.0)
	print("HGE_VALLE_PLAYTEST_OK distance_moved=",player.global_position.distance_to(start)," full_art=",full_art)
	get_tree().quit()

# Franjas laterales de cada GT. La pintura la ajusta RaceCarVisual3D.satin_finish.
func _finish_body(car: Node3D) -> void:
	if not car.has_meta("gt_art_candidate"):
		car.scale = Vector3.ONE * 0.70
		car.set_meta("gt_art_candidate",true)
	if car.has_meta("gt_art_finished"):
		return
	car.set_meta("gt_art_finished",true)
	var variant := int(car.get_meta("gt_variant",1))
	for side: float in [-1.0,1.0]:
		var sill := RaceCarVisual3D.box(Vector3(0.035,0.07,2.25),Vector3(side*0.91,0.255,0.03),_paint_accent(variant))
		sill.name = "GT_SideAccent"
		car.add_child(sill)

func _paint_accent(variant: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = [Color("#e9f0f4"),Color("#ffd5b7"),Color("#222b35"),Color("#f27a32")][clampi(variant-1,0,3)]
	mat.roughness = 0.52
	mat.metallic = 0.22
	return mat
