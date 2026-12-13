class_name RallyStreamer
extends Node
## Carga y libera los segmentos de una ruta de punto a punto alrededor del jugador y
## de los rivales. Cada capa (SegmentStreamLayer) prepara sus segmentos en hilos de
## WorkerThreadPool y los monta en el hilo principal, como mucho commits_per_frame
## por fotograma, para que cruzar segmentos no congele el juego.
##
## Ventana de una capa alrededor de cada jugador (focus):
##   desde behind_segments por detrás hasta ahead_segments por delante, más lo que
##   recorre en lookahead_seconds a su velocidad. Las capas con follows_rivals
##   añaden el segmento de cada rival y el siguiente.
## Un segmento se libera cuando queda a más de keep_margin segmentos de la ventana.

signal segment_committed(layer_name: String, index: int)
signal segment_released(layer_name: String, index: int)

@export var behind_segments := 1
@export var ahead_segments := 2
@export var lookahead_seconds := 8.0
@export var keep_margin := 1
@export var max_workers := 2
@export var commits_per_frame := 1
## Cada cuánto se recalcula la ventana, en segundos.
@export var update_interval := 0.1

var route: RallyRoute
var layers: Array[SegmentStreamLayer] = []
var focus: Array[Node3D] = []
var rivals: Array[Node3D] = []

## Por capa: segmentos montados, tareas en curso y resultados listos. Solo los
## toca el hilo principal; los hilos dejan sus resultados en _inbox, con cerrojo.
var _built: Array[Dictionary] = []
var _tasks: Array[Dictionary] = []
var _ready: Array[Dictionary] = []
var _inbox: Array = []
var _mutex := Mutex.new()
var _wanted: Array[Dictionary] = []
var _priority: Array[Array] = []
var _focus_state := {}
var _since_update := INF
var stats := {
	"commits": 0, "releases": 0, "discarded": 0, "max_frame_us": 0, "max_commit_us": 0,
	"misses": 0, "prepare_ms_max": 0.0,
}

## stream_layers: capas SegmentStreamLayer. Se recibe sin tipo a propósito: en
## Godot 4.7, una variable Array[SegmentStreamLayer] en el script que llama deja
## los scripts vivos al salir («resources still in use at exit»). Mejor add_layer().
func setup(rally_route: RallyRoute, stream_layers: Array = []) -> void:
	route = rally_route
	layers.clear()
	_built.clear(); _tasks.clear(); _ready.clear(); _wanted.clear(); _priority.clear()
	for layer: SegmentStreamLayer in stream_layers:
		add_layer(layer)

## Añade una capa. Antes de que empiece el streaming (o con la ventana vacía).
func add_layer(layer: SegmentStreamLayer) -> void:
	layer.prepare_threads()
	layers.append(layer)
	_built.append({}); _tasks.append({}); _ready.append({}); _wanted.append({}); _priority.append([])

func segment_count() -> int:
	return route.data.segments.size() if route and route.data else 0

func segment_at(distance: float) -> int:
	for s in route.data.segments:
		if distance <= float(s.end):
			return int(s.index)
	return segment_count() - 1

func is_built(layer_index: int, segment: int) -> bool:
	return _built[layer_index].has(segment)

func built_segments(layer_index: int) -> Array:
	var out: Array = _built[layer_index].keys()
	out.sort()
	return out

func pending_count() -> int:
	var n := 0
	for i in range(layers.size()):
		n += _tasks[i].size() + _ready[i].size()
	return n

## Termina las tareas en curso y deja todo listo para la ventana actual. Para la
## pantalla de carga: bloquea.
func load_now() -> void:
	_update_window(0.0)
	while true:
		_dispatch()
		_collect()
		var any := false
		for i in range(layers.size()):
			for s: int in _ready[i].keys():
				_commit(i, s)
			if not _tasks[i].is_empty():
				any = true
		if not any and _missing_count() == 0:
			break
		OS.delay_msec(5)

func _process(delta: float) -> void:
	if route == null or layers.is_empty():
		return
	var started := Time.get_ticks_usec()
	_since_update += delta
	if _since_update >= update_interval:
		_update_window(_since_update)
		_since_update = 0.0
		_release()
	_collect()
	_dispatch()
	var commits := 0
	for i in range(layers.size()):
		for s: int in _priority[i]:
			if commits >= commits_per_frame:
				break
			if _ready[i].has(s):
				_commit(i, s)
				commits += 1
	# Fallo: el segmento del jugador no está montado en una capa.
	for f in focus:
		if not _focus_state.has(f.get_instance_id()):
			continue
		var seg := segment_at(float(_focus_state[f.get_instance_id()].distance))
		for i in range(layers.size()):
			if not _built[i].has(seg):
				stats.misses += 1
	stats.max_frame_us = maxi(int(stats.max_frame_us), Time.get_ticks_usec() - started)

func _exit_tree() -> void:
	# Ningún hilo puede seguir usando la ruta cuando se libera.
	for i in range(_tasks.size()):
		for s: int in _tasks[i].keys():
			WorkerThreadPool.wait_for_task_completion(int(_tasks[i][s]))
		_tasks[i].clear()
		_ready[i].clear()
	_inbox.clear()

