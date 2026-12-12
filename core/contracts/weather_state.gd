class_name WeatherState
extends RefCounted
## Estado meteorológico compartido. Lo escribe WeatherController.
## Unidades y responsables: docs/CONTRACTS.md

signal changed

const TIME_PRESETS := ["day", "golden_hour", "night"]

var time_preset: String = "golden_hour"
var rain_intensity: float = 0.0  ## 0..1, lluvia que cae ahora
var rain_target: float = 0.0  ## 0..1, valor hacia el que evoluciona
var surface_wetness: float = 0.0  ## 0..1, agua en la pista

## 1 de noche, 0 en el resto.
func night_factor() -> float:
	return 1.0 if time_preset == "night" else 0.0
