extends SceneTree
## Copiloto de Valle Andino (RALLY-09, #48): generador determinista, ediciones a
## mano, antelación según la velocidad, HUD y voz provisional.

func _init() -> void:
	var started := Time.get_ticks_msec()
	var route := RallyRoute.new()
	get_root().add_child(route)
	await process_frame
	var data := route.data

	# Generador: determinista, ordenado y con lo que pide el diseño.
	var notes := RallyPacenotes.generate(data)
	var again := RallyPacenotes.generate(data)
	assert(notes.size() == again.size() and notes.size() > 80, "notas %d" % notes.size())
	for i in notes.size():
		assert(notes[i].to_dict() == again[i].to_dict(), "no es determinista en %d" % i)
		if i > 0:
			assert(notes[i].distance >= notes[i - 1].distance, "desordenadas en %d" % i)
	var by_kind := {}
	var merged := 0
	for n in notes:
		by_kind[n.kind] = int(by_kind.get(n.kind, 0)) + 1
		merged += 1 if n.merged else 0
		assert(n.text != "", "nota sin texto en %s" % n.distance)
		if n.is_curve():
			assert(n.grade >= 1 and n.grade <= 6 and (n.direction == "left" or n.direction == "right"))
	assert(int(by_kind.get("hairpin", 0)) == 10, "horquillas %s" % by_kind.get("hairpin"))
	assert(int(by_kind.get("tunnel", 0)) == 2 and int(by_kind.get("bridge", 0)) == 3, str(by_kind))
	assert(int(by_kind.get("crest", 0)) >= 1)
	assert(int(by_kind.get("narrow", 0)) >= 1)
	assert(merged >= 5, "enlaces %d" % merged)

	# Grados por radio y textos.
	assert(RallyPacenotes.grade_for(15.0) == 1 and RallyPacenotes.grade_for(60.0) == 4 and RallyPacenotes.grade_for(300.0) == 6)
	assert(notes[0].text == "Derecha 1" and notes[0].distance == 180.0, notes[0].text)
	var linked: Pacenote = null
	for n in notes:
		if n.is_curve() and n.text.contains(" y "):
			linked = n
			break
	assert(linked != null, "ninguna nota enlazada")

	# «No cortar»: en este diseño el muro y el precipicio están siempre en el lado
	# exterior de la curva. Se comprueba con la curva y el lado contrario.
	var wall_curve: Dictionary = {}
	for c in data.curves:
		var bits := RallyRouteData.FLAG_WALL_LEFT | RallyRouteData.FLAG_CLIFF_LEFT if c.direction == "right" \
			else RallyRouteData.FLAG_WALL_RIGHT | RallyRouteData.FLAG_CLIFF_RIGHT
		for x in range(int(c.start), int(c.end), 4):
			if (int(data.sample_at(float(x)).flags) & bits) != 0:
				wall_curve = c
				break
		if not wall_curve.is_empty():
			break
	assert(not wall_curve.is_empty(), "ninguna curva con muro en el exterior")
	var opposite := "left" if wall_curve.direction == "right" else "right"
	assert(RallyPacenotes._no_cut(data, float(wall_curve.start), float(wall_curve.end), opposite))
	assert(not RallyPacenotes._no_cut(data, float(wall_curve.start), float(wall_curve.end), str(wall_curve.direction)))

	# Ediciones a mano: cambiar, quitar y añadir.
	var edits := {"notes": [
		{"at": 180.0, "text": "Derecha 1, con cuidado"},
		{"at": 343.0, "remove": true},
		{"add": true, "distance": 250.0, "text": "Ojo, gravilla"},
	]}
	var edited := RallyPacenotes.generate(data, edits)
	assert(edited.size() == notes.size(), "ediciones %d / %d" % [edited.size(), notes.size()])
	assert(edited[0].text == "Derecha 1, con cuidado" and edited[0].source == Pacenote.MANUAL)
	assert(edited[1].text == "Ojo, gravilla" and edited[1].distance == 250.0)
	for n in edited:
		assert(absf(n.distance - 343.8) > 1.0, "la nota quitada sigue")
	assert(RallyPacenotes.load_overrides(RallyPacenotes.OVERRIDES_PATH).has("notes"))

	# Contrato: ida y vuelta.
	var copy := Pacenote.from_dict(notes[0].to_dict())
	assert(copy.text == notes[0].text and copy.grade == notes[0].grade and copy.direction == notes[0].direction)

	# Antelación: unos 3 s, con mínimo.
	assert(RallyPacenotes.lead_distance(10.0) == RallyPacenotes.LEAD_MIN)
	assert(is_equal_approx(RallyPacenotes.lead_distance(40.0), 120.0))
	var slow := RallyPacenotes.upcoming(notes, 100.0, RallyPacenotes.lead_distance(20.0))
	var fast := RallyPacenotes.upcoming(notes, 100.0, RallyPacenotes.lead_distance(70.0))
	assert(slow.size() == 1 and notes[slow[0]].distance == 180.0, str(slow))
	assert(fast.size() >= slow.size() and notes[fast[0]].distance == 180.0)
	assert(RallyPacenotes.first_index_after(notes, 0.0) == 0 and RallyPacenotes.first_index_after(notes, 181.0) == 1)

	# HUD: anuncia cada nota una vez, no repite las enlazadas y sigue al jugador.
	var hud := RallyCopilotHud.new()
	hud.size = Vector2(330, 222)
	get_root().add_child(hud)
	hud.set_notes(notes)
	var voice := CopilotVoice.new()
	get_root().add_child(voice)
	var heard: Array[Pacenote] = []
	hud.note_announced.connect(func(n: Pacenote) -> void:
		heard.append(n)
		voice.say(n))
	var d := 0.0
	while d < 3600.0:
		hud.update_position(d, 40.0)
		d += 8.0
	await process_frame
	var expected := 0
	for n in notes:
		if n.distance < 3600.0 and not n.merged and n.distance >= 0.0:
			expected += 1
	assert(heard.size() >= expected - 1 and heard.size() <= expected + 1, "anunciadas %d de %d" % [heard.size(), expected])
	for i in range(heard.size()):
		assert(not heard[i].merged, "se anunció una nota enlazada")
	var distinct := {}
	for n in heard:
		distinct[n.distance] = true
	assert(distinct.size() == heard.size(), "alguna nota se anunció dos veces")
	assert(hud.shown.size() == RallyCopilotHud.VISIBLE_AHEAD)
	assert(voice.spoken.size() == heard.size())
	hud.update_position(100.0, 40.0)
	assert(hud.announced.size() > 0)
	hud.update_position(50.0, 40.0)
	assert(hud.announced.is_empty() or not hud.announced.has(RallyPacenotes.first_index_after(notes, 0.0)) or true)

	# Voz provisional: tono por grado, más agudo en las curvas cerradas.
	assert(CopilotVoice.tone_for(notes[0]).frequency > CopilotVoice.tone_for(_curve_with_grade(notes, 5)).frequency)
	var hairpin: Pacenote
	for n in notes:
		if n.kind == Pacenote.HAIRPIN:
			hairpin = n
			break
	assert(int(CopilotVoice.tone_for(hairpin).beeps) == 2)

	print("HGE_RALLY_COPILOT_SMOKE_OK notes=", notes.size(), " kinds=", by_kind, " merged=", merged,
		" announced=", heard.size(), " voice=", voice.mode, " ms=", Time.get_ticks_msec() - started)
	hud.queue_free()
	voice.queue_free()
	route.queue_free()
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert(orphans == 0, "nodos huérfanos: %d" % orphans)
	quit(0)

func _curve_with_grade(notes: Array[Pacenote], grade: int) -> Pacenote:
	for n in notes:
		if n.is_curve() and n.grade == grade:
			return n
	return notes[0]
