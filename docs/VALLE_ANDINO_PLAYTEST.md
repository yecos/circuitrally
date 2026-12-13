# Valle Andino — versión de pruebas A/B

Rama experimental: `exp/valle-andino-camera-playtest`. No cambia la escena principal del juego.

## Abrir

Desde una copia limpia o worktree:
```
git fetch origin
git worktree add ../circuitrally-valle-playtest origin/exp/valle-andino-camera-playtest
cd ../circuitrally-valle-playtest
node tools/dev/install_valle_art.mjs
godot --headless --editor --import --quit
godot --path . res://scenes/development/valle_andino_playtest.tscn
```

En Windows usar el ejecutable Godot 4.7.2 instalado (ruta completa si no está en PATH). Desde el Hub apuntar la configuración a esa copia; elegir Godot → Valle Andino · Playtest 25 km (cámara A/B). También desde la terminal: `node tools/hub/rally.mjs escena valle_andino_playtest`.

## Arte completo (equipo de desarrollo)

El paquete de 24 modelos con 3 LOD, texturas y catálogos de Valle Andino está en el repositorio privado [circuitrally-playtest-assets](https://github.com/yecos/circuitrally-playtest-assets). Aceptar la invitación de GitHub y usar `gh auth login` si no hay sesión; ejecutar el instalador anterior una sola vez. El instalador no sobreescribe una carpeta local existente. Los modelos permanecen fuera del historial público; se destinan a pruebas internas. Procedencia: Higgsfield / Tripo H3.1 y preparación Blender; revisión de derechos de publicación abierta pendiente. La escena coloca las mismas casas, cafetales, palmas, rocas y vegetación del prototipo de arte, con LOD por distancia; los 24 modelos están disponibles; se colocan además guardarraíles, muros, cercas, señales y postes. Los modelos de puente y túnel candidatos no sustituyen las estructuras funcionales existentes. El HUD informa si el paquete está instalado.

## Controles

- WASD o flechas: conducción original.
- Espacio: freno; Shift: turbo.
- C: cámara A (existente) / B (centrada, predeterminada).
- P: piloto automático del controlador existente.
- F1–F6: salto al inicio de cada sector.
- R: recuperación sobre la ruta; Esc: salir.

## Alcance

Trazado abierto completo (~25 km y 50 segmentos); las mallas se construyen a demanda para los segmentos próximos al coche. Conducción libre usando ArcadeCarController3D, altura real del terreno y GT-R1 existente. La carga de mallas es síncrona en esta prueba y puede producir pausas. No es streaming asíncrono final. Con el paquete privado instalado se usa la ambientación real del prototipo; si falta, se muestra una advertencia en HUD y se usa vegetación provisional. Los modelos nuevos no se publican en el repositorio abierto hasta verificar sus derechos de redistribución. Se generan protecciones por las marcas guard/wall/cliff del trazado y colisiones en pretiles y paredes de túnel. No hay todavía rivales, clasificación ni cronometraje oficial. La ruta no se cierra en bucle. No se han editado las físicas del controlador.

## Prueba reproducible

`godot --headless --fixed-fps 60 --path . res://scenes/development/valle_andino_playtest.tscn -- smoke`

Comprueba carga de los seis sectores y último segmento, cambio A/B y movimiento con entrada de acelerador. No equivale a una conducción completa de los 25 km ni a pruebas de rendimiento en Windows.

## Infraestructura y protección — revisión experimental

- Guardarraíles y muros de catálogo en módulos de aproximadamente 4 m, orientados a la carretera y agrupados por tramo para LOD.
- Colisiones de cajas simplificadas en protecciones, pretiles y túneles; cada segmento posee sus cuerpos y se descarga con ellos. Los elementos rurales son solamente visuales.
- Se descartan posiciones de protección que invadan otra curva según el contrato de la ruta. No se alteraron los datos de ruta ni el controlador de conducción.
- Prueba Linux: seis sectores, segmento final, 759 formas de protección en la ventana del km 10,31 y avance de 19,87 m con acelerador. Consulta de rayos en segmento 20: 233 formas, intersección con protección y centro de carretera libre en el punto comprobado.
- Pendiente: revisar visualmente los empalmes, orientación de señales, impacto conduciendo a velocidad, colisiones en todos los tramos, rendimiento y fuga de objetos al cerrar (12 instancias en smoke). No es validación de producción.

## Ambientación de competición (prototipo)

- Pórticos de salida y meta visuales, a 12 m del inicio y 12 m antes de la meta de simulación. No modifican cronometraje ni límites de la etapa.
- Dos parques de asistencia, vehículos médicos y de organización, carpas, señalética, banderas, público y gradas estilizadas, creados con geometría original procedural y colores provisionales de Circuit Rally. No son modelos finales de alta fidelidad.
- Se usan los eventos de espectadores y las plataformas del terreno; se reserva espacio de la dispersión de vegetación y edificios. Las señales kilométricas se omiten donde el terreno o la carretera no permiten colocarlas con seguridad.
- La geometría se agrupa por material y forma (MultiMesh) y se descarga con su segmento. No se agregan colisiones para público, decoración ni mobiliario.
- Validación aislada de los 50 segmentos: 2 pórticos, 11 zonas de público, 2 parques, 18 señales kilométricas y 970 piezas de geometría.
- Reproducir: `godot --headless --path . --script tests/presentation/rally_event_dressing_smoke.gd`.
- Pendiente: revisión visual a cámara de carrera, sustitución de vehículos/público provisionales por modelos definitivos, identidad gráfica aprobada, iluminación por bioma, rendimiento y pruebas de conducción de largo recorrido.

## Dirección de arte por bioma — rama visual

- Seis perfiles de luz, cielo, exposición ambiental y niebla, interpolados en franjas de 600 m entre sectores. Niebla volumétrica desactivada en este preset para conservar legibilidad y evitar coste adicional.
- Material del terreno corregido: la cota local se convierte a altitud real antes de mezclar vegetación de valle y páramo. Roca con muestreo triplanar y estratos procedurales.
- Cámara B centrada, más próxima: altura 4,8 m, seguimiento 7,6 m, anticipación 6,4 m, FOV 50°. Cámara A conserva los valores originales. H oculta la interfaz. MSAA 4x en ejecución gráfica.
- Más vegetación de transición y profundidad; brazos estilizados del público, ruedas redondas y detalle de vehículos de servicio. 1606 piezas de decoración procedural verificadas en los 50 segmentos.
- Prueba de continuidad de los seis perfiles: `godot --headless --path . --script tests/presentation/rally_art_profile_smoke.gd`.
- Capturas reales de la cámara de conducción: `godot --path . --script tools/dev/valle_art_capture.gd -- /ruta/capturas 5 10310 14200`.
- Pendiente: detalle de geometría de taludes, densidad y distribución natural de vegetación, modelos definitivos de público y organización, rendimiento MSAA, revisión de cámara en movimiento y fusión con la rama de rivales.

## V4 — paisaje natural

- Dispersión por ruido determinista y variación longitudinal; árboles de fondo hasta 130 m de separación del arcén, grupos de frailejones y pajonales, rocas con tamaños variables e intento de emplazamiento del modelo de corte rocoso en zonas de muro.
- Cuadrícula espacial de ocupación de 8 m por segmento; conserva las exclusiones de calzada, espectadores y asistencia. No altera el trazado, terreno físico ni controlador.
- Microrrelieve visual en las teselas, con transición suave fuera de la franja vial y exclusión de plataformas.
- Validación de mallas: 6018 muestras, error máximo de calzada 0,014 m, uniones de teselas y segmentos verificadas; segmento inicial 87040 triángulos de terreno.
- Capturas reales de cámara B en los km 10,31, 14,2 y 22. En los segmentos 20 y 28 se generan 238 y 760 instancias decorativas, frente a 178 y 506 en V3.
- Pendiente: taludes de roca de mayor detalle, eliminar huecos y repetición de vegetación, revisión de rendimiento en conducción, modelos finales de personas y asistencia y fusión con rivales. Las capturas muestran una mejora incremental; no son un acabado definitivo.

## V5 — acercamiento a los referentes de arte
- Pórtico visual de salida a 22 m (solo decoración, sin cronometraje), gráfica original de damero, semáforos decorativos, banderas tricolor, paneles de público y carpas con identidad de carrera.
- Cámara B: altura 3,7 m, distancia 6,8 m y anticipación 6,5 m. Cámara A conservada.
- Material de asfalto con variación espacial en metros y detalle de grano filtrado por distancia, activado solo en el rally.
- Fachadas adicionales detrás de espectadores del pueblo y más plantas en bosque; pastos de bajo coste por MultiMesh, sin colisión ni sombra dinámica, con exclusión de calzada y plataformas.
- Carteles de sector sujetos a comprobación de espacio: solo se confirmó el de Pueblo Andino; los demás necesitan emplazamiento manual.
- Prueba de decoración: 50 segmentos, 2 pórticos, 11 zonas de público, 2 parques de asistencia, 18 señales de kilometraje y 2026 piezas. Capturas de cámara B para revisar salida, curva del pueblo y bosque.
- Pendiente: arquitectura modular variada y plaza real, vegetación más natural, roca de alta calidad, iluminación y modelos de público definitivos. Los referentes son metas artísticas, no capturas del juego. No se midieron FPS de conducción.

## V6 — Pueblo Andino, primer escenario dirigido
- Dos conjuntos urbanos sobre plataformas ya definidas: iglesia (km 0,300) y plaza principal (km 0,450). Iglesia del catálogo en LOD0, basamento, escalinata; plaza con fuente de dos niveles, superficies adoquinadas, jardines, bancas y faroles.
- Andenes modulares en la zona urbana inicial hasta km 1,2, siguiendo el terreno, con bordillos y material procedural de pavimento. Se excluye la base del pórtico y se reserva espacio para las dos plazas en la dispersión de modelos. Se desactiva el pasto procedural en calles urbanas.
- Prueba `godot --headless --path . --script tests/presentation/rally_town_art_smoke.gd`: 688 módulos de andén, dos conjuntos y nodo de iglesia. Capturas reales en km 0,005, 0,265 y 0,420 con catálogo completo.
- Pendiente: uniones de andenes, muros de apoyo y altura visual en taludes, completar continuidad de fachadas y jardines, mejorar composición de plaza y fuente (agua estática), modelos de público y alumbrado de mayor calidad, pruebas de FPS y conducción. Todo el mobiliario nuevo es visual; sin nuevas colisiones. No se alteró el trazado ni controlador. No hay integración con rivales en esta rama.

## V7 — dirección visual urbana
- Cielo procedural de nubes con seis paletas, reflejos actualizados incrementalmente, ajuste de exposición y oclusión ambiental.
- 35 árboles urbanos adicionales, follaje de hojas trianguladas agrupadas y variación floral. Más continuidad y escala variable de fachadas; jardines más densos y bordillos con material de piedra también en caras verticales.
- Fuente con shader de ondas animadas; figuras de público procedurales con poses, ropa y tonos variados. Son figuras estilizadas provisionales, no personajes finales.
- Validación de seis perfiles y 688 módulos de andén, dos conjuntos urbanos; tres capturas reales en salida, iglesia y plaza. No se modificó la ruta ni las físicas.
- Pendiente: integración de fachadas y vegetación con el terreno, altura de bordillos, cielo y montañas con mayor detalle, modelos finales de público, evaluación de FPS y fusión con rivales.

## V8 — horizonte, materiales y cámara
- Relieve visual adicional en cordilleras lejanas, con transición por distancia aproximada de la ruta (550–1650 m), sin alterar el terreno físico. Más resolución en parches del horizonte; variación de masas boscosas, estratos de roca y grano/rugosidad de asfalto.
- Cámara B a 3 m de altura, 5,8 m de seguimiento y anticipación, FOV 47°. A intacta. Se ocultan los marcadores luminosos rectangulares provisionales del GT en este playtest diurno; conserva su modelo y materiales originales.
- Páramo con densidad de niebla 0,00072 y tonos de pastos menos brillantes.
- Prueba de mundo: 6018 muestras de carretera, error máximo 0,014 m, costuras verificadas, 275712 triángulos base. Prueba de seis perfiles de arte superada. Capturas de revisión en km 0,265, 10,310 y 14,200.
- Pendiente: modelos finales de vegetación, texturas PBR de producción, livery original, rendimiento al conducir y fusión con rivales. Persiste advertencia de dos objetos al cerrar Godot.

## V9 — biblioteca de naturaleza original
- Dos árboles procedurales originales (andean_canopy y andean_cloud_canopy), con tronco ramificado y hojas trianguladas, más una roca estratificada con variaciones de color y rugosidad. Tres niveles de detalle por modelo. Complementan el catálogo privado de 24 GLB, no lo reemplazan.
- Integración por MultiMesh en zonas 3, 5 y 6, con exclusiones existentes de calzada y ocupación. Histéresis de LOD para reducir cambios frecuentes. Modelos decorativos sin nuevas colisiones.
- Prueba rally_nature_models_smoke.gd: nueve variantes de malla, presupuestos descendentes por LOD; árboles 6156/2816/1216 y 6324/2888/1244 triángulos; roca 240/110/49. Capturas reales en km 10,310, 17,900 y 22,000.
- Pendientes: copas más densas y texturizadas, integración de rocas con taludes, cascadas, vegetación de producción, livery y FPS durante conducción. No se modificó la física ni se fusionó con rivales.

## V10 — agua de montaña (prototipo)
- Ocho canales de agua visuales seleccionados por perfiles descendentes del terreno: cuatro cascadas/rápidos (km 8,850; 11,850; 17,710; 19,350) y cuatro quebradas (km 10,210; 20,595; 22,095; 23,710).
- Malla de cinta con shader de flujo animado y rocío localizado en las cascadas; rocas decorativas en los extremos. Se excluyen calzada, plataformas, túneles y puentes en los puntos comprobados. No cambia el drenaje físico ni añade colisiones.
- Prueba `godot --headless --path . --script tests/presentation/rally_water_features_smoke.gd` superada: 50 segmentos, 4+4 elementos, sin CollisionShape3D nuevos. Capturas de cámara de carrera en km 8,810, 17,670 y 22,055.
- Pendiente: visibilidad de las cascadas desde cámara de carrera (la primera queda parcialmente oculta por el talud y los árboles), continuidad y contacto de la cinta con el terreno entre muestras, integración con cauces existentes, materiales de roca húmeda de producción, efectos de espuma, vegetación ribereña y rendimiento. No son simulaciones de agua ni acantilados definitivos.

## V11 — fluidez y carga anticipada
- Se separa la preparación de carretera, teselas y decoración del árbol activo. Un hilo prepara un segmento en un nodo separado, mediante un adaptador de ruta de solo lectura; el hilo principal incorpora el resultado y actualiza las referencias de LOD.
- GLB importados reutilizados, precalentamiento de LOD por segmento, hasta 12 cambios de LOD por actualización. Visibilidad limitada por grupo, sin sombras de plantas pequeñas; modo Fluidez con FSR al 85 %, FXAA y sombras a 95 m; F8 alterna Calidad (resolución nativa, MSAA4x, SSAO). HUD muestra FPS. Menor sacudida de cámara B. No modifica físicas ni trazado.
- Comparativa gráfica RTX 3060 a 1280x720 (ventana de 12 s, coche colocado de 485 a 510 m, sin conducción continua; mismos ajustes gráficos): síncrono 395 frames, mediana 25,26 ms, p95 28,593 ms, máximo 1991,44 ms; anticipado 474 frames, mediana 25,136 ms, p95 27,537 ms, máximo 34,636 ms. Preparación asíncrona 1901 ms, incorporación 0,284 ms. No equivale a una prueba de toda la carrera. Saltos F1–F6 conservan carga síncrona.
- Reproducir: godot --path . --script tools/dev/valle_stream_benchmark.gd (añadir -- sync-stream para comparación). Pendiente medir conducción rápida, todos los biomas y memoria; no se garantiza 60 FPS.
