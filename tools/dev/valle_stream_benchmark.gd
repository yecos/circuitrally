extends SceneTree
## Render actual playtest, advance across a streaming boundary and record frame times.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	root.size=Vector2i(1280,720)
	var stage=load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(stage)
	current_scene=stage
	if stage.loading:
		await stage.loaded
	stage.player.input_enabled=false
	stage.instruments = stage.Instruments.NONE
	stage._apply_instruments()
	stage._spawn(485.0)
	for i in range(45):
		await process_frame
	var samples: Array[float]=[]
	var started:=Time.get_ticks_usec()
	var last:=started
	stage.player.global_transform=stage.route.spawn_transform(510.0,stage.player.ride_height)
	stage.player.reset_dynamics()
	stage.player.reset_physics_interpolation()
	while Time.get_ticks_usec()-started<12000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		samples.append((now-last)/1000.0)
		last=now
	samples.sort()
	var n:=samples.size()
	print("VALLE_STREAM_BENCH mode=", "sync" if OS.get_cmdline_user_args().has("sync-stream") else "async"," frames=",n," p50_ms=",samples[n/2]," p95_ms=",samples[int(n*0.95)]," max_ms=",samples[-1]," next_ready=",stage.built.has(3))
	assert(stage.built.has(3))
	quit()
