class_name RallyAssetCatalog
extends RefCounted
## Catálogo de recursos de las rutas de rally (RALLY-08, #47).
##
## Cada entrada declara familia, medidas y anclaje. Hoy usa una malla provisional
## hecha con primitivas. Para sustituirla por el modelo de Blender basta con dejar
## res://assets/rally/<id>.glb con estas reglas, sin tocar el código:
## - Anclaje: el origen está en el centro de la base, sobre el suelo (y = 0). Los
##   edificios llevan un cimiento de hasta 1 m bajo el anclaje para los desniveles.
## - Frente hacia -Z: al colocarlo, -Z mira a la calzada (o al coche que llega en
##   los pórticos). En las piezas lineales (guardarraíl, muro) el largo va en X.
## - Medidas: las de `size` (ancho X, alto sobre el anclaje Y, fondo Z), con un
##   25 % de tolerancia. Aleros, balcones y cimientos cuentan dentro de ella.
## - Una sola malla por recurso (todas sus superficies en un MeshInstance3D): se
##   dibuja con MultiMesh.
##
## Las mallas se crean en el hilo principal (warm_up) y luego solo se leen.

const REPLACEMENT_ROOT := "res://assets/rally/"
## Cuánto puede hundirse un recurso bajo su anclaje (cimientos).
const MAX_FOOTING := 1.0

## id -> [familia, nombre, tamaño (m), distancia de dibujo (m), sombra]
const ENTRIES := {
	# Arquitectura colonial
	"casa_colonial": ["colonial", "Casa colonial de dos plantas", Vector3(12, 7.5, 9), 1400.0, true],
	"iglesia_colonial": ["colonial", "Iglesia colonial", Vector3(16, 24, 28), 3000.0, true],
	"kiosko_plaza": ["colonial", "Quiosco de la plaza", Vector3(6, 5.5, 6), 700.0, true],
	# Fincas
	"casa_finca": ["finca", "Casa de finca cafetera", Vector3(14, 7, 10), 1600.0, true],
	"secadero_cafe": ["finca", "Secadero de café", Vector3(10, 4, 6), 900.0, true],
	# Vegetación
	"cafeto": ["vegetacion", "Cafeto", Vector3(1.4, 1.8, 1.4), 260.0, false],
	"platanera": ["vegetacion", "Platanera", Vector3(3.5, 4.5, 3.5), 500.0, false],
	"eucalipto": ["vegetacion", "Eucalipto", Vector3(6, 22, 6), 1500.0, true],
	"palma_cera": ["vegetacion", "Palma de cera", Vector3(5, 26, 5), 1800.0, true],
	"arbol_niebla": ["vegetacion", "Árbol de bosque de niebla", Vector3(9, 15, 9), 1400.0, true],
	"helecho_arboreo": ["vegetacion", "Helecho arbóreo", Vector3(4, 5.5, 4), 500.0, false],
	"frailejon": ["vegetacion", "Frailejón", Vector3(1, 1.9, 1), 300.0, false],
	"arbusto": ["vegetacion", "Arbusto", Vector3(2, 1.3, 2), 300.0, false],
	"pajonal": ["vegetacion", "Mata de pajonal o pasto", Vector3(1.3, 0.7, 1.3), 200.0, false],
	# Rocas
	"roca": ["rocas", "Roca", Vector3(2.2, 1.4, 2), 450.0, false],
	"roca_grande": ["rocas", "Bloque de roca", Vector3(6, 4, 5), 1200.0, true],
	# Seguridad y señalización
	"guardarrail": ["guardarrail", "Tramo de guardarraíl de 4 m", Vector3(4, 0.8, 0.35), 400.0, false],
	"muro_piedra": ["muros", "Tramo de muro de piedra de 4 m", Vector3(4, 1.1, 0.6), 500.0, false],
	"senal_curva": ["senales", "Señal de curva peligrosa (chevrón)", Vector3(0.9, 2.3, 0.12), 350.0, false],
	"hito_km": ["senales", "Hito kilométrico", Vector3(0.45, 1.2, 0.25), 250.0, false],
	"poste_electrico": ["postes", "Poste eléctrico de concreto", Vector3(1.6, 10, 0.3), 900.0, false],
	# Público y pórticos
	"grupo_publico": ["publico", "Grupo de público", Vector3(6, 1.8, 1.5), 400.0, false],
	"portico": ["porticos", "Pórtico de salida, meta y sector", Vector3(15, 7.5, 1.2), 1500.0, true],
	# Mobiliario urbano
	"farol": ["mobiliario", "Farol colonial", Vector3(0.5, 4.2, 0.5), 450.0, false],
	"banca": ["mobiliario", "Banca", Vector3(1.8, 0.9, 0.6), 200.0, false],
	"carpa_servicio": ["mobiliario", "Carpa de asistencia", Vector3(6, 3.6, 6), 700.0, true],
}

