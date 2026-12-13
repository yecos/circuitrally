extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var route := RallyRoute.new()
	root.add_child(route)
	var data := route.data
	var report := {"cars":[],"roads":[]}
	for sector: Dictionary in data.sectors:
		var widths: Array[float] = []
		for d in range(ceili(sector.start),mini(ceili(sector.end),ceili(data.finish_distance))):
			widths.append(data.sample_at(d).width)
		widths.sort()
		var row := {"name":sector.name,"min":widths[0],"median":widths[widths.size()/2],"max":widths[-1]}
		report.roads.append(row)
		print(row)
	for car in range(1,5):
		for lod in range(3):
			var node := load("res://assets/vehicles/gt_r%d/gt_r%d_lod%d.glb" % [car,car,lod]).instantiate() as Node3D
			root.add_child(node)
			var wheels := AssetLibrary3D.car_wheels(node)
			var lo := Vector3.INF
			var hi := -Vector3.INF
			var bottoms := [INF,INF,INF,INF]
			var body_y := INF
			var tris := 0
			for child in node.find_children("*","MeshInstance3D",true,false):
				var part := child as MeshInstance3D
				var wheel := -1
				for i in range(4):
					if wheels[i].is_ancestor_of(part) or wheels[i]==part:
						wheel = i
				for surface in range(part.mesh.get_surface_count()):
					var arrays := part.mesh.surface_get_arrays(surface)
					var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
					tris += (vertices.size() if idx.is_empty() else idx.size())/3
					var transform := part.global_transform
					for v in vertices:
						var p := transform*v
						lo=lo.min(p)
						hi=hi.max(p)
						if wheel>=0:
							bottoms[wheel]=minf(bottoms[wheel],p.y)
						else:
							body_y=minf(body_y,p.y)
			var size := hi-lo
			var wb := absf(wheels[0].global_position.z+wheels[1].global_position.z-wheels[2].global_position.z-wheels[3].global_position.z)*0.5
			var row := {"car":car,"lod":lod,"width":size.x,"height":size.y,"length":size.z,"base":wb,"body_y":body_y,"tires":bottoms,"triangles":tris}
			report.cars.append(row)
			print(row)
			node.free()
	var out := FileAccess.open("res://.godot/gt_scale.json",FileAccess.WRITE)
	out.store_string(JSON.stringify(report,"  "))
	out.close()
	quit()
