class_name RallyVisualLayer
extends SegmentStreamLayer
## Capa de streaming con las mallas de RallyWorld3D (carretera y terreno detallado).

var world: RallyWorld3D

static func create(rally_world: RallyWorld3D) -> RallyVisualLayer:
	var layer := RallyVisualLayer.new()
	layer.layer_name = "visual"
	layer.world = rally_world
	return layer

func prepare_threads() -> void:
	world.prepare_threads()

func prepare_segment(index: int) -> Variant:
	return world.prepare_segment(index)

func commit_segment(_index: int, prepared: Variant) -> void:
	world.commit_segment(prepared as Dictionary)

func release_segment(index: int) -> void:
	world.free_segment(index)
