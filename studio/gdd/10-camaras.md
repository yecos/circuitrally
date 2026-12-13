---
id: camaras
titulo: Cámaras
categoria: Jugabilidad
orden: 10
estado: en revisión
etiquetas: [camara, rally, seguimiento]
fuentes: [docs/ARCHITECTURE.md, studio/galeria/img-20261212-f82478.json, studio/galeria/img-20261212-46c4b0.json, studio/galeria/img-20261212-8c90bf.json, studio/galeria/img-20261212-01bff0.json]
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


## Prueba visual A/B — 12/12/2026

Prototipo local aislado: ruta Valle Andino e38e5c2, cámara de develop fa1989b, entorno artístico local y GT-R1 #07 Azul. Godot 4.7.2 Forward+, capturas 1920 × 1080. No es una carrera conducida ni una modificación de las físicas. Se usaron poses y estados sintéticos idénticos, 180 pasos de estabilización a 60 Hz, sin vibración en ambas variantes.

- A: cámara existente, ganancia lateral 0,075, límite 1,05 m, anticipación lateral 0,26 (límite 3 m), roll máximo 2,4°.
- B: ganancia lateral 0,025, límite 0,35 m, anticipación lateral 0,08 (límite 0,85 m), roll máximo 0,75°. Altura, distancia y FOV iguales a A.
- Pueblo Andino (0,30 km, recta): ambas centran el vehículo en x=50,0% de pantalla.
- Ruta del Café (5,57 km, derrape simulado a 85 km/h, guiñada 18°, velocidad lateral 10 m/s): A x=41,9%, B x=47,4%; desviación horizontal reducida aproximadamente 68%.
- Ascenso del Cóndor (10,31 km, pendiente): ambas x≈50,0%.

Capturas reales registradas en la Galería: `img-20261212-0f70b6`, `img-20261212-4cb0e7`, `img-20261212-ecac91`, `img-20261212-854eb5`, `img-20261212-06ff4b`, `img-20261212-ff5e86`. La variante B es candidata para validar en conducción real, no una configuración definitiva. Quedan pendientes las pruebas dinámicas de estabilidad, oclusiones, rasantes y rendimiento. El escenario todavía presenta materiales básicos y taludes facetados; la prueba no valida la calidad gráfica final.

## Cámara por defecto según los referentes — 12/12/2026

Se adopta como cámara por defecto de `RaceCamera3D` (circuito y Valle Andino) un encuadre más bajo y cercano, comparado con capturas reales en Valle Andino (`tools/dev/camera_capture.gd`, galería `img-20261212-f82478`):

| Parámetro | Anterior | Nuevo |
| --- | --- | --- |
| Altura | 6,8 m | 3,6 m |
| Distancia | 10,6 m | 5,6 m |
| Anticipación | 9,8 m | 4,0 m |
| Punto de mira sobre el coche | 0,40 m | 0,6 m (nuevo `look_height`) |
| FOV base / ganancia por velocidad | 46,5° / 9° | 58° / 8° |
| Desplazamiento lateral, anticipación lateral, roll | 1,05 m, 3 m, 2,4° | 0,35 m, 0,85 m, 0,75° (variante B) |

Resultado en las capturas: el horizonte y las montañas quedan visibles en la parte alta, el coche en el tercio inferior y la carretera se lee por delante, como en `46c4b0` y `8c90bf`. Se probaron otras cuatro variantes (altura 3,8–5,0 m, FOV 48–60°); las más altas miraban demasiado al suelo. En Valle Andino la tecla C alterna con la cámara anterior (A).

Pendiente: validación en conducción real con teclado y mando (horquillas, derrapes, rasantes, oclusión con taludes) y conformidad de ambos desarrolladores (#4).
