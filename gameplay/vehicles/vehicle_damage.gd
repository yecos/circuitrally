class_name VehicleDamage
extends RefCounted
## Daño por piezas de un coche (índices: VehicleState.Part).
## Un golpe daña las piezas exteriores cercanas al punto de contacto; si el parachoques
## ya está hundido, el golpe llega al radiador y al motor (delante) o a la caja (detrás).

## Posición de cada pieza en el coche: x de -1 (izquierda) a 1 (derecha) y z de -1 (detrás)
## a 1 (delante), en proporción a la mitad del ancho y del largo de la carrocería.
const OUTER := {
	VehicleState.Part.BUMPER_FL: Vector2(-0.5, 1.0),
	VehicleState.Part.BUMPER_FR: Vector2(0.5, 1.0),
	VehicleState.Part.SUSPENSION_FL: Vector2(-1.0, 0.62),
	VehicleState.Part.SUSPENSION_FR: Vector2(1.0, 0.62),
	VehicleState.Part.SIDE_L: Vector2(-1.0, 0.0),
	VehicleState.Part.SIDE_R: Vector2(1.0, 0.0),
	VehicleState.Part.SUSPENSION_RL: Vector2(-1.0, -0.62),
	VehicleState.Part.SUSPENSION_RR: Vector2(1.0, -0.62),
	VehicleState.Part.BUMPER_RL: Vector2(-0.5, -1.0),
	VehicleState.Part.BUMPER_RR: Vector2(0.5, -1.0),
}

## Peso de cada pieza en el daño total (suman 1).
const WEIGHTS := {
	VehicleState.Part.ENGINE: 0.22, VehicleState.Part.GEARBOX: 0.14, VehicleState.Part.RADIATOR: 0.12,
	VehicleState.Part.SUSPENSION_FL: 0.08, VehicleState.Part.SUSPENSION_FR: 0.08, VehicleState.Part.SUSPENSION_RL: 0.08, VehicleState.Part.SUSPENSION_RR: 0.08,
	VehicleState.Part.SIDE_L: 0.05, VehicleState.Part.SIDE_R: 0.05,
	VehicleState.Part.BUMPER_FL: 0.025, VehicleState.Part.BUMPER_FR: 0.025, VehicleState.Part.BUMPER_RL: 0.025, VehicleState.Part.BUMPER_RR: 0.025,
}

## Radio de la zona que alcanza un golpe (en las mismas unidades que OUTER).
const SPREAD := 0.7

var parts: PackedFloat32Array = PackedFloat32Array()
## Temperatura del motor, 0..1.
var engine_heat: float = 0.0

func _init() -> void:
	parts.resize(VehicleState.PART_COUNT)

func get_part(index: int) -> float:
	return parts[index]

func total() -> float:
	var sum := 0.0
	for index: int in WEIGHTS:
		sum += parts[index] * float(WEIGHTS[index])
	return clampf(sum, 0.0, 1.0)

func repair_all() -> void:
	parts.fill(0.0)
	engine_heat = 0.0

## Repara todas las piezas a la vez a ritmo rate (por segundo).
func repair(rate: float, delta: float) -> void:
	for i in range(parts.size()):
		parts[i] = maxf(0.0, parts[i] - rate * delta)
	engine_heat = maxf(0.0, engine_heat - rate * 2.0 * delta)

## Reparte amount (0..~1,5) desde el punto local (x, z normalizados) entre las piezas.
func apply_hit(local: Vector2, amount: float) -> void:
	if amount <= 0.0:
		return
	var p := Vector2(clampf(local.x, -1.0, 1.0), clampf(local.y, -1.0, 1.0))
	for index: int in OUTER:
		var d: float = (OUTER[index] as Vector2).distance_to(p)
		var share := exp(-(d * d) / (SPREAD * SPREAD))
		if share > 0.02:
			_add(index, amount * share)

	# Lo que atraviesa el parachoques llega a las piezas de dentro.
	var front := smoothstep(0.35, 0.9, p.y)
	if front > 0.0:
		var crushed := (parts[VehicleState.Part.BUMPER_FL] + parts[VehicleState.Part.BUMPER_FR]) * 0.5
		var through := amount * front * (0.3 + 0.7 * crushed)
		_add(VehicleState.Part.RADIATOR, through * (1.0 - 0.5 * absf(p.x)))
		if amount > 0.25:
			_add(VehicleState.Part.ENGINE, (amount - 0.25) * front * (0.25 + 0.5 * crushed))
	var rear := smoothstep(0.35, 0.9, -p.y)
	if rear > 0.0:
		var crushed_rear := (parts[VehicleState.Part.BUMPER_RL] + parts[VehicleState.Part.BUMPER_RR]) * 0.5
		_add(VehicleState.Part.GEARBOX, amount * rear * (0.15 + 0.55 * crushed_rear))

