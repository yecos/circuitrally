extends SceneTree
const MODELS=preload("res://presentation/tracks/rally/rally_nature_models.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	for name: String in MODELS.SPECIES:
		var previous:=999999
		for lod in range(3):
			var mesh: Mesh=MODELS.tree(name,lod)
			assert(mesh.get_surface_count()==2)
			assert(mesh.get_aabb().size.y>7.0)
			var triangles:=0
			for surface in range(2):
				triangles+=mesh.surface_get_array_len(surface)/3
			assert(triangles<previous)
			previous=triangles
			print("VALLE_NATURE_MESH ",name," LOD",lod," triangles=",triangles," bounds=",mesh.get_aabb())
	var previous:=999999
	for lod in range(3):
		var mesh: Mesh=MODELS.rock(lod)
		var triangles: int=int(mesh.surface_get_array_len(0)/3)
		assert(triangles<previous and triangles>0)
		previous=triangles
		assert(mesh.get_aabb().size.y>2.0)
		print("VALLE_NATURE_ROCK LOD",lod," triangles=",triangles)
	print("VALLE_NATURE_MODELS_OK")
	print("HGE_RALLY_NATURE_MODELS_SMOKE_OK")
	quit()