## Puentes y túneles no están aquí: su forma depende del trazado y la genera
## RallyRoadBuilder3D (tablero, pretiles, pilas, bóveda, luces y portales).
const ROUTE_STRUCTURES := ["puente", "tunel"]

static var _meshes := {}
static var _material: StandardMaterial3D

static func ids() -> Array:
	return ENTRIES.keys()

static func family(id: String) -> String:
	return ENTRIES[id][0]

static func display_name(id: String) -> String:
	return ENTRIES[id][1]

static func size(id: String) -> Vector3:
	return ENTRIES[id][2]

static func draw_distance(id: String) -> float:
	return ENTRIES[id][3]

static func casts_shadow(id: String) -> bool:
	return ENTRIES[id][4]

static func families() -> Array[String]:
	var out: Array[String] = []
	for id: String in ENTRIES:
		if not out.has(family(id)):
			out.append(family(id))
	return out

static func replacement_path(id: String) -> String:
	return REPLACEMENT_ROOT + id + ".glb"

static func is_provisional(id: String) -> bool:
	return not ResourceLoader.exists(replacement_path(id))

## Crea todas las mallas. Solo en el hilo principal, antes de usar los hilos.
static func warm_up() -> void:
	for id: String in ENTRIES:
		mesh(id)

static func clear() -> void:
	_meshes.clear()
	_material = null

static func mesh(id: String) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var result: Mesh = _load_replacement(id)
	if result == null:
		result = _provisional(id)
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_meshes[id] = result
	return result

static func _load_replacement(id: String) -> Mesh:
	var path := replacement_path(id)
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found == null:
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh:
			found = (node as MeshInstance3D).mesh
		stack.append_array(node.get_children())
	root.free()
	if found == null:
		push_warning("%s no tiene ninguna malla: se usa la provisional" % path)
	return found

static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.88
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material

# --- Mallas provisionales -----------------------------------------------------

static func _provisional(id: String) -> ArrayMesh:
	var m := _Shape.new()
	match id:
		"casa_colonial": _house(m, Vector3(12, 7.5, 9), Color("#f1ece1"), Color("#a5482e"), 2)
		"iglesia_colonial": _church(m)
		"kiosko_plaza": _kiosk(m)
		"casa_finca": _house(m, Vector3(14, 7, 10), Color("#f4f0e4"), Color("#8a3b28"), 2, Color("#2e7d4f"))
		"secadero_cafe": _drying_shed(m)
		"cafeto": _bush(m, 0.7, 1.8, Color("#2f6b34"), 5)
		"platanera": _banana(m)
		"eucalipto": _tree(m, 0.35, 22.0, 3.0, 10.0, Color("#b9ad94"), Color("#6f8f6a"))
		"palma_cera": _wax_palm(m)
		"arbol_niebla": _tree(m, 0.5, 15.0, 4.5, 8.0, Color("#5b4a3a"), Color("#2c5e3a"))
		"helecho_arboreo": _tree_fern(m)
		"frailejon": _frailejon(m)
		"arbusto": _bush(m, 1.0, 1.3, Color("#4f6b38"), 6)
		"pajonal": _grass(m)
		"roca": _rock(m, Vector3(2.2, 1.4, 2.0), Color("#7b776f"))
		"roca_grande": _rock(m, Vector3(6, 4, 5), Color("#6c675f"))
		"guardarrail": _guardrail(m)
		"muro_piedra": _stone_wall(m)
		"senal_curva": _chevron(m)
		"hito_km": _km_post(m)
		"poste_electrico": _power_pole(m)
		"grupo_publico": _crowd(m)
		"portico": _gantry(m)
		"farol": _lamp(m)
		"banca": _bench(m)
		"carpa_servicio": _tent(m)
	return m.commit(material(), id)

