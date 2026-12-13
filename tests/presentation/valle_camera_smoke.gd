extends SceneTree
## A moving target must not pull away from the close rig at racing speeds.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var car := Node3D.new()
	root.add_child(car)
	car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var rig := RaceCamera3D.new()
	rig.target = car
	rig.state = VehicleState.new()
	rig.lock_translation = true
	rig.height = 1.98
	rig.follow_distance = 4.65
	rig.look_ahead = 2.98
	rig.speed_look_gain = 0.85
	rig.speed_shake_strength = 0.0
	root.add_child(rig)
	rig.set_process(false)
	rig.global_position = Vector3(0.0,rig.height,rig.follow_distance)
	rig.reset_anchor(car.global_position)
	rig.state.speed_kmh = 162.0
	for i in range(120):
		car.position.z -= 0.75
		rig._process(1.0/60.0)
		assert(absf(rig.global_position.z-car.global_position.z-rig.follow_distance)<0.01)
		assert(rig.is_position_in_frustum(car.global_position))
	# The other modes retain the original, damped follow movement.
	rig.lock_translation = false
	car.position.z -= 0.75
	rig._process(1.0/60.0)
	assert(rig.global_position.z-car.global_position.z > rig.follow_distance+0.1)
	print("HGE_VALLE_CAMERA_OK speed=",rig.state.speed_kmh)
	quit()
