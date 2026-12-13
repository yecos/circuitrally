extends SceneTree
## Godot --fixed-fps 30 --script tools/dev/valle_showreel.gd
## Each shot uses the real vehicle, camera and automatic driver.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,720)
	var stage = load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	var folder := ProjectSettings.globalize_path("res://.godot/valle_reel")
	DirAccess.make_dir_recursive_absolute(folder)
	var frame := 0
	for shot in [[5.0,0,180],[603.0,1,135],[22025.0,0,150]]:
		stage.player.autopilot_enabled = false
		stage.player.input_enabled = false
		stage.art_profile.mode = shot[1]
		stage.label.visible = frame == 0
		stage._spawn(shot[0])
		stage.player.reset_physics_interpolation()
		for i in range(24):
			await process_frame
		stage.player.input_enabled = true
		stage.player.autopilot_enabled = true
		for i in range(shot[2]):
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image.save_jpg("%s/%04d.jpg" % [folder,frame],0.96) != OK:
				quit(1)
				return
			frame += 1
		print("VALLE_SHOT ",shot[0]," to ",stage.distance," frames=",frame)
		if stage.distance < shot[0]+5.0:
			quit(2)
			return
	quit()
