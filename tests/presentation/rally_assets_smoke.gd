extends SceneTree
## Catálogo de recursos y colocación por segmento de Valle Andino (RALLY-08, #47).

const FAMILIES := ["colonial", "finca", "vegetacion", "rocas", "guardarrail", "muros", "senales",
	"postes", "publico", "porticos", "mobiliario"]
## Recursos que van sobre el terreno libre (no sobre la calzada).
const GROUND_FAMILIES := ["vegetacion", "rocas", "colonial", "finca"]

func _init() -> void:
	var started := Time.get_ticks_msec()
	var route := RallyRoute.new()
	get_root().add_child(route)
	await process_frame

	# Catálogo: familias, medidas, anclaje y una sola malla por recurso.
	for f: String in FAMILIES:
		assert(RallyAssetCatalog.families().has(f), "falta la familia %s" % f)
	RallyAssetCatalog.warm_up()
	for id: String in RallyAssetCatalog.ids():
		var mesh := RallyAssetCatalog.mesh(id)
		var s := RallyAssetCatalog.size(id)
		var aabb := mesh.get_aabb()
		assert(mesh.get_surface_count() == 1, id)
		assert(absf(aabb.size.x - s.x) <= s.x * 0.25, "%s ancho %s" % [id, aabb.size])
		assert(absf(aabb.end.y - s.y) <= s.y * 0.25, "%s alto %s" % [id, aabb.end.y])
		assert(absf(aabb.size.z - s.z) <= s.z * 0.25, "%s fondo %s" % [id, aabb.size])
		assert(aabb.position.y >= -RallyAssetCatalog.MAX_FOOTING - 0.01 and aabb.position.y <= 0.05, "%s base %s" % [id, aabb.position.y])
		assert(RallyAssetCatalog.draw_distance(id) > 0.0)

	# Colocación en toda la ruta: determinista, dentro del presupuesto y fuera de la calzada.
	var data := route.data
	var terrain := route.terrain
	var counts := {}
	var total := 0
	var max_segment := 0
	var max_ms := 0.0
	var checked := 0
	for i in data.segments.size():
		var t := Time.get_ticks_usec()
		var prepared := RallyScatter3D.prepare(route, i)
		max_ms = maxf(max_ms, (Time.get_ticks_usec() - t) / 1000.0)
		total += int(prepared.instances)
		max_segment = maxi(max_segment, int(prepared.instances))
		for group: Dictionary in prepared.groups:
			var id: String = group.id
			counts[id] = int(counts.get(id, 0)) + int(group.count)
			if not (RallyAssetCatalog.family(id) in GROUND_FAMILIES):
				continue
			var buffer: PackedFloat32Array = group.buffer
			var center: Vector3 = group.center
			# Una de cada cuatro instancias, para no alargar la prueba.
			for k in range(0, int(group.count), 4):
				var o := center + Vector3(buffer[k * 12 + 3], buffer[k * 12 + 7], buffer[k * 12 + 11])
				var g := terrain.sample(o.x, o.z)
				assert(not bool(g.road), "%s sobre la calzada en %s" % [id, o])
				assert(absf(o.y - float(g.height)) < 1.2, "%s flota o se hunde: %s / %s" % [id, o.y, g.height])
				checked += 1
	assert(total > 15000 and total < 60000, "instancias %d" % total)
	assert(max_segment < 2000, "segmento con %d instancias" % max_segment)
	var again := RallyScatter3D.prepare(route, 20)
	assert(var_to_str(again) == var_to_str(RallyScatter3D.prepare(route, 20)), "no es determinista")

	# Lo que fija el trazado.
	assert(int(counts.get("iglesia_colonial", 0)) == 1)
	assert(int(counts.get("kiosko_plaza", 0)) == 1)
	assert(int(counts.get("casa_finca", 0)) == 2)
	assert(int(counts.get("portico", 0)) == data.sectors.size() + 1, "pórticos %s" % counts.get("portico"))
	assert(int(counts.get("hito_km", 0)) >= 20)
	assert(int(counts.get("guardarrail", 0)) > 500)
	assert(int(counts.get("muro_piedra", 0)) > 200)
	assert(int(counts.get("senal_curva", 0)) > 40)
	assert(int(counts.get("frailejon", 0)) > 500, "páramo sin frailejones")
	assert(int(counts.get("cafeto", 0)) > 500, "Ruta del Café sin cafetos")
	for id: String in RallyAssetCatalog.ids():
		assert(int(counts.get(id, 0)) > 0, "%s no se coloca en ninguna parte" % id)

	# Nodos: un MultiMeshInstance3D por recurso y celda, con distancia de dibujo.
	var node := RallyScatter3D.make_node(RallyScatter3D.prepare(route, 0))
	route.add_child(node)
	var in_nodes := 0
	for child in node.get_children():
		assert(child is MultiMeshInstance3D, str(child))
		var mmi := child as MultiMeshInstance3D
		assert(mmi.visibility_range_end > 0.0)
		in_nodes += mmi.multimesh.instance_count
	assert(in_nodes == int(RallyScatter3D.prepare(route, 0).instances))

	print("HGE_RALLY_ASSETS_SMOKE_OK assets=", RallyAssetCatalog.ids().size(), " families=", RallyAssetCatalog.families().size(),
		" instances=", total, " max_segment=", max_segment, " prepare_ms_max=", snappedf(max_ms, 0.1),
		" checked=", checked, " seg0_nodes=", node.get_child_count(), " ms=", Time.get_ticks_msec() - started)
	route.queue_free()
	RallyAssetCatalog.clear()
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert(orphans == 0, "nodos huérfanos: %d" % orphans)
	quit(0)
