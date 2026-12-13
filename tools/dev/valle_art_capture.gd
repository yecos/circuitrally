extends SceneTree
## Capture actual playtest from the race camera, without HUD or post-processing.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if args.size()>0 else "user://valle-art-captures"
	DirAccess.make_dir_recursive_absolute(folder)
	root.size=Vector2i(1280,720)
	var stage = load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(stage)
	current_scene=stage
	stage.player.input_enabled=false
	stage.label.hide()
	var distances: Array = args.slice(1) if args.size()>1 else ["5","5300","10310","14200","22000","24985"]
	for d in distances:
		stage._spawn(float(d))
		stage.player.reset_physics_interpolation()
		for i in range(15):
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path := "%s/%05d.png" % [folder,int(float(d))]
		var result := img.save_png(path)
		print("VALLE_ART_CAPTURE ",path," result=",result)
		assert(result==OK)
	quit()
