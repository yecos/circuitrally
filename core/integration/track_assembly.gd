class_name TrackAssembly
extends RefCounted
## Une la geometría de un circuito con sus colisiones y su aspecto.

static func attach(track: TrackSpline) -> void:
	TrackBarriers3D.attach(track)
	TrackVisuals3D.attach(track)
