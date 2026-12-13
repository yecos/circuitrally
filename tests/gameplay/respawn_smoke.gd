extends SceneTree
## La tecla X (acción "respawn") devuelve el coche al centro de la pista, parado y mirando
## hacia delante, respawn_back_distance_m por detrás del punto de la pista más cercano.
## Se comprueba en el circuito y en la ruta abierta de rally, con el coche fuera de la pista.

const DISTANCE_TOLERANCE := 3.0

func _init() -> void:
	InputActions.register_defaults()
	var world := Node3D.new()
	get_root().add_child(world)
	current_scene = world

	var circuit := TrackSpline.new()
	circuit.auto_build_layout = "default"
	world.add_child(circuit)
	var route := RallyRoute.new()
	route.name = "ValleAndino"
	route.position = Vector3(0.0, 0.0, 5000.0)
	world.add_child(route)
	await process_frame
	await physics_frame

	var circuit_result: Dictionary = await _check(world, circuit, 0.40)
	var route_result: Dictionary = await _check(world, route, 0.30)
	var start_result: Dictionary = await _check(world, route, 0.0005)

	print("HGE_RESPAWN_OK circuit_back=", snappedf(circuit_result.back, 0.1),
		" route_back=", snappedf(route_result.back, 0.1),
		" start_back=", snappedf(start_result.back, 0.1))
	world.queue_free()
	CleanExit.quit(self)

## Saca el coche 25 m de la pista en ratio, girado y en marcha, pulsa X y comprueba dónde queda.
func _check(world: Node3D, track: TrackSpline, ratio: float) -> Dictionary:
	var car := ArcadeCarController3D.new()
	car.track = track
	world.add_child(car)
	var length := track.get_length()
	var on_track := track.get_world_transform_at_ratio(ratio)
	var off := on_track
	off.origin += on_track.basis.x.normalized() * 25.0 + on_track.basis.y.normalized() * car.ride_height
	off.basis = off.basis.rotated(Vector3.UP, 1.3)
	car.global_transform = off
	car.reset_dynamics()
	car.longitudinal_speed = 15.0
	await physics_frame
	assert(not track.is_on_track(car.global_position), "el coche debía estar fuera de la pista")
	var before := track.get_progress_ratio(car.global_position) * length

	Input.action_press("respawn")
	await physics_frame
	await physics_frame
	Input.action_release("respawn")
	await physics_frame

	var position := car.global_position
	var after := track.get_progress_ratio(position) * length
	var expected_back := minf(car.respawn_back_distance_m, before)
	assert(car.respawn_count == 1, "X debe recolocar una sola vez por pulsación (%d)" % car.respawn_count)
	assert(track.is_on_track(position), "no volvió a la pista")
	assert(absf((before - after) - expected_back) < DISTANCE_TOLERANCE,
		"retrocedió %.1f m en lugar de %.1f m" % [before - after, expected_back])
	var track_forward := -track.get_world_transform_at_ratio(after / length).basis.z.normalized()
	var car_forward := -car.global_transform.basis.z.normalized()
	assert(car_forward.dot(track_forward) > 0.98, "no quedó mirando hacia delante")
	assert(car.speed_kmh < 2.0, "no quedó parado (%.1f km/h)" % car.speed_kmh)
	var height_error := absf(position.y - car.ride_height - track.get_drivable_surface_height(position))
	assert(height_error < 0.10, "altura incorrecta sobre la calzada (%.2f m)" % height_error)
	car.queue_free()
	await physics_frame
	return {"back": before - after}
