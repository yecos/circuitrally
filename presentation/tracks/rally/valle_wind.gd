extends RefCounted

const WIND := preload("res://presentation/tracks/rally/valle_wind.gdshader")

static func material(amplitude: float, cutoff: float, fabric := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WIND
	mat.set_shader_parameter("amplitude",amplitude)
	mat.set_shader_parameter("cutoff",cutoff)
	mat.set_shader_parameter("fabric",fabric)
	return mat
