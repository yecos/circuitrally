class_name TrackBarriers3D
extends Node3D
## Barreras físicas del circuito. Su aspecto está en TrackVisuals3D; ambas usan las
## posiciones que calcula TrackSpline.

var track: TrackSpline

static func attach(track_data: TrackSpline) -> TrackBarriers3D:
	var builder := TrackBarriers3D.new()
	builder.name = "TrackBarriers"
	builder.track = track_data
	track_data.add_child(builder)
	return builder

func _ready() -> void:
	track.track_rebuilt.connect(rebuild)
	if track.get_length() > 0.0:
		rebuild()

func rebuild() -> void:
	var old := get_node_or_null("GuardrailCollision")
	if old:
		old.free()
	var length := track.get_length()

	# Physical enclosure uses overlapping short boxes. This prevents collision gaps
	# even through high-curvature sections and banking transitions.
	var body := StaticBody3D.new()
	body.name = "GuardrailCollision"
	add_child(body)

	var collision_spacing := 3.0 if track.active_layout == "red_blue_pro" else 1.65
	var collision_segments := int(ceil(length / collision_spacing))
	for i in range(collision_segments):
		var distance := minf((float(i) + 0.5) * collision_spacing, length - 0.01)
		var ratio := distance / maxf(length, 0.001)
		var frame := track.sample_frame(distance)
		var base_offset := track.base_barrier_offset(ratio)

		if not track.barrier_conflicts(frame, -1.0, base_offset, distance):
			_add_barrier_collision(body, frame, -1.0, base_offset, collision_spacing, "L", i)

		if not track.is_pit_gate(ratio) and not track.barrier_conflicts(frame, 1.0, base_offset, distance):
			_add_barrier_collision(body, frame, 1.0, base_offset, collision_spacing, "R", i)

		if track.is_pit_active(ratio):
			var outer_offset := track.get_barrier_offset(1.0, ratio)
			if outer_offset > base_offset + 0.6 and not track.barrier_conflicts(frame, 1.0, outer_offset, distance):
				_add_barrier_collision(body, frame, 1.0, outer_offset, collision_spacing, "PIT_R", i)

func _add_barrier_collision(
	body: StaticBody3D,
	frame: Dictionary,
	side: float,
	offset: float,
	spacing: float,
	label: String,
	index: int
) -> void:
	var shape_node := CollisionShape3D.new()
	shape_node.name = "Barrier_%s_%04d" % [label, index]
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.48, 1.30, spacing + 0.72)
	shape_node.shape = shape
	shape_node.transform = track.barrier_transform(frame, side, offset, 0.64)
	body.add_child(shape_node)
