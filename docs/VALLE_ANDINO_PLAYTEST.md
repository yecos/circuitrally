# Valle Andino — versión de pruebas A/B

Rama experimental: `exp/valle-andino-camera-playtest`. No cambia la escena principal del juego.

## Abrir

Desde una copia limpia o worktree:
```
git fetch origin
git worktree add ../circuitrally-valle-playtest origin/exp/valle-andino-camera-playtest
cd ../circuitrally-valle-playtest
godot --headless --editor --import --quit
godot --path . res://scenes/development/valle_andino_playtest.tscn
```

En Windows usar el ejecutable Godot 4.7.2 instalado (ruta completa si no está en PATH). Desde el Hub apuntar la configuración a esa copia; elegir Godot → Valle Andino · Playtest 25 km (cámara A/B). También desde la terminal: `node tools/hub/rally.mjs escena valle_andino_playtest`.

## Controles

- WASD o flechas: conducción original.
- Espacio: freno; Shift: turbo.
- C: cámara A (existente) / B (centrada, predeterminada).
- P: piloto automático del controlador existente.
- F1–F6: salto al inicio de cada sector.
- R: recuperación sobre la ruta; Esc: salir.

## Alcance

Trazado abierto completo (~25 km y 50 segmentos); las mallas se construyen a demanda para los segmentos próximos al coche. Conducción libre usando ArcadeCarController3D, altura real del terreno y GT-R1 existente. La carga de mallas es síncrona en esta prueba y puede producir pausas. No es streaming asíncrono final. La ambientación es provisional y procedural: los paquetes de modelos nuevos de arquitectura y vegetación no se distribuyen hasta verificar su licencia. No hay barreras completas, rivales, clasificación ni cronometraje oficial. La ruta no se cierra en bucle. No se han editado las físicas del controlador.

## Prueba reproducible

`godot --headless --fixed-fps 60 --path . res://scenes/development/valle_andino_playtest.tscn -- smoke`

Comprueba carga de los seis sectores y último segmento, cambio A/B y movimiento con entrada de acelerador. No equivale a una conducción completa de los 25 km ni a pruebas de rendimiento en Windows.
