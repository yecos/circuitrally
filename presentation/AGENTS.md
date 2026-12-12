# Presentación — responsable: yecos

Todo lo que se ve y se oye: vehículos, circuitos, entorno, luz, clima visual, materiales, efectos, cámaras, interfaz y sonido.

- Lee el estado del juego mediante los contratos de `docs/CONTRACTS.md`; nunca lo modifica. No cambies velocidad, posición, colisiones ni reglas desde aquí.
- No crees colisiones. Una barrera que debe frenar al coche pertenece a `gameplay/`.
- Si te falta un dato de la simulación, pídelo en `studio/coordinacion.md`. No lo leas directamente de `gameplay/`.
- Libera los nodos que instancies y no llegues a usar: un nodo huérfano retiene sus mallas y materiales.
- Modelos del coche: orientados a -Z, con pivotes `Wheel_FL`, `Wheel_FR`, `Wheel_RL` y `Wheel_RR`, y materiales `BodyPaint`, `BodyDark` y `Accent`.
- Recursos externos: solo con licencia compatible y su origen anotado en `docs/ART_DIRECTION.md`.

Pruebas: `node tools/hub/rally.mjs pruebas presentation`. Guarda capturas de los cambios visuales importantes.
