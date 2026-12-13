extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var route := RallyRoute.new()
	root.add_child(route)
	var hud := preload("res://presentation/ui/valle_hud.gd").new()
	hud.data = route.data
	hud.state = VehicleState.new()
	root.add_child(hud)
	hud.locate(0.0)
	assert(hud.behind.size()==1)
	for sector: Dictionary in route.data.sectors:
		var at := 0.5*(float(sector.start)+float(sector.end))
		hud.locate(at)
		assert(hud.ahead.size()>1 and hud.behind.size()>1)
		assert(hud.ahead[1].y < 0.0 and hud.behind[1].y > 0.0)
		for line: PackedVector2Array in [hud.ahead,hud.behind]:
			for p in line:
				assert(p.is_finite() and p.length()<67.01)
		hud.help = not hud.help
		hud.queue_redraw()
		await process_frame
	hud.locate(route.stage_length()+10.0)
	assert(hud.ahead.size()==1)
	print("HGE_VALLE_HUD_OK sectors=",route.data.sectors.size())
	quit()
