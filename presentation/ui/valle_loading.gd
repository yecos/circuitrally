extends Control
## Composición en coordenadas del lienzo base del juego.
const ART := preload("res://assets/ui/valle_andino_amanecer.png")
const GOLD := Color("#ffca45")
const PAPER := Color("#fffaf0")
const MUTED := Color("#c0d1d4")
var profile := false
var progress := 0.0
var status := "Preparando la ruta"
var _display := FontVariation.new()
var _small := FontVariation.new()
var _ink := GradientTexture2D.new()
var _profile_line := PackedVector2Array()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display.base_font = ThemeDB.fallback_font
	_display.variation_embolden = 1.3
	_display.variation_transform = Transform2D(Vector2(0.85, 0.16), Vector2(0, 1), Vector2.ZERO)
	_display.spacing_glyph = -2
	_small.base_font = ThemeDB.fallback_font
	_small.variation_embolden = 0.45
	_small.spacing_glyph = 2
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.01,0.04,0.07,0), Color(0.01,0.04,0.07,0.91)])
	_ink.gradient = gradient
	_ink.fill_from = Vector2(0, 0)
	_ink.fill_to = Vector2(0, 1)
	if profile:
		var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/track_data/rally/valle_andino.json"))
		for pair: Array in route.elevation.points:
			if pair[0] <= route.finish_distance:
				_profile_line.append(Vector2(80 + 360 * pair[0] / route.finish_distance, 505 - (pair[1] - 1450) * 0.082))

func set_step(message: String, fraction: float) -> void:
	progress = clampf(fraction, 0.0, 1.0)
	status = message
	queue_redraw()

func _text(font: Font, words: String, x: float, y: float, px: int, color := PAPER) -> void:
	draw_string(font, Vector2(x, y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _draw() -> void:
	var scale_factor := minf(size.x / 1280.0, size.y / 720.0)
	if scale_factor <= 0:
		return
	var origin := (size - Vector2(1280, 720) * scale_factor) * 0.5
	var extent := ART.get_size() * maxf(size.x / ART.get_width(), size.y / ART.get_height())
	draw_texture_rect(ART, Rect2((size - extent) * 0.5, extent), false)
	draw_texture_rect(_ink, Rect2(0, size.y * 0.71, size.x, size.y * 0.29), false)
	draw_set_transform(origin, 0, Vector2.ONE * scale_factor)
	for i in 3:
		var p := Vector2(80 + i * 10, 54)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(7,0), p + Vector2(0,18), p + Vector2(-7,18)]), GOLD)
	_text(_display, "CIRCUIT RALLY", 117, 72, 25)
	# Tricolor colombiano con bandas 2:1:1.
	var y := 205 if profile else 210
	draw_rect(Rect2(80,y-12,23,7), Color("#ffcd00"))
	draw_rect(Rect2(80,y-5,23,3.5), Color("#185fc7"))
	draw_rect(Rect2(80,y-1.5,23,3.5), Color("#f23746"))
	_text(_small, "COLOMBIA    /    ANDES", 118, y, 13, GOLD)
	if profile:
		_text(_display, "VALLE ANDINO", 73, 294, 62)
		_text(_small, "25 KM     /     120 CURVAS     /     6 SECTORES", 81, 342, 12)
		_text(_small, "ALTITUD MÁXIMA     2.300 m", 81, 410, 12, GOLD)
		draw_polyline(_profile_line, GOLD, 2.5, true)
		for point in [_profile_line[0], _profile_line[-1]]:
			draw_circle(point, 4, PAPER)
		_text(_small, "SALIDA", 80, 536, 11, MUTED)
		_text(_small, "META", 397, 536, 11, MUTED)
	else:
		_text(_display, "VALLE", 74, 313, 102)
		_text(_display, "ANDINO", 74, 410, 102)
		for i in 3:
			var x := 81 + 135 * i
			_text(_display, ["25 km", "120", "6"][i], x, 485, 32)
			_text(_small, ["DISTANCIA", "CURVAS", "SECTORES"][i], x, 511, 11, MUTED)
			if i < 2:
				draw_rect(Rect2(x + 108, 462, 1, 49), Color(1,1,1,0.28))
	_text(ThemeDB.fallback_font, status, 80, 635, 17)
	var percent := "%d %%" % roundi(progress * 100)
	var width := _display.get_string_size(percent, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	_text(_display, percent, 1198 - width, 636, 26, GOLD)
	draw_rect(Rect2(80, 654, 1120, 4), Color(1,1,1,0.25))
	draw_rect(Rect2(80, 654, 1120 * progress, 4), GOLD)