# --- Ventana ---------------------------------------------------------------------

func _update_window(elapsed: float) -> void:
	var count := segment_count()
	var seg_length := route.stage_length() / maxf(1.0, count)
	var windows: Array[Vector3] = []  # (desde, hasta, distancia del jugador)
	for f in focus:
		var state: Dictionary = _focus_state.get(f.get_instance_id(), {})
		var hint := float(state.get("distance", -1.0))
		var d := route.distance_at(f.global_position, hint)
		var speed := float(state.get("speed", 0.0))
		if state.has("distance") and elapsed > 0.0:
			speed = lerpf(speed, maxf(0.0, (d - hint) / elapsed), 0.5)
		_focus_state[f.get_instance_id()] = {"distance": d, "speed": speed}
		var reach := d + ahead_segments * seg_length + speed * lookahead_seconds
		windows.append(Vector3(segment_at(d) - behind_segments, segment_at(minf(reach, route.stage_length())), d))
	var rival_segments: Array[int] = []
	for r in rivals:
		var s := segment_at(route.distance_at(r.global_position))
		rival_segments.append(s)
		rival_segments.append(mini(s + 1, count - 1))
	for i in range(layers.size()):
		var wanted := {}
		var order: Array = []
		for w in windows:
			for s in range(maxi(0, int(w.x)), mini(count, int(w.y) + 1)):
				wanted[s] = true
		if layers[i].follows_rivals:
			for s in rival_segments:
				wanted[s] = true
		# Prioridad: delante del jugador más cercano, de cerca a lejos; detrás, después.
		var focus_d := windows[0].z if not windows.is_empty() else 0.0
		order = wanted.keys()
		order.sort_custom(func(a: int, b: int) -> bool:
			return _priority_key(a, focus_d) < _priority_key(b, focus_d))
		_wanted[i] = wanted
		_priority[i] = order

func _priority_key(segment: int, focus_d: float) -> float:
	var seg: Dictionary = route.data.segments[segment]
	if float(seg.end) < focus_d:
		return 1e6 + focus_d - float(seg.end)
	return maxf(0.0, float(seg.start) - focus_d)

func _missing_count() -> int:
	var n := 0
	for i in range(layers.size()):
		for s: int in _wanted[i]:
			if not _built[i].has(s):
				n += 1
	return n

# --- Hilos -----------------------------------------------------------------------

func _dispatch() -> void:
	var running := 0
	for i in range(layers.size()):
		running += _tasks[i].size()
	for i in range(layers.size()):
		for s: int in _priority[i]:
			if running >= max_workers:
				return
			if _built[i].has(s) or _tasks[i].has(s) or _ready[i].has(s):
				continue
			var layer := layers[i]
			var task := func() -> void:
				var t0 := Time.get_ticks_usec()
				var prepared: Variant = layer.prepare_segment(s)
				var ms := (Time.get_ticks_usec() - t0) / 1000.0
				_mutex.lock()
				_inbox.append([i, s, prepared, ms])
				_mutex.unlock()
			_tasks[i][s] = WorkerThreadPool.add_task(task, false, "Segmento %d (%s)" % [s, layer.layer_name])
			running += 1

func _collect() -> void:
	_mutex.lock()
	var arrived := _inbox.duplicate()
	_inbox.clear()
	_mutex.unlock()
	for entry: Array in arrived:
		_ready[int(entry[0])][int(entry[1])] = entry[2]
		stats.prepare_ms_max = maxf(float(stats.prepare_ms_max), float(entry[3]))
	for i in range(layers.size()):
		for s: int in _tasks[i].keys():
			var id := int(_tasks[i][s])
			# Se retira cuando su resultado ya ha llegado (si no, se relanzaría).
			if _ready[i].has(s) and WorkerThreadPool.is_task_completed(id):
				WorkerThreadPool.wait_for_task_completion(id)
				_tasks[i].erase(s)
		# Lo preparado que ya no hace falta se descarta sin montarlo.
		for s: int in _ready[i].keys():
			if not _wanted[i].has(s):
				_ready[i].erase(s)
				stats.discarded += 1

func _commit(i: int, s: int) -> void:
	var prepared: Variant = _ready[i].get(s)
	_ready[i].erase(s)
	if _tasks[i].has(s):
		WorkerThreadPool.wait_for_task_completion(int(_tasks[i][s]))
		_tasks[i].erase(s)
	var t0 := Time.get_ticks_usec()
	layers[i].commit_segment(s, prepared)
	stats.max_commit_us = maxi(int(stats.max_commit_us), Time.get_ticks_usec() - t0)
	_built[i][s] = true
	stats.commits += 1
	segment_committed.emit(layers[i].layer_name, s)

func _release() -> void:
	for i in range(layers.size()):
		for s: int in _built[i].keys():
			var near := false
			for k in range(s - keep_margin, s + keep_margin + 1):
				if _wanted[i].has(k):
					near = true
					break
			if near:
				continue
			layers[i].release_segment(s)
			_built[i].erase(s)
			stats.releases += 1
			segment_released.emit(layers[i].layer_name, s)
