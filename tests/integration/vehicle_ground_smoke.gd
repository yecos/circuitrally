extends SceneTree
## Los coches se dibujan apoyados en la calzada (#59): la parte baja de cada rueda
## visible queda a menos de TOLERANCE de la malla de la pista. Se miden coches parados:
## en marcha, la suspensión animada hunde o levanta las ruedas a propósito.

const TOLERANCE := 0.03
const WHEELS := ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]

func _init() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	current_scene = world
	var track := TrackSpline.new()
	track.auto_build_layout = "default"
	TrackVisuals3D.attach(track)
	world.add_child(track)
	await process_frame
	await physics_frame

	var player := ArcadeCarController3D.new()
	player.track = track
	player.input_enabled = false
	world.add_child(player)
	var spawn := track.get_world_transform_at_ratio(0.018)
	spawn.origin += Vector3.UP * player.ride_height
	player.global_transform = spawn
	player.reset_dynamics()
	VehiclePresenter3D.attach(player, player.state, VehicleLiveries.PLAYER, track)

	var rival := ArcadeCarController3D.new()
	rival.track = track
	rival.input_enabled = false
	world.add_child(rival)
	var rival_spawn := track.get_world_transform_at_ratio(0.30)
	rival_spawn.origin += Vector3.UP * rival.ride_height
	rival.global_transform = rival_spawn
	rival.reset_dynamics()
	VehiclePresenter3D.attach(rival, rival.state, VehicleLiveries.rival(0), track)

	for _i in range(120):
		await physics_frame

	var worst := 0.0
	for car: ArcadeCarController3D in [player, rival]:
		assert(is_equal_approx(car.state.ride_height, car.ride_height), "ride_height was not published")
		for wheel_name: String in WHEELS:
			var wheel := car.find_child(wheel_name, true, false) as Node3D
			assert(wheel != null, "Missing wheel pivot %s" % wheel_name)
			var gap := _wheel_bottom(wheel) - _road_height(track, wheel.global_position)
			assert(absf(gap) < TOLERANCE, "%s %s is %.3f m from the road" % [car.name, wheel_name, gap])
			worst = maxf(worst, absf(gap))

	print("HGE_VEHICLE_GROUND_OK worst_gap_m=", snappedf(worst, 0.001))
	world.queue_free()
	CleanExit.quit(self)

## Punto más bajo del neumático: centro de la rueda menos su radio. La caja envolvente
## girada no sirve: al rodar, sus esquinas sobresalen del neumático.
func _wheel_bottom(wheel: Node3D) -> float:
	var lowest := INF
	var meshes: Array = wheel.find_children("*", "MeshInstance3D", true, false)
	if wheel is MeshInstance3D:
		meshes.append(wheel)
	for node: MeshInstance3D in meshes:
		var aabb := node.get_aabb()
		var center := node.global_transform * aabb.get_center()
		var radius := maxf(aabb.size.y, aabb.size.z) * 0.5 * node.global_transform.basis.get_scale().y
		lowest = minf(lowest, center.y - radius)
	return lowest

## Altura de la calzada dibujada bajo un punto: rayo vertical contra las mallas de la pista.
func _road_height(track: TrackSpline, at: Vector3) -> float:
	var best := -INF
	for node: MeshInstance3D in track.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		var bounds := node.global_transform * node.get_aabb()
		if at.x < bounds.position.x or at.x > bounds.end.x or at.z < bounds.position.z or at.z > bounds.end.z:
			continue
		var inverse := node.global_transform.affine_inverse()
		var hit: Dictionary = node.mesh.generate_triangle_mesh().intersect_ray(
			inverse * (at + Vector3.UP * 3.0), (inverse.basis * Vector3.DOWN).normalized())
		if not hit.is_empty():
			best = maxf(best, (node.global_transform * Vector3(hit.position)).y)
	assert(best > -INF, "No road mesh under the wheel")
	return best
