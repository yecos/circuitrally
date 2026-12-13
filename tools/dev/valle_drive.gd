extends SceneTree
## Timed drive with the same camera and vehicle as the playable scene.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var stage = load("res://scenes/development/valle_andino_playtest.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	stage.label.hide()
	stage._spawn(395.0)
	for i in range(45):
		await process_frame
	stage.player.autopilot_enabled = true
	var samples: Array[float] = []
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < 18000000:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append((now-last)*0.001)
		last = now
	samples.sort()
	var n := samples.size()
	print("DRIVE ",root.size," frames=",n," end_m=",stage.distance," median_ms=",samples[n/2]," p95_ms=",samples[int(n*0.95)]," max_ms=",samples[-1]," loaded=",stage.built.has(3))
	quit(0 if stage.distance > 500.0 and stage.built.has(3) else 1)
