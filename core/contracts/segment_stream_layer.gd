class_name SegmentStreamLayer
extends RefCounted
## Una capa de contenido de una ruta por segmentos (mallas, colisiones…) que el
## administrador de streaming (RallyStreamer, core/integration/) carga y libera.
## Presentación y jugabilidad la implementan cada una por su lado, sin conocerse.
##
## Ciclo de un segmento:
##   prepare_segment(i)   en un hilo de WorkerThreadPool: calcula datos y recursos
##                        (mallas, formas). No toca el árbol de escena ni nodos que
##                        estén en él, y solo lee datos compartidos.
##   commit_segment(i, p) en el hilo principal: crea y añade los nodos. Debe ser
##                        rápido (pocos milisegundos): se reparte entre fotogramas.
##   release_segment(i)   en el hilo principal: retira los nodos con queue_free().

## Nombre para estadísticas y registros.
var layer_name := "layer"
## Si es true, la capa también se mantiene en los segmentos de los rivales aunque
## el jugador esté lejos (colisiones). Las mallas solo siguen al jugador.
var follows_rivals := false

## Se llama una vez en el hilo principal antes de lanzar hilos: crear aquí lo que
## los hilos comparten (materiales, índices).
func prepare_threads() -> void:
	pass

func prepare_segment(_index: int) -> Variant:
	return null

func commit_segment(_index: int, _prepared: Variant) -> void:
	pass

func release_segment(_index: int) -> void:
	pass
