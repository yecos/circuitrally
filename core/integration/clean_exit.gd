class_name CleanExit
extends RefCounted
## Cierra Godot sin dejar recursos de audio vivos (#31).
##
## Al liberar un AudioStreamPlayer, el servidor de audio suelta su
## AudioStreamGeneratorPlayback desde su hilo un poco después. Si Godot sale
## antes, quedan como instancias perdidas al cerrar. Medido en Linux sin ventana:
## con 50 ms aún se pierden en 3 de cada 8 cierres; con 100 ms, ninguno. Se deja
## margen para equipos lentos y la CI de Windows.

const AUDIO_RELEASE_SEC := 0.25


## Sale con [param exit_code] cuando el servidor de audio ha tenido tiempo de
## liberar las reproducciones. Libera antes (queue_free) los nodos con sonido.
static func quit(tree: SceneTree, exit_code: int = 0) -> void:
	tree.create_timer(AUDIO_RELEASE_SEC, true, false, true).timeout.connect(tree.quit.bind(exit_code))
