extends SceneTree
## Lámina del catálogo de recursos de rally: todos en filas por familia, con su
## nombre y medidas. Dibuja en un SubViewport de 1920×1080, sea cual sea el tamaño
## de la ventana. Necesita ventana (no --headless).
##   godot --path . --script tools/dev/rally_asset_sheet.gd -- salida.png

const ROW_WIDTH := 90.0

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://rally_asset_sheet.png"
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	root.add_child(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	var lighting := LightingRig3D.new()
	scene.add_child(lighting)
	lighting.apply(WeatherState.new())
	var x := 0.0
	var z := 0.0
	var row_depth := 0.0
	var family := ""
	for f: String in RallyAssetCatalog.families():
		for id: String in RallyAssetCatalog.ids():
			if RallyAssetCatalog.family(id) != f:
				continue
			var s := RallyAssetCatalog.size(id)
			var slot := maxf(s.x, 5.5) + 2.5
			if x + slot > ROW_WIDTH or (f != family and x > ROW_WIDTH * 0.6):
				x = 0.0
				z += row_depth + 6.0
				row_depth = 0.0
			family = f
			var mi := MeshInstance3D.new()
			mi.mesh = RallyAssetCatalog.mesh(id)
			mi.position = Vector3(x + slot * 0.5, 0.0, z)
			scene.add_child(mi)
			var label := Label3D.new()
			label.text = "%s\n%.1f×%.1f×%.1f" % [id, s.x, s.y, s.z]
			label.font_size = 40
			label.pixel_size = 0.03
			label.outline_size = 12
			label.position = Vector3(x + slot * 0.5, 0.05, z + s.z * 0.5 + 2.2)
			label.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			scene.add_child(label)
			x += slot
			row_depth = maxf(row_depth, s.z)
	var depth := z + row_depth
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(ROW_WIDTH + 40.0, depth + 60.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#9aa58a")
	plane.material = mat
	ground.mesh = plane
	ground.position = Vector3(ROW_WIDTH * 0.5, -0.02, depth * 0.5)
	scene.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 55.0
	scene.add_child(camera)
	camera.look_at_from_position(Vector3(ROW_WIDTH * 0.5, depth * 0.7 + 18.0, depth + 26.0),
		Vector3(ROW_WIDTH * 0.5, 0.0, depth * 0.5), Vector3.UP)
	camera.current = true
	for i in range(20):
		await process_frame
	viewport.get_texture().get_image().save_png(out)
	print("RALLY_ASSET_SHEET ", out, " ", RallyAssetCatalog.ids().size(), " recursos")
	viewport.queue_free()
	RallyAssetCatalog.clear()
	await process_frame
	quit(0)
