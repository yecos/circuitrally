extends SceneTree
const TOWN=preload("res://presentation/tracks/rally/rally_town_art.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var route:=RallyRoute.new()
	root.add_child(route)
	var sidewalks:=0
	var precincts:=0
	for i in range(3):
		var parent:=Node3D.new()
		root.add_child(parent)
		var counts:=TOWN.build(route,parent,i,func(_name:String,_lod:int)->Mesh: return BoxMesh.new())
		sidewalks+=int(counts.sidewalks)
		precincts+=int(counts.precincts)
		if i==0:
			assert(parent.has_node("TownArt/PuebloChurch"))
			var flags := parent.get_node("TownArt/FestivalPennants") as MeshInstance3D
			assert(flags.mesh.get_faces().size() >= 28*3)
			assert(flags.visibility_range_end > 0.0)
		parent.free()
	assert(sidewalks>600)
	assert(precincts==2)
	print("VALLE_TOWN_SMOKE_OK sidewalks=",sidewalks," precincts=",precincts)
	print("HGE_RALLY_TOWN_ART_SMOKE_OK")
	quit()
