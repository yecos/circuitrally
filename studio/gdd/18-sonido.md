---
id: sonido
titulo: Diseño sonoro
categoria: Arte y sonido
orden: 18
estado: en revisión
etiquetas: [sonido, motor, copiloto, mezcla]
fuentes: [docs/ARCHITECTURE.md]
---

Implementado en `presentation/audio/`: motor (`engine_audio.gd`), neumáticos e impactos (`vehicle_fx_audio.gd`) y tormenta (`storm_audio.gd`). Desarrollo del sonido de motores y neumáticos: ART-06 (#12).

## Estado actual — revisión del 12/12/2026

Todo el audio se sintetiza en tiempo real con `AudioStreamGenerator` a 22 050 Hz, sin muestras grabadas. El motor suma senos según las RPM y la carga del acelerador, con caída al cambiar de marcha; suena funcional pero a sintetizador.

| Elemento | Estado | Nota |
| --- | --- | --- |
| Tormenta | Hay | Truenos sincronizados con los relámpagos |
| Motor | Mejorar | Pasar a muestras grabadas en bucle por rangos de RPM, con capas con gas y sin gas, a 48 kHz |
| Neumáticos, golpes y viento | Mejorar | Existe; falta que cambie por superficie: asfalto, tierra, grava, charco |
| Copiloto | Falta | Imprescindible en punto a punto: voz que canta las notas («cuatro derecha, ciento cincuenta»). Requiere anotar las curvas en los datos del tramo (`core/track_data/rally`) |
| Turbo | Falta | Silbido al cargar y válvula de descarga al soltar, ligado al turbo de Shift |
| Petardeo y antilag | Falta | Sincronizado con las llamaradas de escape (ver Dirección artística) |
| Piedras, suspensión y saltos | Falta | Gravilla en los bajos y golpes según superficie y compresión |
| Ambiente del tramo | Falta | Pueblo, río, pájaros y público que grita al pasar, por zonas a lo largo de la ruta |
| Interfaz | Falta | Pitidos del semáforo, clics de menú, aviso de récord |
| Música | Falta | Menús y repetición; en carrera, opcional y baja |
| Mezcla | Falta | Buses de audio (motor, efectos, voz, ambiente, música), reverberación en túneles y cañones, y bajar el resto cuando habla el copiloto |

## Propuesta de orden

1. Copiloto (notas en pantalla y voz), junto con el HUD nuevo (ver Interfaz).
2. Motor por muestras, turbo y superficies.
3. Ambiente por zonas y buses de mezcla.
4. Interfaz y música, cuando existan los menús.

Pendiente de definir: origen y licencia de las grabaciones (anotar en `docs/ART_DIRECTION.md` antes de subirlas) y voz del copiloto (grabada o sintetizada).