static func _house(m: _Shape, s: Vector3, wall: Color, roof: Color, floors: int, trim := Color("#5a3a26")) -> void:
	var wall_h := s.y - 2.0
	m.box(Vector3(0, wall_h * 0.5 - 0.5, 0), Vector3(s.x, wall_h + 1.0, s.z), wall)
	m.box(Vector3(0, 0.1, 0), Vector3(s.x + 0.1, 0.8, s.z + 0.1), Color("#8d8a82"))
	m.roof(Vector3(0, wall_h, 0), Vector3(s.x + 1.2, 2.0, s.z + 1.6), roof)
	var cols := int(s.x / 3.0)
	for f in floors:
		var y := 1.4 + f * (wall_h / floors)
		for c in cols:
			var x := -s.x * 0.5 + (c + 0.5) * s.x / cols
			m.box(Vector3(x, y, -s.z * 0.5 - 0.05), Vector3(1.1, 1.5 if f > 0 else 2.0, 0.12), trim)
	# Balcón corrido de la planta alta.
	if floors > 1:
		m.box(Vector3(0, wall_h * 0.5 + 0.4, -s.z * 0.5 - 0.6), Vector3(s.x * 0.8, 0.15, 1.1), trim)
		m.box(Vector3(0, wall_h * 0.5 + 0.9, -s.z * 0.5 - 1.1), Vector3(s.x * 0.8, 0.9, 0.08), trim)

static func _church(m: _Shape) -> void:
	var white := Color("#f3efe6")
	m.box(Vector3(0, 5.0, 2.0), Vector3(12, 11, 24), white)
	m.box(Vector3(0, 0.0, 2.0), Vector3(12.2, 2.0, 24.2), Color("#8d8a82"))
	m.roof(Vector3(0, 10.5, 2.0), Vector3(13, 4, 25), Color("#a5482e"))
	for x: float in [-5.0, 5.0]:
		m.box(Vector3(x, 8.5, -11.0), Vector3(4.5, 18, 4.5), white)
		m.box(Vector3(x, 18.6, -11.0), Vector3(3.6, 2.4, 3.6), Color("#d9cfb8"))
		m.cone(Vector3(x, 19.8, -11.0), 2.2, 4.0, Color("#a5482e"), 4)
	m.box(Vector3(0, 3.0, -12.1), Vector3(3.2, 5.5, 0.3), Color("#5a3a26"))
	m.box(Vector3(0, 9.0, -12.1), Vector3(1.8, 1.8, 0.3), Color("#3d5a80"))

static func _kiosk(m: _Shape) -> void:
	m.cylinder(Vector3(0, 0, 0), 3.0, 0.6, Color("#d8d2c4"), 8)
	for i in 8:
		var a := TAU * i / 8.0
		m.cylinder(Vector3(cos(a) * 2.6, 0.6, sin(a) * 2.6), 0.12, 3.2, Color("#f2efe8"), 6)
	m.cone(Vector3(0, 3.8, 0), 3.3, 1.7, Color("#a5482e"), 8)

