class_name RaceState
extends RefCounted
## Estado de la competición publicado por la jugabilidad.
## La presentación solo lo lee. Unidades y responsables: docs/CONTRACTS.md

signal phase_changed(phase: String)
signal flag_changed(flag: String)
signal start_lights_changed(count: int, green: bool)

## formation, grid, lights, race o finished
var phase: String = "formation"
## green, yellow, red o checkered
var flag: String = "yellow"
var start_lights: int = 0  ## 0..5 luces encendidas

var position: int = 1  ## 1 = primero
var lap: int = 0  ## vueltas completadas
var total_laps: int = 3
var sector: int = 1  ## 1..3

# Tiempos en segundos; 0 significa que aún no hay tiempo.
var current_lap_time: float = 0.0
var last_lap_time: float = 0.0
var best_lap_time: float = 0.0
var last_sector_time: float = 0.0
