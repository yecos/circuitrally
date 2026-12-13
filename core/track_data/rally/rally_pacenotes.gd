class_name RallyPacenotes
extends RefCounted
## Generador de notas de rally (RALLY-09, #48). Lee `curves`, `events`, anchos y
## marcas de RallyRouteData y devuelve la lista de Pacenote, ordenada por distancia.
## Es determinista: no usa azar ni lee nada fuera de los datos de la ruta.
##
## Las notas editadas a mano viven en un JSON junto al diseño
## (`valle_andino_pacenotes.json`) y se aplican encima de las generadas:
##   {"version": 1, "notes": [
##     {"at": 9850, "text": "Horquilla izquierda, mucho cuidado"},   # cambia la más cercana (±30 m)
##     {"at": 6000, "remove": true},                                # la quita
##     {"add": true, "distance": 7000, "text": "Ojo, gravilla"}     # añade otra
##   ]}
## Una nota editada conserva su distancia y queda como origen «manual».

const OVERRIDES_PATH := "res://core/track_data/rally/valle_andino_pacenotes.json"
## Radio mínimo (m) hasta el que llega cada grado: 1 la más cerrada, 6 casi recta.
const GRADE_RADIUS: Array[float] = [20.0, 35.0, 55.0, 90.0, 150.0]
## Curvas que no se cantan: grado 6 y poco giro.
const SKIP_ANGLE := 25.0
const LONG_LENGTH := 120.0
const LONG_ANGLE := 150.0
const LINK_GAP := 30.0
const MATCH_WINDOW := 30.0
## Cuánto cambia la curvatura entre la primera y la segunda mitad para decir
## «se cierra» o «se abre».
const TREND_RATIO := 1.35
const NARROW_DROP := 0.9
const NARROW_WINDOW := 250.0
const NARROW_MAX := 7.2
## Aviso: segundos de antelación y mínimo en metros.
const LEAD_SECONDS := 3.0
const LEAD_MIN := 60.0

static func generate(data: RallyRouteData, overrides: Dictionary = {}) -> Array[Pacenote]:
	var notes: Array[Pacenote] = []
	_curves(data, notes)
	_events(data, notes)
	_narrow(data, notes)
	notes.sort_custom(func(a: Pacenote, b: Pacenote) -> bool: return a.distance < b.distance)
	_links(notes)
	return apply_overrides(notes, overrides)

## Genera con las ediciones del archivo que acompaña al diseño.
static func generate_default(data: RallyRouteData) -> Array[Pacenote]:
	return generate(data, load_overrides(OVERRIDES_PATH))

