extends Node3D

var car: Node3D
var cam: Camera3D
var wheels: Array[Node3D] = []
var angle := 0.65
var spinning := false
var lod := 0
var selected := 1
var status_label: Label
const NAMES = ["","GT-R1 #07 | AZUL","GT-R2 #12 | ROSSO","GT-R3 #23 | VEKTOR","GT-R4 #31 | TITAN"]

func _ready() -> void:
	_load_lod(0)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#222b35")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dce8ff")
	env.ambient_light_energy = 0.75
	world.environment = env
	add_child(world)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30,30)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#4c535c")
	mat.roughness = 0.82
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	for pos in [Vector3(4,6,-4),Vector3(-4,4,2)]:
		var light := DirectionalLight3D.new()
		add_child(light)
		light.position = pos
		light.look_at(Vector3.ZERO)
		light.light_energy = 1.4
		light.shadow_enabled = true
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 42
	status_label = Label.new()
	status_label.position = Vector2(24,24)
	status_label.add_theme_font_size_override("font_size", 20)
	add_child(status_label)
	_update_status()
	print("GT_R1_PREVIEW_OK wheels=", wheels.size())

func _process(delta: float) -> void:
	if Input.is_key_pressed(KEY_LEFT): angle -= delta
	if Input.is_key_pressed(KEY_RIGHT): angle += delta
	cam.position = Vector3(sin(angle)*7,3.0,-cos(angle)*7)
	cam.look_at(Vector3(0,0.65,0))
	if spinning:
		for wheel in wheels:
			wheel.rotate_object_local(Vector3.RIGHT,delta*4)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		spinning = not spinning
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _load_lod(0)
			KEY_2: _load_lod(1)
			KEY_3: _load_lod(2)
			KEY_F1: _select_car(1)
			KEY_F2: _select_car(2)
			KEY_F3: _select_car(3)
			KEY_F4: _select_car(4)

func _select_car(index: int) -> void:
	var path := "res://assets/vehicles/gt_r%d/gt_r%d_lod0.glb" % [index,index]
	if not ResourceLoader.exists(path):
		if is_instance_valid(status_label):
			status_label.text = NAMES[index] + " — asset pendiente de importación"
		return
	selected = index
	_load_lod(0)

func _update_status() -> void:
	if is_instance_valid(status_label):
		status_label.text = "CIRCUIT RALLY / GARAGE   " + NAMES[selected] + "   LOD " + str(lod) + "\nF1–F4: vehículos   |   1–3: calidad   |   ← →: cámara   |   Espacio: ruedas"

func _load_lod(level: int) -> void:
	var path := "res://assets/vehicles/gt_r%d/gt_r%d_lod%d.glb" % [selected,selected,level]
	if not ResourceLoader.exists(path):
		return
	if is_instance_valid(car):
		remove_child(car)
		car.queue_free()
	wheels.clear()
	lod = level
	car = load(path).instantiate()
	add_child(car)
	for wheel_name in ["Wheel_FL","Wheel_FR","Wheel_RL","Wheel_RR"]:
		var wheel := car.find_child(wheel_name, true, false) as Node3D
		assert(wheel != null, "Missing " + wheel_name)
		wheels.append(wheel)
		print(wheel_name, " ", wheel.global_position)
	_update_status()
