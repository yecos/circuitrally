extends SceneTree
## Muestra las medidas de conducción. Informativo: no exige valores concretos.

func _init() -> void:
	var result := VehicleBenchmark.run()
	print(
		"HGE_V71_BASELINE ",
		"0-100=", snappedf(result.zero_to_hundred_s, 0.01),
		"s brake100-0=", snappedf(result.braking_time_s, 0.01),
		"s brake_dist=", snappedf(result.braking_distance_m, 0.1),
		"m step_slip=", snappedf(result.step_slip_deg, 0.1),
		" step_yaw=", snappedf(result.step_yaw_deg_s, 0.1),
		" drift_slip=", snappedf(result.drift_slip_deg, 0.1),
		" drift_yaw=", snappedf(result.drift_yaw_deg_s, 0.1),
		" drift_area=", snappedf(result.drift_area, 0.01),
		" recovery=", snappedf(result.drift_recovery_s, 0.01),
		"s shifts=", result.shifts_s
	)
	quit(0)
