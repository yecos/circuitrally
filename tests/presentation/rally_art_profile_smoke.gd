extends SceneTree
const ART = preload("res://presentation/tracks/rally/rally_art_profile.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var route := RallyRoute.new()
	root.add_child(route)
	var rig := LightingRig3D.new()
	root.add_child(rig)
	var art = ART.new()
	art.attach(rig)
	for sector: Dictionary in route.data.sectors:
		var d := (float(sector.start)+float(sector.end))*0.5
		var p := ART.profile_at(route.data,d)
		art.apply(route.data,d)
		assert(p.density>0.0)
		assert(is_equal_approx(art.env.fog_density,p.density))
		print("VALLE_ART_PROFILE ",sector.name," fog=",p.density)
	for i in range(1,route.data.sectors.size()):
		var d := float(route.data.sectors[i].start)
		var a := ART.profile_at(route.data,d-1.0)
		var b := ART.profile_at(route.data,d+1.0)
		assert(absf(a.density-b.density)<0.00002)
		assert(absf(a.energy-b.energy)<0.01)
	var p := ART.profile_at(route.data,14200.0)
	assert(p.density>ART.profile_at(route.data,5.0).density)
	art.apply(route.data,5.0)
	var day_energy: float = art.sun.light_energy
	art.mode = ART.LightMode.SUNSET
	art.apply(route.data,5.0)
	assert(art.sun.rotation_degrees.x > -20.0)
	art.mode = ART.LightMode.OVERCAST
	art.apply(route.data,5.0)
	assert(art.sun.light_energy < day_energy)
	art.mode = ART.LightMode.DAY
	art.apply(route.data,5.0)
	assert(is_equal_approx(day_energy,art.sun.light_energy))
	print("VALLE_ART_PROFILE_OK six palettes, continuous boundaries")
	print("HGE_RALLY_ART_PROFILE_SMOKE_OK")
	quit()
