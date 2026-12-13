extends Control
## Valle Andino. All distances are measured along the stage, including the inset.
const INK := Color("#101921e6")
const GOLD := Color("#ffcf37")
const WHITE := Color("#fffdf5")
const MUTED := Color("#bbcbcf")
const RED := Color("#ff5e43")
var data: RallyRouteData
var state: VehicleState
var distance := 0.0
var automatic := false
var debug_text := ""
var help := false
var ahead := PackedVector2Array()
var behind := PackedVector2Array()
var font := FontVariation.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.65

func locate(d: float) -> void:
	distance = clampf(d,0.0,data.finish_distance)
	var frame := data.sample_at(distance)
	var origin: Vector3 = frame.point
	var front: Vector3 = frame.forward
	front = Vector3(front.x,0,front.z).normalized()
	var right := front.cross(Vector3.UP)
	for direction: int in [-1,1]:
		var line := PackedVector2Array([Vector2.ZERO])
		for i in range(1,41):
			var at := clampf(distance + direction*i*5.0,0.0,data.finish_distance)
			var offset: Vector3 = data.sample_at(at).point - origin
			var p := Vector2(offset.dot(right),-offset.dot(front))*0.65
			if p.length() > 67.0:
				line.append(p.limit_length(67.0))
				break
			if p.distance_to(line[-1]) > 0.1:
				line.append(p)
			if at <= 0.0 or at >= data.finish_distance:
				break
		if direction > 0:
			ahead = line
		else:
			behind = line

func _text(p: Vector2, value: String, px: int, tint: Color = WHITE, width: int = -1) -> void:
	draw_string(font,p,value,HORIZONTAL_ALIGNMENT_RIGHT if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,px,tint)

func _panel(p: Vector2,w: float,h: float) -> void:
	draw_colored_polygon(PackedVector2Array([p,p+Vector2(w,0),p+Vector2(w,h-12),p+Vector2(w-12,h),p+Vector2(0,h)]),INK)

func _draw() -> void:
	if data == null or state == null:
		return
	var k := minf(size.x/960.0,size.y/600.0)
	if k <= 0.0:
		return
	var area := size/k
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*k)
	var sector := data.sector_at(distance)
	_panel(Vector2(24,24),302,90)
	draw_rect(Rect2(24,24,5,90),GOLD)
	_text(Vector2(43,47),"VALLE ANDINO    /    %02d" % int(sector.id),13,GOLD)
	_text(Vector2(43,75),str(sector.name),21)
	_text(Vector2(212,47),"%.2f km" % (distance/1000.0),14,WHITE,98)
	var total := data.finish_distance
	for i in range(data.sectors.size()):
		var start := float(data.sectors[i].start)
		var end := float(data.sectors[i+1].start) if i+1<data.sectors.size() else total
		var x := 43.0+267.0*start/total
		var w := maxf(1.0,267.0*(end-start)/total-3.0)
		draw_rect(Rect2(x,92,w,5),Color("#4b5960"))
		draw_rect(Rect2(x,92,w*clampf((distance-start)/(end-start),0,1),5),GOLD)
	var center := Vector2(104,area.y-104)
	draw_set_transform(center*k,0.0,Vector2.ONE*k)
	draw_circle(Vector2.ZERO,76,Color("#0b151dba"),true,-1,true)
	draw_arc(Vector2.ZERO,75,0,TAU,96,Color("#ffffff55"),1.5,true)
	if behind.size()>1:
		draw_polyline(behind,Color("#8196a1"),5,true)
	if ahead.size()>1:
		draw_polyline(ahead,WHITE,6,true)
	draw_colored_polygon(PackedVector2Array([Vector2(0,-12),Vector2(10,10),Vector2(0,6),Vector2(-10,10)]),GOLD)
	draw_set_transform((area-Vector2(248,144))*k,0,Vector2.ONE*k)
	_panel(Vector2.ZERO,224,120)
	var rpm := clampf(state.engine_rpm/maxf(1,state.redline_rpm),0,1)
	for i in range(20):
		var tint := (RED if i>=16 else GOLD) if i<roundi(rpm*20) else Color("#41505a")
		draw_rect(Rect2(14+i*10,13,8,9),tint)
	_text(Vector2(11,85),"%03d" % roundi(absf(state.speed_kmh)),63,WHITE,137)
	_text(Vector2(92,107),"KM/H",14,MUTED,52)
	draw_rect(Rect2(162,35,48,55),RED if rpm>0.94 else GOLD)
	_text(Vector2(169,76),state.gear_display(),38,INK,29)
	_text(Vector2(14,107),"AUTO" if automatic else "MANUAL",13,GOLD)
	_text(Vector2(159,107),"MARCHA",11,MUTED)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	_panel(Vector2(area.x-157,24),133,33)
	_text(Vector2(area.x-145,46),"F9   CONTROLES",13)
	if help:
		_panel(Vector2(area.x-408,67),384,216)
		var lines := ["WASD / Flechas    Conducir","Espacio    Freno de mano      Mayús    Turbo","C    Cerca / Seguimiento / Alta","P    Piloto    F1–F6    Sector    R    Recuperar    X    Pista","F7    Luz      F8    Calidad","H    HUD      N    Rivales      Esc    Salir",debug_text]
		for i in range(lines.size()):
			_text(Vector2(area.x-390,96+i*28),lines[i],15,GOLD if i==6 else WHITE)
