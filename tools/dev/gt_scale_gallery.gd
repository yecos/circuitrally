extends SceneTree
## Static art review only. Keep the playable scene and the collision box unchanged.
func _initialize() -> void:
	call_deferred("run")

func snap(name: String) -> void:
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("res://.godot/gt_review/"+name+".png")
	assert(result==OK)
	print("GT_VIEW ",name)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.godot/gt_review"))
	root.size = Vector2i(1280,720)
	var stage = load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	if stage.loading:
		await stage.loaded
	stage.player.input_enabled = false
	stage.player.visible = false
	for ai in stage.rivals:
		ai.hide()
	stage.instruments = stage.Instruments.NONE
	stage._apply_instruments()
	stage.camera.set_process(false)
	stage.set_process(false)
	var camera: Camera3D = stage.camera
	var cars: Array[Node3D] = []
	for i in range(1,5):
		for scale_factor: float in [0.70,1.0]:
			var model := load("res://assets/vehicles/gt_r%d/gt_r%d_lod0.glb" % [i,i]).instantiate() as Node3D
			stage.add_child(model)
			RaceCarVisual3D.satin_finish(model)
			model.hide()
			cars.append(model)
	var narrow := 0.0
	for d in range(6500,16000,5):
		var sample: Dictionary = stage.route.data.sample_at(d)
		if absf(sample.width-7.0)<0.001 and absf(sample.grade)<0.045 and absf(sample.curvature)<0.005 and sample.surface=="asphalt" and not int(sample.flags)&(RallyRouteData.FLAG_TUNNEL|RallyRouteData.FLAG_BRIDGE):
			narrow = d
			break
	assert(narrow>0)
	for d: float in [46.0,narrow]:
		stage._spawn(d)
		stage.update_lods()
		for i in range(12):
			await process_frame
		var f: Dictionary = stage.route.data.sample_at(d)
		var point: Vector3 = f.point
		var basis := Basis(f.right,f.normal,-f.forward).orthonormalized()
		var width := float(f.width)
		print("GT_ROAD ",d," width=",width)
		for i in range(4):
			var small := cars[2*i]
			var full := cars[2*i+1]
			for j in range(2):
				var model := cars[2*i+j]
				var factor := 0.70 if j==0 else 1.0
				model.global_transform = Transform3D(basis.scaled_local(Vector3.ONE*factor),point+basis.x*(j*2-1)*width*0.25)
				model.show()
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.size = 6.2
			camera.global_transform = Transform3D(Basis(basis.x,-basis.z,basis.y),point+basis.y*10.0)
			await snap("r%d_%s" % [i+1,"town" if d==46.0 else "pass"])
			small.hide()
			full.hide()
			if d!=46.0:
				continue
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			for j in range(2):
				var model := cars[2*i+j]
				model.global_position = point
				model.show()
				camera.fov = stage.camera.base_fov
				camera.global_position = point+basis*Vector3(0,stage.camera.height+stage.player.ride_height,stage.camera.follow_distance)
				camera.look_at(point+basis*Vector3(0,0.4+stage.player.ride_height,-stage.camera.look_ahead),basis.y)
				await snap("r%d_rear%d" % [i+1,j])
				if j==1:
					camera.global_position = point+basis*Vector3(0,2.28,5.60)
					camera.look_at(point+basis*Vector3(0,0.47,-2.7),basis.y)
					await snap("r%d_fit" % (i+1))
					camera.fov = 32.0
					for view: String in ["front","side"]:
						var pos := Vector3(4.7,2.05,-5.6) if view=="front" else Vector3(6.7,1.15,0.0)
						camera.global_position = point+basis*pos
						camera.look_at(point+basis.y*0.69,basis.y)
						await snap("r%d_%s" % [i+1,view])
					if i==1:
						var wheel := model.find_child("Wheel_FL",true,false) as Node3D
						var piece := model.find_child("BodyPart_11",true,false) as MeshInstance3D
						camera.global_position = point+basis*Vector3(-2.45,0.54,-2.03)
						camera.look_at(point+basis*Vector3(-0.82,0.36,-1.14),basis.y)
						await snap("r2_straight")
						wheel.rotation.y = deg_to_rad(28.0)
						await snap("r2_turn")
						piece.hide()
						await snap("r2_isolated")
						piece.show()
						wheel.rotation.y = 0.0
				model.hide()
	quit()
