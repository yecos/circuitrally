class_name InputActions
extends RefCounted
## Acciones de entrada y sus teclas por defecto.

static func register_defaults() -> void:
	_add_key("accelerate", KEY_W)
	_add_key("accelerate", KEY_UP)
	_add_key("brake_reverse", KEY_S)
	_add_key("brake_reverse", KEY_DOWN)
	_add_key("handbrake", KEY_SPACE)
	_add_key("steer_left", KEY_A)
	_add_key("steer_left", KEY_LEFT)
	_add_key("steer_right", KEY_D)
	_add_key("steer_right", KEY_RIGHT)
	_add_key("boost", KEY_SHIFT)
	_add_key("pit_service", KEY_E)
	_add_key("respawn", KEY_X)
	_add_key("replay", KEY_R)
	_add_key("cycle_time_of_day", KEY_T)
	_add_key("toggle_rain", KEY_Y)

static func _add_key(action: StringName, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)

	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == keycode:
			return

	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action, key_event)
