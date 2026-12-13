extends SceneTree
const DRESSING = preload("res://presentation/tracks/rally/rally_event_dressing.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var route := RallyRoute.new()
	root.add_child(route)
	var totals := {"gates":0,"zones":0,"service":0,"markers":0,"parts":0}
	for i in range(route.data.segments.size()):
		var parent := Node3D.new()
		root.add_child(parent)
		var counts := DRESSING.build(route,parent,i)
		for key in totals:
			totals[key]+=counts[key]
		parent.free()
	print("VALLE_EVENT_TOTAL ",totals)
	assert(totals.gates==2)
	assert(totals.service==2)
	assert(totals.zones>0)
	assert(totals.parts>100)
	print("HGE_RALLY_EVENT_DRESSING_OK gates=", totals.gates, " parts=", totals.parts)
	quit()
