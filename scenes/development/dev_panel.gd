class_name DevPanel
extends PanelContainer
## Panel de controles para las escenas de desarrollo. Los controles no toman el foco
## para que las teclas de conducción sigan llegando al juego.

var _rows: VBoxContainer

func _init(title: String, width: float = 330.0) -> void:
	custom_minimum_size = Vector2(width, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.82)
	style.set_content_margin_all(12.0)
	add_theme_stylebox_override("panel", style)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	add_heading(title, 18)

func add_heading(text: String, font_size: int = 14) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#ffd84a"))
	_rows.add_child(label)

func add_text() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 12)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(label)
	return label

func add_slider(text: String, minimum: float, maximum: float, value: float, changed: Callable, step: float = 0.0) -> HSlider:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 118.0
	label.add_theme_font_size_override("font_size", 12)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	# Sin paso, el control conserva el valor inicial exacto.
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	var number := Label.new()
	number.custom_minimum_size.x = 56.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_font_size_override("font_size", 12)
	slider.value = value
	number.text = str(snappedf(slider.value, 0.01))
	slider.value_changed.connect(func(new_value: float) -> void:
		number.text = str(snappedf(new_value, 0.01))
		changed.call(new_value))
	for node: Control in [label, slider, number]:
		row.add_child(node)
	_rows.add_child(row)
	return slider

func add_check(text: String, pressed: bool, changed: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.button_pressed = pressed
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", 12)
	check.toggled.connect(changed)
	_rows.add_child(check)
	return check

func add_options(items: Array, selected: int, changed: Callable) -> OptionButton:
	var options := OptionButton.new()
	for item: String in items:
		options.add_item(item)
	options.selected = selected
	options.focus_mode = Control.FOCUS_NONE
	options.item_selected.connect(changed)
	_rows.add_child(options)
	return options

func add_buttons(items: Dictionary) -> void:
	var row := HFlowContainer.new()
	for text: String in items:
		var button := Button.new()
		button.text = text
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 12)
		button.pressed.connect(items[text])
		row.add_child(button)
	_rows.add_child(row)

## Añade un control propio como una fila más del panel.
func add_control(control: Control) -> Control:
	_rows.add_child(control)
	return control

## Coloca el panel a la izquierda o a la derecha de la pantalla.
func dock(right: bool) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE if right else Control.PRESET_LEFT_WIDE)
	if right:
		offset_left = -custom_minimum_size.x
	offset_top = 10.0
	offset_bottom = -10.0
