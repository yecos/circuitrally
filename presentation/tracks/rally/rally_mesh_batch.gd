class_name RallyMeshBatch3D
extends RefCounted
## Acumula triángulos por material y los entrega como una sola ArrayMesh con una
## superficie por material. Los cuadriláteros se orientan solos hacia la normal dada.

var _tools := {}
var _materials := {}
var triangles := 0
## Se resta a todos los vértices: el nodo que use la malla va en esta posición, así
## los rangos de visibilidad se miden desde la pieza y no desde el origen.
var offset := Vector3.ZERO

func _tool(key: String, material: Material) -> SurfaceTool:
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_materials[key] = material
	return _tools[key]

## Triángulo con normales por vértice; se gira si mira al lado contrario de facing.
func triangle(key: String, material: Material, a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, facing: Vector3) -> void:
	var st := _tool(key, material)
	# Godot toma como cara frontal la que se ve en sentido horario.
	if (b - a).cross(c - a).dot(facing) > 0.0:
		var t := b; b = c; c = t
		var tn := nb; nb = nc; nc = tn
		var tu := ub; ub = uc; uc = tu
	st.set_normal(na); st.set_uv(ua); st.add_vertex(a - offset)
	st.set_normal(nb); st.set_uv(ub); st.add_vertex(b - offset)
	st.set_normal(nc); st.set_uv(uc); st.add_vertex(c - offset)
	triangles += 1

## Cuadrilátero a-b-c-d (en orden alrededor del borde).
func quad(key: String, material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3,
		ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO) -> void:
	var facing := (na + nb + nc + nd).normalized()
	triangle(key, material, a, b, c, na, nb, nc, ua, ub, uc, facing)
	triangle(key, material, a, c, d, na, nc, nd, ua, uc, ud, facing)

## Cuadrilátero plano con una sola normal.
func flat_quad(key: String, material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	quad(key, material, a, b, c, d, normal, normal, normal, normal)

func is_empty() -> bool:
	return _tools.is_empty()

func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var keys := _tools.keys()
	keys.sort()
	for key: String in keys:
		var st: SurfaceTool = _tools[key]
		st.index()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[key])
		mesh.surface_set_name(mesh.get_surface_count() - 1, key)
	return mesh
