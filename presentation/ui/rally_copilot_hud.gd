class_name RallyCopilotHud
extends Control
## Notas del copiloto en pantalla (RALLY-09, #48): la siguiente nota en grande, con
## su icono, y las dos que le siguen más pequeñas. Solo lee Pacenote (contrato de
## core/contracts): no sabe cómo se generaron ni toca la simulación.
##
## update_position() recibe la distancia recorrida y la velocidad. Cada nota se
## anuncia una vez, con ~3 s de antelación, y se emite `note_announced`.

signal note_announced(note: Pacenote)

## Las notas se quedan en pantalla hasta pasar este margen (m).
const LINGER := 25.0
const VISIBLE_AHEAD := 3
const WIDTH := 330.0
const ROW := 74.0

const COLOR_LEFT := Color("#4fc3f7")
const COLOR_RIGHT := Color("#ffb74d")
const COLOR_WARN := Color("#ff5c5c")
const COLOR_INFO := Color("#e8e8e8")

var notes: Array[Pacenote] = []
var distance := 0.0
var speed_ms := 0.0
## Índices de las notas que se muestran, la siguiente primero.
var shown: Array[int] = []
var announced := {}
var _next := 0

func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, ROW * VISIBLE_AHEAD)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_notes(list: Array[Pacenote]) -> void:
	notes = list
	reset()

func reset() -> void:
	announced.clear()
	shown.clear()
	_next = 0
	queue_redraw()

func update_position(d: float, speed: float) -> void:
	# Si el jugador vuelve atrás (reaparición, teletransporte), se recalcula todo.
	if d < distance - 5.0:
		announced.clear()
	distance = d
	speed_ms = speed
	_next = RallyPacenotes.first_index_after(notes, d - LINGER)
	var lead := RallyPacenotes.lead_distance(speed)
	shown.clear()
	var i := _next
	while i < notes.size() and shown.size() < VISIBLE_AHEAD:
		shown.append(i)
		i += 1
	for index in RallyPacenotes.upcoming(notes, d, lead, _next):
		if not announced.has(index):
			announced[index] = true
			note_announced.emit(notes[index])
	queue_redraw()

## Color de la nota: por lado en las curvas, rojo en lo peligroso.
static func note_color(n: Pacenote) -> Color:
	if n.kind == Pacenote.HAIRPIN or n.no_cut:
		return COLOR_WARN
	if n.is_curve():
		return COLOR_LEFT if n.direction == "left" else COLOR_RIGHT
	return COLOR_INFO

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var y := 0.0
	for k in shown.size():
		var n := notes[shown[k]]
		var big := k == 0
		var h := ROW if big else ROW * 0.72
		var alpha := 1.0 if big else 0.7
		var color := note_color(n)
		draw_rect(Rect2(0, y, WIDTH, h - 6.0), Color(0.06, 0.07, 0.09, 0.72 * alpha))
		draw_rect(Rect2(0, y, 5.0, h - 6.0), color)
		_draw_icon(n, Vector2(h * 0.5 + 8.0, y + (h - 6.0) * 0.5), h * 0.36, color)
		var meters := maxf(0.0, n.distance - distance)
		# La letra se reduce hasta que el texto entero quepa antes de los metros.
		var room := WIDTH - h - 80.0
		var size_px := 22 if big else 16
		while size_px > 12 and font.get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > room:
			size_px -= 1
		draw_string(font, Vector2(h + 14.0, y + h * 0.5 - 2.0), n.text, HORIZONTAL_ALIGNMENT_LEFT,
			room, size_px, Color(1, 1, 1, alpha))
		draw_string(font, Vector2(WIDTH - 66.0, y + h * 0.5 - 2.0), "%d m" % int(round(meters / 10.0) * 10.0),
			HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 18 if big else 14, color)
		y += h

## Icono de la nota, dibujado con líneas: flecha de curva con su grado, o un símbolo.
func _draw_icon(n: Pacenote, c: Vector2, r: float, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if n.is_curve():
		var s := -1.0 if n.direction == "left" else 1.0
		# Tronco recto y arco hacia el lado de la curva; más cerrado cuanto menor el grado.
		var turn := lerpf(1.0, 0.25, float(n.grade - 1) / 5.0)
		var pts := PackedVector2Array()
		for i in 9:
			var t := float(i) / 8.0
			var a := t * PI * 0.5 * turn
			pts.append(c + Vector2(s * (1.0 - cos(a)) * r * 1.2, r - t * r * 1.6 + sin(a) * 0.0))
		if turn >= 0.9:
			pts = PackedVector2Array([c + Vector2(0, r), c + Vector2(0, -r * 0.2), c + Vector2(s * r * 0.9, -r * 0.8)])
		draw_polyline(pts, color, 3.0, true)
		var tip := pts[pts.size() - 1]
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -r * 0.4), tip + Vector2(s * r * 0.45, r * 0.15), tip + Vector2(-s * r * 0.1, r * 0.2)]), color)
		var label := "H" if n.kind == Pacenote.HAIRPIN else str(n.grade)
		draw_string(font, c + Vector2(-s * r * 0.9 - 6.0, r * 0.9), label, HORIZONTAL_ALIGNMENT_CENTER, 14.0, 15, color)
		return
	match n.kind:
		Pacenote.CREST:
			draw_polyline(PackedVector2Array([c + Vector2(-r, r * 0.5), c + Vector2(0, -r * 0.5), c + Vector2(r, r * 0.5)]), color, 3.0, true)
		Pacenote.BRIDGE:
			draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), color, 3.0)
			draw_line(c + Vector2(-r * 0.6, 0), c + Vector2(-r * 0.6, r * 0.7), color, 3.0)
			draw_line(c + Vector2(r * 0.6, 0), c + Vector2(r * 0.6, r * 0.7), color, 3.0)
		Pacenote.TUNNEL:
			draw_arc(c + Vector2(0, r * 0.3), r * 0.9, PI, TAU, 12, color, 3.0, true)
			draw_line(c + Vector2(-r * 0.9, r * 0.3), c + Vector2(-r * 0.9, r), color, 3.0)
			draw_line(c + Vector2(r * 0.9, r * 0.3), c + Vector2(r * 0.9, r), color, 3.0)
		Pacenote.NARROW:
			draw_line(c + Vector2(-r, -r), c + Vector2(-r * 0.3, r), color, 3.0)
			draw_line(c + Vector2(r, -r), c + Vector2(r * 0.3, r), color, 3.0)
		_:
			draw_circle(c, r * 0.5, color)
