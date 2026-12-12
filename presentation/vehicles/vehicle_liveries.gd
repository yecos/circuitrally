class_name VehicleLiveries
extends RefCounted
## Colores de carrocería de la parrilla.

const PLAYER := Color("#ef4052")
const RIVALS: Array[Color] = [
	Color("#2f7fff"),
	Color("#ffd33f"),
	Color("#a858e8"),
	Color("#35c977"),
	Color("#f5f5f2")
]

static func rival(index: int) -> Color:
	return RIVALS[posmod(index, RIVALS.size())]
