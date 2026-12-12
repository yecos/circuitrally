extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	for c in range(1,5):
		for l in range(3):
			var path = "res://assets/vehicles/gt_r%d/gt_r%d_lod%d.glb" % [c,c,l]
			var model = load(path).instantiate()
			root.add_child(model)
			for n in ["Wheel_FL","Wheel_FR","Wheel_RL","Wheel_RR"]:
				var w = model.find_child(n,true,false)
				assert(w != null)
				var origin = w.global_position
				assert((origin.x < 0) == n.ends_with("L"))
				assert((origin.z < 0) == n.begins_with("Wheel_F"))
				w.rotate_object_local(Vector3.RIGHT,1.0)
				assert(w.global_position.is_equal_approx(origin))
			print("GT-R",c," LOD ",l," PASS")
			model.free()
	print("HGE_GT_COLLECTION_OK")
	quit()
