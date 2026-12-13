class_name Pacenote
extends RefCounted
## Nota de rally (RALLY-09, #48): lo que el copiloto canta en un punto de la ruta.
## Contrato entre quien genera las notas (core/track_data) y quien las muestra o
## las dice (presentation). Es un dato: no depende de la física ni de la imagen.
##
## Se documenta en docs/CONTRACTS.md («Notas de rally»).

## Tipos de nota.
const CURVE := "curve"
const HAIRPIN := "hairpin"
const CREST := "crest"
const BRIDGE := "bridge"
const TUNNEL := "tunnel"
const NARROW := "narrow"
const CUSTOM := "custom"

## Origen: «auto» sale de la geometría; «manual» viene del archivo de ediciones.
const AUTO := "auto"
const MANUAL := "manual"

## Distancia de la ruta (m) donde empieza lo que se anuncia, y donde termina.
var distance := 0.0
var end_distance := 0.0
var kind := CURVE
## 1 (la más cerrada) a 6 (casi recta). 0 si la nota no es una curva.
var grade := 0
## «left», «right» o «» (puente, túnel, rasante…).
var direction := ""
## Texto que se muestra y se dice, ya en español.
var text := ""
## La curva se cierra o se abre hacia el final.
var tightens := false
var opens := false
## Curva larga (más de 120 m o más de 150°).
var long := false
## «No cortar»: hay muro o precipicio en el lado interior de la curva.
var no_cut := false
## Enlace: esta nota ya la dice la anterior en la misma frase (curvas a menos de
## 30 m). La interfaz la puede mostrar, pero la voz no la repite.
var merged := false
## Índice de la curva en `RallyRouteData.curves`, o -1.
var curve_index := -1
var source := AUTO

func to_dict() -> Dictionary:
	return {"distance": snappedf(distance, 0.1), "end": snappedf(end_distance, 0.1), "kind": kind,
		"grade": grade, "direction": direction, "text": text, "tightens": tightens, "opens": opens,
		"long": long, "no_cut": no_cut, "merged": merged, "curve": curve_index, "source": source}

static func from_dict(d: Dictionary) -> Pacenote:
	var n := Pacenote.new()
	n.distance = float(d.get("distance", 0.0))
	n.end_distance = float(d.get("end", n.distance))
	n.kind = str(d.get("kind", CUSTOM))
	n.grade = int(d.get("grade", 0))
	n.direction = str(d.get("direction", ""))
	n.text = str(d.get("text", ""))
	n.tightens = bool(d.get("tightens", false))
	n.opens = bool(d.get("opens", false))
	n.long = bool(d.get("long", false))
	n.no_cut = bool(d.get("no_cut", false))
	n.merged = bool(d.get("merged", false))
	n.curve_index = int(d.get("curve", -1))
	n.source = str(d.get("source", MANUAL))
	return n

func is_curve() -> bool:
	return kind == CURVE or kind == HAIRPIN
