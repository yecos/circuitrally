---
id: camaras
titulo: Cámaras
categoria: Jugabilidad
orden: 10
estado: en revisión
etiquetas: [camara, rally, seguimiento]
fuentes: [docs/ARCHITECTURE.md, studio/galeria/img-20261212-46c4b0.json, studio/galeria/img-20261212-8c90bf.json, studio/galeria/img-20261212-01bff0.json]
---

Implementado en `presentation/cameras/`: cámara de carrera (`race_camera.gd`) y repetición (`replay_manager.gd`, tecla R). La repetición pide la pose al coche y no lo mueve.

## Dirección visual elegida por Mateo — 12/12/2026

Cámara de persecución en tercera persona, elevada, centrada detrás del vehículo. Mantener una vista clara del techo y la parte trasera, con el coche aproximadamente en el tercio inferior y espacio suficiente para anticipar las curvas. Evitar una vista demasiado lateral o una cámara que orbite de manera brusca durante el derrape. El horizonte y el paisaje deben seguir aportando profundidad.

Referentes prioritarios de la Galería:
- `img-20261212-46c4b0`: cámara trasera centrada sobre asfalto.
- `img-20261212-8c90bf`: cámara trasera centrada sobre tierra.
- `img-20261212-01bff0`: tablero de exploración de cámara, HUD y escenarios.

Son conceptos generados con IA, no capturas de Godot ni evidencia de implementación.

## Base técnica y prueba propuesta

En `presentation/cameras/race_camera.gd`, la versión remota examinada (8808fe3) exporta altura 6,8 m, distancia 10,6 m, anticipación 9,8 m, FOV base 46,5° y ganancia por velocidad 9°. El desplazamiento lateral tiene un límite de 1,05 m y el roll de 2,4°. Estos valores son los de partida del código, no los parámetros de una cámara final aprobada.

Para una prueba visual controlada se propone mantener altura y distancia inicialmente, reducir el desplazamiento lateral máximo a 0,25–0,40 m, limitar el roll a 0,5–1,0° y ajustar la anticipación y el FOV por separado. Son hipótesis de ajuste, no cambios realizados. Comparar el mismo coche y tramo con una recta, curva cerrada, derrape y cambio de rasante; verificar que el coche no quede oculto y la cámara no salte ni atraviese el terreno. Capturar los resultados reales con versión o commit.

Pendiente de definir: valores definitivos, tratamiento de oclusiones y conformidad de ambos desarrolladores (#4). No alterar las físicas para conseguir el encuadre.