## Roce prolongado contra otro coche o un muro: daña poco a poco la chapa de ese lado.
func apply_scrape(local: Vector2, amount: float) -> void:
	for index in [VehicleState.Part.SIDE_L, VehicleState.Part.SIDE_R, VehicleState.Part.BUMPER_FL, VehicleState.Part.BUMPER_FR, VehicleState.Part.BUMPER_RL, VehicleState.Part.BUMPER_RR]:
		var d: float = (OUTER[index] as Vector2).distance_to(local)
		_add(index, amount * exp(-(d * d) / (SPREAD * SPREAD)))

## Sube la temperatura si el radiador pierde líquido; si llega al máximo, el motor se daña.
func update_heat(throttle: float, delta: float) -> void:
	var leak := parts[VehicleState.Part.RADIATOR] - 0.25
	if leak > 0.0:
		engine_heat += leak * 0.11 * (0.3 + throttle) * delta
	engine_heat -= 0.035 * (1.0 - throttle) * delta
	engine_heat = clampf(engine_heat, 0.0, 1.0)
	if engine_heat >= 0.999:
		_add(VehicleState.Part.ENGINE, 0.012 * delta)

## Factor de potencia del motor (1 = intacto).
func power_factor() -> float:
	var engine := lerpf(1.0, 0.45, parts[VehicleState.Part.ENGINE])
	var heat := lerpf(1.0, 0.6, smoothstep(0.65, 1.0, engine_heat))
	return engine * heat

## Parte de la velocidad máxima que alcanza el coche: con el motor roto o sobrecalentado va
## en modo de emergencia. En las marchas cortas las ruedas patinan antes de notar la potencia,
## así que este límite es lo que más se nota.
func top_speed_factor() -> float:
	var engine := lerpf(1.0, 0.7, parts[VehicleState.Part.ENGINE])
	var heat := lerpf(1.0, 0.8, smoothstep(0.75, 1.0, engine_heat))
	return engine * heat

## Agarre que conserva cada eje por la suspensión dañada.
func front_grip_factor() -> float:
	return lerpf(1.0, 0.74, (parts[VehicleState.Part.SUSPENSION_FL] + parts[VehicleState.Part.SUSPENSION_FR]) * 0.5)

func rear_grip_factor() -> float:
	return lerpf(1.0, 0.74, (parts[VehicleState.Part.SUSPENSION_RL] + parts[VehicleState.Part.SUSPENSION_RR]) * 0.5)

## Grados que la dirección tira hacia el lado de la suspensión más dañada (+ = derecha).
func steering_pull_deg(max_pull_deg: float) -> float:
	var front := parts[VehicleState.Part.SUSPENSION_FR] - parts[VehicleState.Part.SUSPENSION_FL]
	var rear := parts[VehicleState.Part.SUSPENSION_RR] - parts[VehicleState.Part.SUSPENSION_RL]
	return (front + rear * 0.5) * max_pull_deg

## Multiplicador del tiempo de cada cambio de marcha.
func shift_time_factor() -> float:
	return 1.0 + 2.5 * parts[VehicleState.Part.GEARBOX]

## Multiplicador de la resistencia del aire por el frontal hundido.
func drag_factor() -> float:
	return 1.0 + 0.22 * (parts[VehicleState.Part.BUMPER_FL] + parts[VehicleState.Part.BUMPER_FR]) * 0.5

func to_dictionary() -> Dictionary:
	var result := {}
	for name: String in VehicleState.Part.keys():
		result[name.to_lower()] = snappedf(parts[VehicleState.Part[name]], 0.001)
	return result

func _add(index: int, value: float) -> void:
	parts[index] = clampf(parts[index] + value, 0.0, 1.0)
