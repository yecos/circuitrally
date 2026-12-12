# Diseño del juego

Responsable: niyes112. El alcance definitivo está pendiente del acuerdo de #4.

## Juego actual
- Carrera de tres vueltas contra cinco rivales en el circuito principal de 2,8 km.
- Vuelta de formación, parrilla, cinco semáforos y salida.
- Conducción arcade con transmisión automática de cinco marchas, derrape controlable y ayudas de estabilidad.
- Combustible, desgaste de neumáticos y daños, recuperables en boxes.
- Jugador y rivales usan la misma física.
- La lluvia y la noche son solo visuales.

## Valores de referencia
Medidos por las pruebas automáticas sobre la versión 7.2. Sirven para comparar, no son objetivos.

| Medida | Valor |
| --- | --- |
| 0 a 100 km/h | 7,08 s |
| Velocidad máxima en la prueba de 14 s | 172,8 km/h |
| Velocidad máxima de un rival en la recta principal | 149,1 km/h |
| Duración del cambio de marcha | 0,18 a 0,24 s |

`tests/gameplay/driving_benchmark.gd` mide además la frenada, el giro y el derrape.

## Por decidir
- ¿La lluvia debe reducir la adherencia? (GAME-03)
- Modos de juego. (GAME-08)
- Progresión y multijugador. (GAME-09)