static func _drying_shed(m: _Shape) -> void:
	m.box(Vector3(0, 0.2, 0), Vector3(10, 0.4, 6), Color("#9c958a"))
	for x: float in [-4.6, 0.0, 4.6]:
		for z: float in [-2.6, 2.6]:
			m.box(Vector3(x, 1.8, z), Vector3(0.2, 3.2, 0.2), Color("#6b4a2e"))
	m.roof(Vector3(0, 3.3, 0), Vector3(10.6, 0.8, 6.6), Color("#8c9096"))
	m.box(Vector3(0, 0.5, 0), Vector3(8.8, 0.15, 4.8), Color("#7a4a2a"))

static func _bush(m: _Shape, radius: float, height: float, color: Color, lumps: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = lumps * 7919
	m.cylinder(Vector3.ZERO, radius * 0.15, height * 0.4, Color("#4a3a2a"), 5)
	for i in lumps:
		var a := TAU * i / lumps
		var r := radius * 0.45
		var c := color.lightened(rng.randf_range(-0.08, 0.12))
		m.blob(Vector3(cos(a) * r, height * rng.randf_range(0.45, 0.62), sin(a) * r), Vector3(radius, height * 0.5, radius) * 0.75, c)
	m.blob(Vector3(0, height * 0.72, 0), Vector3(radius, height * 0.5, radius) * 0.7, color.lightened(0.08))

static func _tree(m: _Shape, trunk_r: float, height: float, crown_r: float, crown_h: float, bark: Color, leaves: Color) -> void:
	m.cylinder(Vector3.ZERO, trunk_r, height - crown_h * 0.5, bark, 6, trunk_r * 0.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(height * 100)
	for i in 5:
		var a := TAU * i / 5.0 + 0.4
		var y := height - crown_h * rng.randf_range(0.35, 0.75)
		m.blob(Vector3(cos(a) * crown_r * 0.4, y, sin(a) * crown_r * 0.4), Vector3(crown_r * 0.62, crown_h * 0.32, crown_r * 0.62), leaves.lightened(rng.randf_range(-0.06, 0.1)))
	m.blob(Vector3(0, height - crown_h * 0.25, 0), Vector3(crown_r * 0.55, crown_h * 0.3, crown_r * 0.55), leaves.lightened(0.06))

static func _wax_palm(m: _Shape) -> void:
	m.cylinder(Vector3.ZERO, 0.28, 24.0, Color("#d9d4c8"), 6, 0.22)
	for i in 9:
		var a := TAU * i / 9.0
		var dir := Vector3(cos(a), 0, sin(a))
		m.leaf(Vector3(0, 24.0, 0), dir * 2.4 + Vector3(0, -0.3 - (i % 3) * 0.5, 0), 0.5, Color("#3f6b3a"))
	m.blob(Vector3(0, 24.2, 0), Vector3(0.5, 0.7, 0.5), Color("#556b3a"))

static func _banana(m: _Shape) -> void:
	m.cylinder(Vector3.ZERO, 0.18, 2.8, Color("#6b7f3a"), 6, 0.14)
	for i in 7:
		var a := TAU * i / 7.0
		m.leaf(Vector3(0, 2.7, 0), Vector3(cos(a) * 1.7, 1.4 - (i % 2) * 0.9, sin(a) * 1.7), 0.45, Color("#4d8a34"))

static func _tree_fern(m: _Shape) -> void:
	m.cylinder(Vector3.ZERO, 0.16, 4.3, Color("#4a3628"), 6, 0.12)
	for i in 10:
		var a := TAU * i / 10.0
		m.leaf(Vector3(0, 4.3, 0), Vector3(cos(a) * 1.9, 0.6 - (i % 2) * 0.7, sin(a) * 1.9), 0.5, Color("#3c7a3a"))

static func _frailejon(m: _Shape) -> void:
	m.cylinder(Vector3.ZERO, 0.17, 1.3, Color("#6a5a44"), 6, 0.15)
	for i in 12:
		var a := TAU * i / 12.0
		m.leaf(Vector3(0, 1.3, 0), Vector3(cos(a) * 0.45, 0.5 - (i % 3) * 0.12, sin(a) * 0.45), 0.13, Color("#b8bfa0"))
	m.blob(Vector3(0, 1.75, 0), Vector3(0.18, 0.15, 0.18), Color("#e0c24a"))

static func _grass(m: _Shape) -> void:
	for i in 9:
		var a := TAU * i / 9.0
		var base := Vector3(cos(a) * 0.15, 0, sin(a) * 0.15)
		m.leaf(base, Vector3(cos(a) * 0.45, 0.7, sin(a) * 0.45), 0.09, Color("#a59a5c").lerp(Color("#6f8a43"), float(i % 3) / 2.0))

static func _rock(m: _Shape, s: Vector3, color: Color) -> void:
	# Semienterrada: un 20 % del alto queda bajo el anclaje.
	m.blob(Vector3(0, s.y * 0.4, 0), Vector3(s.x * 0.5, s.y * 0.6, s.z * 0.5), color, 0.22)
	m.blob(Vector3(s.x * 0.18, s.y * 0.2, -s.z * 0.12), Vector3(s.x * 0.32, s.y * 0.38, s.z * 0.3), color.darkened(0.12), 0.25)

static func _guardrail(m: _Shape) -> void:
	var steel := Color("#b9bec4")
	m.box(Vector3(0, 0.62, 0.08), Vector3(4.0, 0.31, 0.06), steel)
	m.box(Vector3(0, 0.62, 0.0), Vector3(4.0, 0.1, 0.1), steel.darkened(0.15))
	m.box(Vector3(-1.9, 0.38, 0.18), Vector3(0.12, 0.76, 0.12), Color("#7d8288"))
	m.box(Vector3(-1.9, 0.68, 0.04), Vector3(0.1, 0.08, 0.04), Color("#e8e8e8"))

static func _stone_wall(m: _Shape) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	m.box(Vector3(0, 0.3, 0), Vector3(4.0, 1.6, 0.6), Color("#857d70"))
	for i in 7:
		var c := Color("#9a9184").darkened(rng.randf_range(0.0, 0.25))
		m.box(Vector3(-1.75 + i * 0.58, 0.95 + rng.randf_range(-0.05, 0.05), 0), Vector3(0.55, 0.3, 0.64), c)

static func _chevron(m: _Shape) -> void:
	m.box(Vector3(0, 0.8, 0.04), Vector3(0.08, 1.6, 0.08), Color("#9aa0a6"))
	m.box(Vector3(0, 1.85, 0), Vector3(0.9, 0.9, 0.04), Color("#f2c200"))
	m.box(Vector3(0, 1.85, -0.025), Vector3(0.18, 0.62, 0.01), Color("#111111"))

static func _km_post(m: _Shape) -> void:
	m.box(Vector3(0, 0.6, 0), Vector3(0.45, 1.2, 0.25), Color("#f4f4f0"))
	m.box(Vector3(0, 0.95, -0.13), Vector3(0.36, 0.3, 0.01), Color("#2f6b3a"))

static func _power_pole(m: _Shape) -> void:
	m.cylinder(Vector3.ZERO, 0.15, 10.0, Color("#b0aca4"), 6, 0.11)
	m.box(Vector3(0, 9.3, 0), Vector3(1.6, 0.12, 0.12), Color("#8a857c"))
	for x: float in [-0.7, 0.0, 0.7]:
		m.box(Vector3(x, 9.45, 0), Vector3(0.06, 0.2, 0.06), Color("#dfe6ea"))

static func _crowd(m: _Shape) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var shirts := [Color("#d94f3d"), Color("#2f5aa8"), Color("#f2c14e"), Color("#ffffff"), Color("#3a8a4a"), Color("#1d1d1d")]
	for i in 9:
		var x := -2.6 + i * 0.65 + rng.randf_range(-0.1, 0.1)
		var z := rng.randf_range(-0.6, 0.6)
		var h := rng.randf_range(1.55, 1.8)
		m.box(Vector3(x, h * 0.25, z), Vector3(0.3, h * 0.5, 0.22), Color("#2d3440"))
		m.box(Vector3(x, h * 0.66, z), Vector3(0.42, h * 0.34, 0.26), shirts[rng.randi() % shirts.size()])
		m.blob(Vector3(x, h * 0.9, z), Vector3(0.12, 0.13, 0.12), Color("#a8775a"))

static func _gantry(m: _Shape) -> void:
	var truss := Color("#d8dadd")
	for x: float in [-7.0, 7.0]:
		m.box(Vector3(x, 3.75, 0), Vector3(0.6, 7.5, 0.6), truss)
		m.box(Vector3(x, 0.15, 0), Vector3(1.2, 0.3, 1.2), Color("#5a5e63"))
	m.box(Vector3(0, 7.0, 0), Vector3(14.6, 0.9, 0.8), truss)
	m.box(Vector3(0, 6.0, -0.45), Vector3(12.5, 1.4, 0.08), Color("#16324f"))
	m.box(Vector3(0, 6.0, -0.5), Vector3(4.0, 0.6, 0.02), Color("#f2c14e"))

static func _lamp(m: _Shape) -> void:
	m.cylinder(Vector3.ZERO, 0.09, 3.6, Color("#1f2226"), 6)
	m.box(Vector3(0, 3.8, 0), Vector3(0.38, 0.5, 0.38), Color("#2a2d31"))
	m.box(Vector3(0, 3.78, 0), Vector3(0.3, 0.38, 0.3), Color("#ffe2a6"))

static func _bench(m: _Shape) -> void:
	m.box(Vector3(0, 0.45, 0), Vector3(1.8, 0.08, 0.5), Color("#7a4a2a"))
	m.box(Vector3(0, 0.75, 0.24), Vector3(1.8, 0.4, 0.06), Color("#7a4a2a"))
	for x: float in [-0.8, 0.8]:
		m.box(Vector3(x, 0.22, 0), Vector3(0.08, 0.44, 0.5), Color("#2a2d31"))

static func _tent(m: _Shape) -> void:
	for x: float in [-2.9, 2.9]:
		for z: float in [-2.9, 2.9]:
			m.box(Vector3(x, 1.4, z), Vector3(0.08, 2.8, 0.08), Color("#cfd3d6"))
	m.cone(Vector3(0, 2.8, 0), 4.25, 0.8, Color("#f2f2f2"), 4, PI * 0.25)
	m.box(Vector3(0, 2.6, -2.95), Vector3(5.8, 0.4, 0.04), Color("#16324f"))


## Constructor de mallas de primitivas con color por vértice.
class _Shape:
	var st := SurfaceTool.new()
	var empty := true
	## Centro de la primitiva en curso: las normales apuntan hacia fuera de él.
	var pivot := Vector3.ZERO

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		if n.dot((a + b + c) / 3.0 - pivot) < 0.0:
			n = -n
			var t := b
			b = c
			c = t
		# Godot dibuja de frente los triángulos en sentido horario.
		st.set_color(color)
		st.set_normal(n)
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
		empty = false

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
		tri(a, b, c, color)
		tri(a, c, d, color)

	func box(center: Vector3, s: Vector3, color: Color) -> void:
		pivot = center
		var h := s * 0.5
		var p := func(x: float, y: float, z: float) -> Vector3: return center + Vector3(h.x * x, h.y * y, h.z * z)
		quad(p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), color)
		quad(p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), color)
		quad(p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), color)
		quad(p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), color)
		quad(p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1), color.lightened(0.05))
		quad(p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), color.darkened(0.2))

	## Tejado a dos aguas: base en `base` (centro, altura del alero).
	func roof(base: Vector3, s: Vector3, color: Color) -> void:
		pivot = base
		var hx := s.x * 0.5
		var hz := s.z * 0.5
		var a := base + Vector3(-hx, 0, -hz)
		var b := base + Vector3(hx, 0, -hz)
		var c := base + Vector3(hx, 0, hz)
		var d := base + Vector3(-hx, 0, hz)
		var r0 := base + Vector3(-hx, s.y, 0)
		var r1 := base + Vector3(hx, s.y, 0)
		quad(a, b, r1, r0, color)
		quad(c, d, r0, r1, color.darkened(0.1))
		tri(b, c, r1, color.darkened(0.25))
		tri(d, a, r0, color.darkened(0.25))

	func cylinder(base: Vector3, radius: float, height: float, color: Color, sides: int, top_radius := -1.0) -> void:
		var tr := radius if top_radius < 0.0 else top_radius
		pivot = base + Vector3(0, height * 0.5, 0)
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			quad(base + d0 * radius, base + d1 * radius, base + d1 * tr + Vector3(0, height, 0), base + d0 * tr + Vector3(0, height, 0), color)
			tri(base + Vector3(0, height, 0), base + d0 * tr + Vector3(0, height, 0), base + d1 * tr + Vector3(0, height, 0), color.lightened(0.05))

	func cone(base: Vector3, radius: float, height: float, color: Color, sides: int, phase := 0.0) -> void:
		var top := base + Vector3(0, height, 0)
		pivot = base + Vector3(0, height * 0.3, 0)
		for i in sides:
			var a0 := TAU * i / sides + phase
			var a1 := TAU * (i + 1) / sides + phase
			tri(base + Vector3(cos(a0), 0, sin(a0)) * radius, base + Vector3(cos(a1), 0, sin(a1)) * radius, top, color.darkened(0.08 * (i % 2)))

	## Elipsoide bajo (octaedro subdividido), con algo de irregularidad.
	func blob(center: Vector3, radii: Vector3, color: Color, jitter := 0.12) -> void:
		pivot = center
		var rings := 4
		var sides := 7
		var rng := RandomNumberGenerator.new()
		rng.seed = int(absf(center.x * 1000.0 + center.y * 37.0 + center.z * 7.0)) + 1
		var pts := []
		for r in rings + 1:
			var row := []
			var phi := PI * r / rings
			for s in sides:
				var theta := TAU * s / sides
				var k := 1.0 + (rng.randf_range(-jitter, jitter) if r > 0 and r < rings else 0.0)
				row.append(center + Vector3(sin(phi) * cos(theta) * radii.x * k, cos(phi) * radii.y, sin(phi) * sin(theta) * radii.z * k))
			pts.append(row)
		for r in rings:
			for s in sides:
				var s1 := (s + 1) % sides
				var shade := color.darkened(0.18 * float(r) / rings)
				quad(pts[r][s], pts[r][s1], pts[r + 1][s1], pts[r + 1][s], shade)

	## Hoja: cinta de dos tramos desde `base`, hacia `toward` (relativo), que cae.
	func leaf(base: Vector3, toward: Vector3, width: float, color: Color) -> void:
		pivot = base - Vector3(0, 10.0, 0)
		var side := toward.cross(Vector3.UP)
		side = (Vector3.RIGHT if side.length() < 0.001 else side.normalized()) * width * 0.5
		var mid := base + toward * 0.55 + Vector3(0, toward.length() * 0.12, 0)
		var tip := base + toward
		quad(base - side * 0.3, base + side * 0.3, mid + side, mid - side, color)
		tri(mid - side, mid + side, tip, color.darkened(0.12))

	func commit(mat: Material, id: String) -> ArrayMesh:
		st.set_material(mat)
		var mesh := st.commit()
		mesh.resource_name = id
		return mesh
