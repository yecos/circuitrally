class_name TerrainProfile
extends RefCounted
## Altura del terreno en metros. La comparten la física, la pista y las mallas.

static func height_at(x: float, z: float) -> float:
	var rolling := sin(x * 0.048) * 0.72 + cos(z * 0.052) * 0.52
	var crossing := sin((x + z) * 0.027) * 0.46
	var hill_a := exp(-((x - 30.0) * (x - 30.0) + (z + 22.0) * (z + 22.0)) / 1050.0) * 1.8
	var hill_b := exp(-((x + 35.0) * (x + 35.0) + (z - 27.0) * (z - 27.0)) / 860.0) * 1.35
	return rolling + crossing + hill_a + hill_b - 0.45
