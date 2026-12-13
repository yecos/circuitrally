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
			var weights: PackedVector2Array = flags.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			assert(weights.count(Vector2.ZERO)==2*weights.count(Vector2.RIGHT))
			assert(weights.size()>0)
			var walk := parent.get_node("TownArt/Sidewalk") as MeshInstance3D
			assert(walk.mesh.get_faces().size()==int(counts.sidewalks)*30)
			TOWN.awnings(parent,[Transform3D.IDENTITY],[6.4,7.0,5.9],true)
			var canopy := parent.get_node("TownCanvas") as MeshInstance3D
			assert(canopy.mesh.get_aabb().position.y>2.0)
			assert(canopy.mesh.get_faces().size()==165)
			assert(canopy.visibility_range_end>0.0)
		parent.free()
	assert(sidewalks>600)
	assert(precincts==2)
	print("VALLE_TOWN_SMOKE_OK sidewalks=",sidewalks," precincts=",precincts)
	print("HGE_RALLY_TOWN_ART_SMOKE_OK")
	quit()