static func load_overrides(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

# --- Curvas ---------------------------------------------------------------------

static func grade_for(radius: float) -> int:
	for i in GRADE_RADIUS.size():
		if radius <= GRADE_RADIUS[i]:
			return i + 1
	return 6

static func _curves(data: RallyRouteData, notes: Array[Pacenote]) -> void:
	for c in data.curves:
		if not bool(c.get("in_stage", true)):
			continue
		var radius := float(c.min_radius)
		var angle := float(c.angle_deg)
		var is_hairpin := str(c.kind) == "hairpin"
		var grade := 1 if is_hairpin else grade_for(radius)
		if grade == 6 and angle < SKIP_ANGLE:
			continue
		var n := Pacenote.new()
		n.kind = Pacenote.HAIRPIN if is_hairpin else Pacenote.CURVE
		n.curve_index = int(c.index)
		n.distance = float(c.start)
		n.end_distance = float(c.end)
		n.direction = str(c.direction)
		n.grade = grade
		n.long = (n.end_distance - n.distance) > LONG_LENGTH or angle > LONG_ANGLE
		var trend := _trend(data, n.distance, n.end_distance)
		n.tightens = trend > 0
		n.opens = trend < 0
		n.no_cut = _no_cut(data, n.distance, n.end_distance, n.direction)
		n.text = _curve_text(n)
		notes.append(n)

## +1 si la curva se cierra, -1 si se abre, 0 si es pareja.
static func _trend(data: RallyRouteData, start: float, end: float) -> int:
	var mid := (start + end) * 0.5
	var first := _max_curvature(data, start, mid)
	var second := _max_curvature(data, mid, end)
	if second > first * TREND_RATIO and second > 0.0:
		return 1
	if first > second * TREND_RATIO and first > 0.0:
		return -1
	return 0

static func _max_curvature(data: RallyRouteData, from: float, to: float) -> float:
	var best := 0.0
	var step := data.sample_step
	var d := from
	while d <= to:
		best = maxf(best, absf(float(data.sample_at(d).curvature)))
		d += step
	return best

## Muro o precipicio en el lado interior de la curva en algún punto de ella.
static func _no_cut(data: RallyRouteData, start: float, end: float, direction: String) -> bool:
	var inner_flags := [RallyRouteData.FLAG_WALL_RIGHT, RallyRouteData.FLAG_CLIFF_RIGHT] if direction == "right" \
		else [RallyRouteData.FLAG_WALL_LEFT, RallyRouteData.FLAG_CLIFF_LEFT]
	var d := start
	while d <= end:
		var flags := int(data.sample_at(d).flags)
		for bit: int in inner_flags:
			if (flags & bit) != 0:
				return true
		d += data.sample_step * 2.0
	return false

static func _curve_text(n: Pacenote) -> String:
	var side := "izquierda" if n.direction == "left" else "derecha"
	var text := ("Horquilla " + side) if n.kind == Pacenote.HAIRPIN else ("%s %d" % [side.capitalize(), n.grade])
	if n.long:
		text += " larga"
	if n.tightens:
		text += " se cierra"
	elif n.opens:
		text += " se abre"
	if n.no_cut:
		text += ", no cortar"
	return text

# --- Eventos y anchos --------------------------------------------------------------

static func _events(data: RallyRouteData, notes: Array[Pacenote]) -> void:
	for e in data.events:
		var kind := str(e.type)
		if not (kind in [Pacenote.CREST, Pacenote.BRIDGE, Pacenote.TUNNEL]):
			continue
		var n := Pacenote.new()
		n.kind = kind
		n.distance = float(e.start)
		n.end_distance = float(e.end)
		n.text = {"crest": "Rasante", "bridge": "Puente", "tunnel": "Túnel"}[kind]
		notes.append(n)

static func _narrow(data: RallyRouteData, notes: Array[Pacenote]) -> void:
	var step := 50.0
	var d := step
	var last := -INF
	while d < data.finish_distance:
		var w := float(data.sample_at(d).width)
		var before := float(data.sample_at(maxf(0.0, d - NARROW_WINDOW)).width)
		if w <= NARROW_MAX and before - w >= NARROW_DROP and d - last > 400.0:
			var n := Pacenote.new()
			n.kind = Pacenote.NARROW
			n.distance = d
			n.end_distance = d + 100.0
			n.text = "Estrecha"
			notes.append(n)
			last = d
		d += step

# --- Enlaces -----------------------------------------------------------------------

## Dos curvas a menos de 30 m: la primera dice las dos y la segunda queda enlazada.
static func _links(notes: Array[Pacenote]) -> void:
	for i in range(notes.size() - 1):
		var a := notes[i]
		var b := notes[i + 1]
		if a.merged or not a.is_curve() or not b.is_curve():
			continue
		if b.distance - a.end_distance < LINK_GAP:
			a.text += " y " + b.text.to_lower()
			b.merged = true

# --- Ediciones a mano ----------------------------------------------------------------

static func apply_overrides(notes: Array[Pacenote], overrides: Dictionary) -> Array[Pacenote]:
	var edits: Array = overrides.get("notes", [])
	if edits.is_empty():
		return notes
	var out := notes.duplicate()
	for edit: Dictionary in edits:
		if bool(edit.get("add", false)):
			var n := Pacenote.new()
			n.distance = float(edit.get("distance", 0.0))
			n.end_distance = float(edit.get("end", n.distance))
			n.kind = str(edit.get("kind", Pacenote.CUSTOM))
			n.grade = int(edit.get("grade", 0))
			n.direction = str(edit.get("direction", ""))
			n.text = str(edit.get("text", ""))
			n.source = Pacenote.MANUAL
			out.append(n)
			continue
		var found := -1
		var best := MATCH_WINDOW
		for i in out.size():
			var gap := absf((out[i] as Pacenote).distance - float(edit.get("at", -1e9)))
			if gap <= best:
				best = gap
				found = i
		if found < 0:
			continue
		var target: Pacenote = out[found]
		if bool(edit.get("remove", false)):
			out.remove_at(found)
			continue
		if edit.has("text"):
			target.text = str(edit.text)
		if edit.has("grade"):
			target.grade = int(edit.grade)
		if edit.has("merged"):
			target.merged = bool(edit.merged)
		target.source = Pacenote.MANUAL
	var result: Array[Pacenote] = []
	result.assign(out)
	result.sort_custom(func(a: Pacenote, b: Pacenote) -> bool: return a.distance < b.distance)
	return result

# --- Cuándo se anuncian ----------------------------------------------------------------

## Distancia de antelación (m) a la velocidad dada (m/s): unos 3 s, con mínimo.
static func lead_distance(speed_ms: float) -> float:
	return maxf(LEAD_MIN, speed_ms * LEAD_SECONDS)

## Índices de las notas que empiezan entre `distance` y `distance + lead`, sin las
## enlazadas. `from_index` evita recorrer la lista entera en cada fotograma.
static func upcoming(notes: Array[Pacenote], distance: float, lead: float, from_index := 0) -> Array[int]:
	var out: Array[int] = []
	for i in range(maxi(0, from_index), notes.size()):
		var n := notes[i]
		if n.distance > distance + lead:
			break
		if n.distance >= distance and not n.merged:
			out.append(i)
	return out

## Primera nota que todavía no ha empezado en `distance` (para el índice de búsqueda).
static func first_index_after(notes: Array[Pacenote], distance: float) -> int:
	var lo := 0
	var hi := notes.size()
	while lo < hi:
		var mid := (lo + hi) / 2
		if notes[mid].distance < distance:
			lo = mid + 1
		else:
			hi = mid
	return lo
