# Jugabilidad — responsable: niyes112

Simulación y reglas: conducción, controles, colisiones, rivales, carrera, daños, progresión y multijugador.

- No crees mallas, luces, partículas, sonido ni interfaz. Publica el dato en los contratos de `docs/CONTRACTS.md` y la presentación decidirá cómo mostrarlo.
- El juego debe funcionar sin presentación: las pruebas de conducción usan coches sin aspecto visual.
- Jugador y rivales comparten la misma física. Los rivales solo cambian sus decisiones.
- Usa `delta` y el tiempo de simulación, no el reloj del sistema, para que las pruebas sean repetibles.
- Al cambiar un parámetro físico, indica en el commit o en el resumen de la sesión el valor anterior, el nuevo y el efecto medido.

Pruebas: `node tools/hub/rally.mjs pruebas gameplay`. Si un cambio no debía alterar la conducción, compara la huella `sim` de `tools/dev/regression_fingerprint.gd`.
