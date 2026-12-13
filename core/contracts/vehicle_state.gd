class_name VehicleState
extends RefCounted
## Estado de un vehículo publicado por la jugabilidad en cada paso de física.
## La presentación solo lo lee. Unidades y responsables: docs/CONTRACTS.md

## Contacto nuevo con otro coche u obstáculo.
signal impact_registered(impact_speed_mps: float, impulse_ns: float)

## Piezas que se dañan por separado. FL = delante izquierda, RR = detrás derecha.
enum Part {
	BUMPER_FL, BUMPER_FR, RADIATOR, ENGINE,
	SUSPENSION_FL, SUSPENSION_FR, SIDE_L, SIDE_R,
	SUSPENSION_RL, SUSPENSION_RR, GEARBOX, BUMPER_RL, BUMPER_RR,
}
const PART_COUNT := 13

## Falso cuando el coche no se simula: repetición o sin conductor.
var active: bool = false

# Movimiento
## m, altura del origen del coche sobre la superficie que pisa. La presentación
## baja el modelo esta distancia para apoyar las ruedas en la calzada.
var ride_height: float = 0.0
var speed_kmh: float = 0.0
var longitudinal_speed: float = 0.0  ## m/s, + hacia delante
var lateral_speed_body: float = 0.0  ## m/s, + hacia la derecha
var planar_velocity: Vector3 = Vector3.ZERO  ## m/s, ejes del mundo
var longitudinal_accel_g: float = 0.0
var lateral_accel_g: float = 0.0
var wheel_angular_speed: float = 0.0  ## rad/s, + hacia delante
var vehicle_slip_angle_deg: float = 0.0
var drift_intensity: float = 0.0  ## 0..1

# Motor y transmisión
var engine_rpm: float = 1050.0
var idle_rpm: float = 1050.0
var redline_rpm: float = 7600.0
var current_gear: int = 1  ## -1 marcha atrás, 0 punto muerto
var is_shifting: bool = false
var shift_kick: float = 0.0  ## 0..1, sacudida del cambio de marcha

# Conductor
var throttle_input: float = 0.0  ## 0..1
var brake_input: float = 0.0  ## 0..1
var steering_input: float = 0.0  ## -1 izquierda .. 1 derecha
var steering_angle_deg: float = 0.0

# Condición
var fuel_ratio: float = 1.0  ## 0..1
var tire_health: float = 1.0  ## 0..1
var damage: float = 0.0  ## 0..1, media ponderada de part_damage
## Daño de cada pieza, 0 intacta .. 1 rota. Índices: enum Part.
var part_damage: PackedFloat32Array = PackedFloat32Array()
## Temperatura del motor, 0 normal .. 1 sobrecalentado (sube con el radiador dañado).
var engine_heat: float = 0.0
var is_offroad: bool = false
var in_pit_lane: bool = false
var pit_servicing: bool = false

func _init() -> void:
	part_damage.resize(PART_COUNT)

## Daño de una pieza (0..1). Seguro aunque part_damage aún no esté lleno.
func part(index: int) -> float:
	return part_damage[index] if index >= 0 and index < part_damage.size() else 0.0

func gear_display() -> String:
	if current_gear < 0:
		return "R"
	if current_gear == 0:
		return "N"
	return str(current_gear)
