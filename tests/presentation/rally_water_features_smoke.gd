extends SceneTree
const WATER=preload("res://presentation/tracks/rally/rally_water_features.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var route:=RallyRoute.new()
	root.add_child(route)
	var falls:=0
	var streams:=0
	for i in range(route.data.segments.size()):
		var parent:=Node3D.new()
		root.add_child(parent)
		var counts:=WATER.build(route,parent,i)
		falls+=int(counts.waterfalls)
		streams+=int(counts.streams)
		assert(parent.find_children("*","CollisionShape3D",true,false).is_empty())
		parent.free()
	print("VALLE_WATER_TOTAL falls=",falls," streams=",streams)
	if falls==0 or streams==0:
		quit(1)
	else:
		print("VALLE_WATER_SMOKE_OK")
		print("HGE_RALLY_WATER_FEATURES_SMOKE_OK")
		quit(0)
