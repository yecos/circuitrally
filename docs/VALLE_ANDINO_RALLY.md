# Valle Andino Rally — diseño técnico

Primer escenario principal de Circuit Rally: una ruta de montaña de punto a punto de 25 km inspirada en los Andes colombianos. Épica: #38. El circuito cerrado actual se conserva como pista de entrenamiento y pruebas.

## Estado

| Fase | Issue | Responsable | Estado |
| --- | --- | --- | --- |
| F1 Auditoría y diseño técnico | #39 | yecos (integración) | Este documento |
| F2 Datos del trazado y ruta 3D de 25 km | #40 | yecos (integración) | Hecha: recorrible con la física actual |
| F3 Terreno adaptado a la carretera | #41 | yecos (integración) | Hecha: `RallyTerrain`, compartido por física y mallas |
| F4A Mallas de carretera y terreno por segmento | #42 | yecos (arte) | Hecha: `RallyWorld3D` en `presentation/tracks/rally/` |
| F4B Colisiones y barreras de la ruta abierta | #43 | niyes112 (jugabilidad) | Pendiente |
| F5 Streaming de segmentos | #44 | integración | Hecha: `RallyStreamer` con capas para mallas y colisiones |
| F6 Carreras de punto a punto | #45 | niyes112 (jugabilidad) | Pendiente |
| F7 Rally Track Studio y minimapa | #46 | integración | Hecha: inspección (sin edición visual) |
| F8 Catálogos de assets | #47 | yecos (arte) | Hecha: `RallyAssetCatalog` y `RallyScatter3D` en `presentation/environment/rally/` |
| F9 Copiloto | #48 | integración + arte | Pendiente. Los datos (curvas, eventos) ya existen |
| F10 Vehículos GT, pruebas y optimización | #49 | integración | Pendiente. Depende de PR #51 |
| Física en pendientes y rutas abiertas | #50 | niyes112 (jugabilidad) | Pendiente |

## La ruta medida

Valores de `tools/dev/rally_route_report.gd` sobre `core/track_data/rally/valle_andino.json`. La prueba `tests/integration/rally_route_smoke.gd` los vuelve a comprobar en cada PR.

| Dato | Objetivo | Medido |
| --- | --- | --- |
| Longitud de salida a meta (polilínea 3D) | 25.000 m | 25.000,4 m |
| Zona de desaceleración tras la meta | — | 340 m |
| Curvas | ~120 | 120: 10 horquillas, 12 lentas, 43 medias, 55 rápidas |
| Radio mínimo | — | 13 m (horquilla) |
| Ancho | 6,5 a 11 m | 7,0 a 11,0 m |
| Altitud salida / máxima / meta | 1.450 / 2.300 / 1.480 m | 1.450,0 / 2.300,0 (km 14,2) / 1.480,0 m |
| Pendiente máxima (ventana de 20 m) | físicamente coherente | 12,4 % en una rasante del km 23,7; 48 m por encima del 12 % |
| Peralte máximo | — | 8° en horquillas, 6° en el resto |
| Cruces no intencionados / discontinuidades | 0 | 0 / 0 |
| Extensión en planta | — | 9,5 × 9,1 km, 850 m de desnivel |
| Tiempo con la física actual (piloto automático, objetivo 30 m/s) | 12 a 18 min | 16:57, sin salidas de pista ni recuperaciones |
| Construcción de la ruta | — | ~1,8 s, 12.733 muestras cada 2 m |
| Consulta de distancia (`distance_at`) | — | ~59 µs en GDScript |

| Sector | Km | Longitud | Altitud | Bioma | Ancho | Curvas | Carácter |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 01 Pueblo Andino | 0–3,5 | 3.500 m | 1.450 → 1.490 | `andean_town` | 8,5 (9,5 en la salida) | 17 | Salida, plaza adoquinada, esquinas urbanas de 16–25 m, salida progresiva a carretera |
| 02 Ruta del Café | 3,5–8 | 4.500 m | 1.490 → 1.760 | `coffee_hills` | 7,5 | 21 | Curvas rápidas enlazadas de 80–250 m, rectas cortas y medias, rasantes suaves |
| 03 Ascenso del Cóndor | 8–13 | 5.000 m | 1.760 → 2.200 | `andean_slopes` | 7,0 (7,5 en horquillas) | 25 | Escalera de 10 horquillas con muros y guardarraíles, miradores y eses. El más técnico |
| 04 Cumbre de la Niebla | 13–17 | 4.000 m | 2.200 → 2.300 → 2.150 | `paramo` | 7,0 | 19 | Punto más alto, dos túneles, curvas medias, miradores |
| 05 Descenso del Abismo | 17–21,5 | 4.500 m | 2.150 → 1.776 | `canyon` | 8,5 (10–11 en adelantamientos) | 18 | Rectas rápidas, tres puentes, frenadas fuertes tras recta, barreras sobre barrancos |
| 06 Bosque Esmeralda | 21,5–25 | 3.500 m | 1.776 → 1.480 | `cloud_forest` | 7,2 | 20 | Curvas enlazadas técnicas, último tramo rápido y recta de meta con público |

Para ver la ruta:

    godot --headless --path . --script tools/dev/rally_route_report.gd -- res://core/track_data/rally/valle_andino.json /tmp/valle_andino.png
    godot --headless --fixed-fps 60 --path . --script tools/dev/rally_full_drive.gd -- 30 5

El primero valida e imprime las estadísticas y dibuja la vista cenital (coloreada por sector, puentes en blanco, túneles en gris oscuro, puntos cada km) y el perfil (en rojo los tramos por encima del 12 %). El segundo conduce los 25 km con un rival en piloto automático y la física actual, más rápido que el tiempo real.

## Arquitectura

```text
valle_andino.json ──▶ RallyRouteBuilder ──▶ RallyRouteData ──▶ RallyRoute (TrackSpline)
  (diseño editable)     (determinista)        (muestras 3D,        │  coche, rivales, carrera
                                               rejilla espacial,    │  (misma interfaz que el
                                               sectores, curvas,    │   circuito cerrado)
                                               eventos, segmentos)  │
                        RallyRouteValidator ◀──────┘                └──▶ futuros: terreno, mallas,
                                                                         colisiones, streaming,
                                                                         copiloto, Track Studio
```

Todo está en `core/track_data/rally/` y no depende de `gameplay/` ni de `presentation/`.

- **`valle_andino.json`** — el diseño. Es la única fuente de verdad del trazado: se edita aquí y se regenera todo lo demás.
- **`RallyRouteBuilder`** — convierte el diseño en muestras. Sin azar: el mismo diseño produce la misma ruta en cualquier equipo.
- **`RallyRouteData`** — la ruta muestreada y sus consultas. No crea nodos.
- **`RallyRouteValidator`** — longitud, sectores, altitudes, pendientes, peraltes, radios, anchos, continuidad e intersecciones, más un tiempo orientativo con un modelo de masa puntual.
- **`RallyRoute`** — nodo que hereda de `TrackSpline` y responde a la misma interfaz con datos de ruta abierta.

### Por qué `RallyRoute` hereda de `TrackSpline`

El coche (`ArcadeCarController3D`), los rivales (`AIRacer3D`) y la carrera (`RaceManager3D`) tienen `var track: TrackSpline` y solo usan unas pocas llamadas: altura de la calzada, progreso, transformación por fracción y si el coche está en pista. Heredar permite conducir la ruta **sin modificar `gameplay/`**, que es de niyes112. Los cambios que sí necesita la jugabilidad están en #50 y #45.

Diferencias con el circuito cerrado:

| Llamada | Circuito cerrado | `RallyRoute` |
| --- | --- | --- |
| `get_length()` | Longitud de la vuelta | Distancia de salida a meta (25.000 m) |
| `get_progress_ratio()`, `get_world_transform_at_ratio()` | Dan la vuelta (`fposmod`) | Se recortan a 0..1. No hay unión invisible entre meta y salida |
| `get_drivable_surface_height()` | Calzada y, fuera, `TerrainProfile` | Calzada con peralte, arcén de 1,2 m y terreno de la propia ruta |
| `contains_surface_corridor()` | Banda alrededor de la pista | Siempre verdadero: el coche nunca consulta el terreno del circuito cerrado |
| `is_on_track()` | Ancho fijo | Ancho de la muestra |
| `get_sector_index()` | 1 a 3 por fracción | 1 a 6 según el diseño |
| Boxes | Calle de boxes | No hay |
| `set_control_point()` y similares | Editan el trazado | Devuelven `false`: la ruta se edita en su diseño |

Además ofrece llamadas propias por distancia: `stage_length()`, `distance_at(posición, pista)`, `frame_at_distance()`, `transform_at_distance()`, `spawn_transform()`.

`distance_at()` recuerda las últimas consultas cercanas (6 m) y las usa como pista. Así, en una escalera de horquillas o en un cruce a distinto nivel, un vehículo sigue en su tramo aunque otro esté más cerca en línea recta.

### Datos de cada muestra

Cada 2 m de calzada, en `RallyRouteData`:

| Dato | Campo | Unidad |
| --- | --- | --- |
| Coordenadas 3D | `positions` | m; `y = altitud − base_altitude` (1.450 m) |
| Distancia acumulada | `distances` | m, suma de tramos 3D entre muestras |
| Elevación | `positions[i].y + base_altitude` | m s. n. m. |
| Curvatura | `curvatures` | 1/m, positiva hacia la derecha (igual que `TrackSpline`) |
| Rumbo | `headings` | rad, 0 hacia −Z, positivo hacia la derecha |
| Ancho | `widths` | m, con transiciones de unos 40 m |
| Peralte | `banks` | grados, positivo si sube el lado derecho |
| Pendiente | `grades` | fracción (0,08 = 8 %), sobre ±10 m |
| Superficie | `surface_ids` → `surfaces` | `asphalt`, `cobblestone`, `gravel` |
| Sector | `sector_ids` | 1 a 6; el bioma está en `sectors` |
| Marcas | `flags` | puente, túnel, guardarraíl y muro por lado, precipicio por lado, público, adelantamiento, horquilla, rasante, urbano, mirador |
| Elemento de diseño | `element_ids` | índice del elemento del JSON |

Y por ruta: `sectors`, `curves` (inicio, fin, tipo, sentido, radio, ángulo), `events` (tramos de puente, túnel, público, adelantamiento, mirador y rasante), `spawn_points` (salida, inicio de cada sector y cada km), `segments` (50 de 500 m con su caja envolvente) y `fingerprint()` para comparar equipos.

### Cómo se genera

1. Cada sector es una lista de elementos: rectas (`["S", longitud]`) y curvas (`["L"|"R", radio, ángulo]`). Las curvas llevan clotoides de transición, como una carretera real, para que la curvatura no salte.
2. La altitud sigue un perfil por puntos clave con interpolación monótona (sin rebotes) y rasantes puntuales. En las curvas cerradas la pendiente baja al 45 % y la diferencia se recupera en el resto del sector: las horquillas son casi llanas, como en las carreteras de montaña.
3. Se integra la planta paso a paso (0,5 m) y se guarda una muestra cada 2 m.
4. La longitud se mide sobre la polilínea 3D resultante. Si un sector no mide lo que pide el diseño, se ajustan sus rectas no fijas y se repite (cuatro pasadas como máximo). El ajuste queda en `sector_trim`; el diseño actual ya está consolidado y los ajustes son de ±0,1 %.
5. Peralte según la curvatura (6° máximo, 8° en horquillas), suavizado en 30 m.
6. Se detectan curvas, horquillas (radio ≤ 25 m y giro ≥ 120°), rasantes, eventos, puntos de aparición y segmentos.

### Editar el trazado

Se edita el JSON, se comprueba con el informe y se revisa en Rally Track Studio (`rally.sh track-studio`), que vuelve a generar la ruta al abrirse:

- **Añadir o quitar una curva:** insertar o borrar un elemento. Si la longitud del sector cambia, el generador ajusta sus rectas; el informe muestra el ajuste.
- **Modificar una curva:** cambiar radio o ángulo. `spiral` fija la longitud de las clotoides.
- **Elevación:** mover puntos de `elevation.points` o añadir rasantes en `elevation.crests` (`[distancia, altura, longitud]`).
- **Ancho, superficie y marcas:** opciones `w`, `surface` y `flags` del elemento.
- **Una recta que no debe cambiar** (salida, puentes): `"fixed": true`.

El validador detecta pendientes excesivas, intersecciones (dos tramos alejados en el recorrido a menos de su ancho más 6 m en planta, salvo puente o túnel con 7 m de separación vertical) y discontinuidades. La edición visual en Track Studio queda pendiente: hoy solo inspecciona.

## Auditoría (F1)

Base auditada: `integration/ci-y-linea-base` (c06240c), que reúne la arquitectura modular aún sin fusionar en `main` (PR #6). La rama de arte `art/yecos/gt-r1-preview` (PR #51) no se ha modificado; F10 la integrará cuando se fusione.

**Lo que ya sirve:** la separación `core/` ↔ `gameplay/` ↔ `presentation/` y el uso de `TrackSpline` como única geometría compartida. La ruta abierta encaja en esa misma frontera.

**Lo que asume un circuito cerrado:**

- `TrackSpline` usa `fposmod` en todas las consultas por fracción: una ruta abierta uniría meta y salida. `RallyRoute` lo resuelve sin tocar `gameplay/`.
- `Curve3D.get_closest_offset()` recorre todos los puntos: en 25 km serían ~56.000 por consulta, varias veces por coche y fotograma. `RallyRouteData` usa una rejilla espacial de 32 m.
- `TrackVisuals3D` y `TrackBarriers3D` construyen la pista entera al recibir `track_rebuilt`. Con 25 km no es viable: F4 y F5 construirán por segmentos. **Por eso `RallyRoute` no se monta con `TrackAssembly`.**
- `TerrainProfile` es una función global del circuito cerrado (alturas de ±2 m alrededor del origen). La ruta tiene su propio terreno, `RallyTerrain`.

**Necesidades de jugabilidad** (#50, de niyes112):

- El coche no cabecea con la pendiente (`rotation.x = 0`) y la gravedad no actúa en subidas y bajadas: la velocidad es plana. Hoy la ruta se conduce igual de rápido hacia arriba que hacia abajo.
- La recuperación del piloto automático salta `ratio + 0.012`: 300 m en 25 km. Debería medirse en metros.
- La anticipación del piloto automático y de los rivales usa `fposmod`; al final de la ruta, `RallyRoute` la recorta.
- La adherencia no depende de la superficie; `RallyRouteData` ya la publica por muestra.
- Con velocidad objetivo alta (48 m/s), el rival termina pero pasa 490 s de 22 min fuera de la calzada: está ajustado para la pista de 14 m del circuito y no para carreteras de 7 m. A 30 m/s no sale nunca.
- `RaceManager3D` cuenta vueltas y 3 sectores; F6 (#45) añade salida, meta, parciales por sector y distancia restante con nuevos campos de `RaceState`.

## Fases siguientes

### F3 — Terreno (#41) — hecha

`RallyTerrain` (`core/track_data/rally/rally_terrain.gd`) da la altura del suelo en cualquier punto (x, z). Es una función pura: misma semilla (`seed` del diseño), mismo terreno en Linux y Windows. La usan la física, a través de `RallyRoute.get_drivable_surface_height()`, y las mallas de F4. Se construye junto con la ruta en ~0,5 s.

Capas, de abajo arriba:

1. **Relieve natural.** Un campo base que suaviza las altitudes de la ruta (celdas de 128 m), ruido fractal con amplitud por bioma y montañas con crestas (`FRACTAL_RIDGED`) que crecen al alejarse de la carretera, de 70 a 700 m. Amplitudes en `terrain.biomes` del diseño: pueblo ±4 m; cafetal ±30 m con montañas de 160 m; Cóndor ±45 y 380 m; páramo ±35 y 260 m; cañón ±50 y 320 m; bosque ±35 y 220 m.
2. **Ríos y quebradas.** Uno bajo cada puente: Quebrada La Honda (8 m), Río del Abismo (22 m) y Quebrada Esmeralda (10 m). Se trazan con meandros hasta 900 m a cada lado y se detienen antes de acercarse a otro tramo de carretera. El cauce baja 2,5 cm por metro. `water_level_at()` da el nivel del agua para las mallas.
3. **La carretera manda.** Dentro de la plataforma (calzada + arcén de 1,2 m) el terreno es la calzada, con su peralte y la misma superficie que pisa el coche. Fuera, taludes de pendiente limitada hasta el relieve: desmonte 1:1 y terraplén 1:1,5. Donde el diseño marca `wall_*`, el desmonte es de 6:1 (muro de contención). Donde marca `cliff_*` o `guard_*`, el terraplén es de 2,5:1 (escollera o precipicio). Bajo los puentes queda al menos 9 m de vacío; sobre los túneles, 14 m de montaña. Hay nueve plataformas llanas para el parque de asistencia, la iglesia, la plaza, casas, dos fincas cafeteras, dos miradores y el parque cerrado de meta (`terrain.platforms`).

Las restricciones de todos los tramos a menos de 110 m se combinan con máximo y mínimo y se relajan con la distancia. Por eso el terreno es continuo también entre las patas de una escalera de horquillas, donde dos carreteras compiten por el mismo talud. Cuando los taludes de dos tramos no caben en el espacio disponible (un 1 % de los puntos medidos), `sample()` devuelve `conflict = true` con los límites `lo` y `hi`. Ahí F4 debe construir un muro; la carretera más cercana tiene prioridad y, en los 2 m junto a cualquier borde, el terreno converge a esa calzada.

Comprobaciones (`RallyTerrainChecks`, en la prueba `rally_terrain_smoke` y en `tools/dev/rally_terrain_report.gd`):

| Comprobación | Resultado |
| --- | --- |
| Terreno = calzada en el centro y a ±(borde − 0,3 m), cada 10 m | 7.296 puntos, diferencia máxima 2,4 cm |
| Escalón al salir de la calzada, a la altura del coche | 3,4 cm |
| Saltos fuera de zonas de muro (perfiles de ±150 m cada 50 m, medidos a 5 mm) | 0 |
| Vacío bajo los puentes | 9,2 m como mínimo |
| Montaña sobre los túneles | 14,0 m como mínimo |
| Plataformas que invaden una calzada (con sitio para el talud) | 0 |
| Relieve total del mapa | 976 m |
| Consulta `height_at()` | ~88 µs en GDScript |

Recorrido completo con el terreno real: a 30 m/s, igual que antes (16:57, sin salidas). A 48 m/s, el coche sale de la calzada 488 s y el mayor cambio de altura es de 0,5 m por fotograma, sin saltos.

Para ver el relieve:

    godot --headless --path . --script tools/dev/rally_terrain_report.gd -- res://core/track_data/rally/valle_andino.json /tmp/terreno

Escribe `terrain_overview.png` y detalles de la escalera de horquillas, el Río del Abismo y un túnel, con relieve sombreado. Tarda alrededor de un minuto.

**Límites conocidos.** El coche no tiene gravedad (#50): si sale de la calzada junto a un muro o un precipicio, su altura sigue al terreno al instante. Las barreras de F4B evitan llegar ahí. A ~88 µs por consulta, una malla de 500 × 300 m con celdas de 4 m necesita ~0,8 s: F5 la construirá en un hilo y podrá guardar las alturas en caché.

### F4A — Mallas de carretera y terreno (#42) — hecha

Todo en `presentation/tracks/rally/`. Solo es visual: lee `RallyRoute` (datos y terreno) y no crea colisiones.

| Clase | Qué hace |
| --- | --- |
| `RallyWorld3D` | Nodo raíz. `attach(route)`, `build_base()`, `build_segment(i)`, `free_segment(i)` y `stats` |
| `RallyRoadBuilder3D` | Malla de un tramo [inicio, fin]: calzada, arcenes, marcas, franja de transición, puentes y túneles |
| `RallyTerrainTiles3D` | Teselas de terreno de 256 m alineadas con el mundo, en tres detalles, y el horizonte |
| `RallyMaterials3D` | Materiales procedurales compartidos: asfalto (el del circuito), adoquín, grava, terreno, agua, hormigón y marcas |
| `RallyMeshBatch3D` | Acumula triángulos por material y orienta las caras |

**Carretera.** Cada segmento usa las muestras de la ruta (cada 2 m) entre la primera en o tras su inicio y la primera en o tras su final. El final de un segmento es exactamente el inicio del siguiente, así que no hay costuras. Los puntos de la calzada se calculan con la misma fórmula que la física (`p + derecha · lateral`, con el peralte), así que la calzada dibujada es la que pisa el coche: la prueba mide 6.018 triángulos de cuatro segmentos y la mayor separación es de 1,4 cm.

| Pieza | Detalle |
| --- | --- |
| Calzada | Material de su superficie: asfalto, adoquín (pueblo, 382–527 m) o grava. UV: 0–1 a lo ancho y 1 cada 5 m a lo largo |
| Arcén | 1,2 m de grava; adoquín en el pueblo y asfalto en puentes y túneles |
| Marcas | Líneas de borde blancas y eje amarillo: discontinuo en las zonas de adelantamiento y doble continuo en el resto. Solo en asfalto |
| Transición | Franja de 6,6 m a cada lado que baja del arcén al terreno exacto. Se corta sobre otra calzada, en puentes y en túneles |
| Puentes | Losa de 1,4 m de canto, pretiles de hormigón de 0,95 m y pilas cada 36 m hasta el fondo del valle |
| Túneles | Hastiales de 4,6 m, bóveda, banda de luz y luces cada 30 m; fachada de hormigón en cada boca |

**Terreno.** Teselas de 256 m alineadas con el mundo: dos teselas vecinas del mismo detalle calculan las mismas alturas y normales en su borde (la prueba lo comprueba). Entre detalles distintos, un faldón vertical tapa las grietas.

| Detalle | Celda | Dónde | Cuándo se construye |
| --- | --- | --- | --- |
| Alto | 4 m | 330 teselas a menos de 300 m de la ruta, cada una de un segmento | Con su segmento; se ve hasta 900 m |
| Bajo | 32 m | Las mismas 330 | En la base; se ve desde 900 m, o siempre si su segmento no está construido |
| Lejano | 64 m | El resto del mapa más 1,5 km, en bloques de 1 km | En la base |
| Horizonte | 128–256 m | Un anillo de 6 km alrededor | En la base |

Bajo la calzada, la malla se hunde 0,6 m. En la franja de transición se rebaja hasta el nivel del borde, porque en la esquina cóncava al pie de un desmonte un triángulo de 4 m asomaría por encima del arcén. Delante de las bocas de túnel se abre un hueco. El terreno se colorea por altitud (páramo desde ~2.050 m) y por la pendiente real de cada cara (tierra y roca en taludes y muros). Los ríos son cintas de agua sobre el cauce.

Cada pieza lleva su nodo en su propia posición, así los rangos de visibilidad se miden desde ella.

**Presupuesto medido** (los 50 segmentos, uno a uno, en Linux):

| | Mínimo | Media | Máximo |
| --- | --- | --- | --- |
| Triángulos de carretera por segmento | 8.046 | 8.626 | 14.314 |
| Triángulos de terreno alto por segmento | 8.704 | 57.445 | 139.264 |
| Teselas altas por segmento | 1 | 6 | 16 |
| Tiempo de construcción por segmento | 0,8 s | 1,4 s | 2,8 s |

La base (terreno lejano, bajo y horizonte, más los ríos) tiene 225.000 triángulos y tarda ~4,5 s. No se ha medido aún la velocidad de fotogramas: es de F10, en la RTX 3060.

Capturas (necesita ventana):

    godot --path . --script tools/dev/rally_world_capture.gd -- /tmp/capturas [distancia:vista ...]

Vistas: `chase` (detrás del coche), `side` y `aerial`. Sin distancias, hace once capturas a lo largo de la ruta.

**Pendiente para otras fases**

- Construir un segmento bloquea entre 0,8 y 2,8 s: F5 debe hacerlo en un hilo, con caché de alturas o con menos detalle.
- La cámara de carrera usa el `far` por defecto (4 km). Desde lo alto se verá el corte del terreno: hay que subirlo para la ruta (presentación, F10).
- Los muros de contención, los guardarraíles y los edificios llegan con F8. Los desmontes 6:1 siguen siendo roca y las fachadas de los túneles, un muro liso.
- Desde el km 10 se ve, al oeste, el terreno lejano bajo la niebla como un mar de nubes. Se revisará con el clima de F5 o F10.

### F4B — Colisiones (#43)

Las colisiones (guardarraíles, muros, barreras sobre precipicios) se generan de las marcas `guard_*`, `wall_*` y `cliff_*`. Son de jugabilidad.

### F5 — Streaming (#44) — hecha

`RallyStreamer` (`core/integration/rally_streamer.gd`) carga y libera los 50 segmentos. Trabaja con capas (`SegmentStreamLayer`, ver [CONTRACTS.md](CONTRACTS.md#capas-de-streaming)): hoy, las mallas de F4A (`RallyVisualLayer`); las colisiones de F4B (#43) se añadirán como otra capa, sin cambiar el administrador.

```gdscript
var world := RallyWorld3D.attach(route)
world.build_base()                       # pantalla de carga, ~4,5 s
var streamer := RallyStreamer.new()
add_child(streamer)
streamer.setup(route)
streamer.add_layer(RallyVisualLayer.create(world))
streamer.add_layer(capa_de_colisiones)
streamer.focus.append(coche_del_jugador)
streamer.rivals.append_array(coches_rivales)
streamer.load_now()                      # la ventana inicial, bloqueando
```

Usa `add_layer()`. Una variable local `Array[SegmentStreamLayer]` en el script que llama hace que Godot 4.7 deje los scripts vivos al salir (`resources still in use at exit`, que `test.sh` cuenta como fallo), aunque esa línea no se ejecute.

**Ventana.** Por cada jugador se cargan los segmentos desde `behind_segments` (1) por detrás hasta `ahead_segments` (2) por delante, más lo que recorre en `lookahead_seconds` (8 s) a su velocidad, estimada con la distancia recorrida. Las capas con `follows_rivals` añaden el segmento de cada rival y el siguiente. Un segmento se libera cuando queda a más de `keep_margin` (1) segmentos de la ventana; así no se carga y descarga al ir y venir por un borde. La ventana se recalcula cada `update_interval` (0,1 s). Todas las distancias son propiedades exportadas.

**Prioridad y carga.** Primero lo que está delante del jugador, de cerca a lejos; después, lo que queda detrás. Se preparan hasta `max_workers` (2) segmentos a la vez en `WorkerThreadPool`. Los hilos dejan el resultado en una bandeja con cerrojo; el resto del estado solo lo toca el hilo principal. Se monta como mucho `commits_per_frame` (1) segmento por fotograma. Lo preparado que deja de hacer falta se descarta sin montarlo. Al salir del árbol, el administrador espera a sus tareas: ningún hilo sigue leyendo la ruta después de liberarla.

**Seguridad en hilos.** Las consultas de `RallyRouteData` y `RallyTerrain` solo leen. Lo único que se creaba la primera vez que se usaba (el índice espacial de la ruta y la caché de materiales) se prepara en `prepare_threads()`, en el hilo principal.

**Medido** (`tests/integration/rally_streaming_smoke.gd`, sin ventana, cuatro ejecuciones): un coche a 252 km/h cruza la escalera de horquillas (km 8,4 → 10,9) en tiempo real.

| | Resultado |
| --- | --- |
| Fotogramas con el segmento del coche sin montar | 0 |
| Trabajo del administrador por fotograma, máximo | 0,85–2,1 ms |
| Montaje de un segmento, máximo | 0,5 ms |
| Mayor intervalo entre fotogramas | 7–9 ms |
| Preparación de un segmento en un hilo, máximo | 1,6 s |
| Segmentos de mallas montados a la vez, máximo | 6 |

Además, el rival parado en el km 20 conserva su capa de colisiones (de prueba) y no carga mallas. Al terminar no quedan nodos huérfanos.

Con render real (`tools/dev/rally_stream_drive.gd`, RTX 3060, km 8 → 10,5 a 45 m/s): 0 fotogramas sin segmento; montaje de un segmento, como mucho 1,8 ms; hasta 360 llamadas de dibujo y 588.000 primitivas por fotograma. **No es una medida de 1080p:** el gestor de ventanas encajó la ventana en 461 × 510 y el render fue a 1280 × 720. Hubo un pico aislado de 81 ms a los 130 m de empezar, probablemente la primera compilación de los shaders (no se ha confirmado). El rendimiento a 1080p y 60 fps se mide en F10.

**Origen flotante: no hace falta.** La ruta cabe en 9,5 × 9,1 km con la salida en el origen. A 9.500 m del origen, un `float` de 32 bits tiene una precisión de ~1 mm (2⁻¹⁰ m), suficiente para física y render. Si una ruta futura fuera más larga, centrarla en su caja envolvente reduce la distancia máxima a la mitad sin coste; el origen flotante solo merecería la pena por encima de ~30 km del origen (precisión de 2 mm).

### F6 — Carreras de punto a punto (#45)

Los tramos cortos son ventanas de la misma ruta: `{inicio_m, fin_m, sentido}`.

| Modalidad | Tramo |
| --- | --- |
| Contrarreloj 5 km | p. ej. km 8–13 (Ascenso del Cóndor) |
| Rally corto 10 km | km 0–10 |
| Rally intermedio 15 km | km 0–15 |
| Rally completo | km 0–25 |
| Inverso | km 25–0 |
| Ida y vuelta 50 km | km 0–25 y 25–0, con parada en la meta |
| Entrenamiento libre | Toda la ruta, teletransporte, sin cronómetro |

Propuesta de contrato para niyes112 (`RaceState` o un `StageState` nuevo): `stage_distance`, `distance_covered`, `distance_remaining` (m), `checkpoint_index`, `split_times` (s), `penalty_time` (s), `wrong_way` (bool). Los checkpoints salen de los sectores y de los kilómetros. El sentido inverso necesita que `RallyRoute` invierta distancias, peraltes y lados; queda para F6.

### F7 — Rally Track Studio (#46) — hecha

`scripts/dev/rally.sh track-studio` (o `rally.ps1 track-studio`, o la skill `/track-studio`) abre `scenes/development/rally_track_studio.tscn`. Genera la ruta, monta el terreno lejano y carga con `RallyStreamer` los segmentos que rodean la cámara. No usa gameplay ni física.

| Qué | Cómo |
| --- | --- |
| Vuelo libre | Botón derecho para mirar, WASD, Q/E para bajar y subir, Mayús para ir más rápido, rueda para la velocidad |
| Vista cenital | T o la casilla: cámara ortográfica a 1,5 km sin niebla; WASD desplaza, la rueda acerca |
| Ir a un punto | Campo de km, botones de salida, sectores y meta, ±500 m (Re Pág / Av Pág), o pulsar en el minimapa o el perfil |
| Información | km, sector y bioma, altitud, pendiente, radio, peralte, ancho, superficie, marcas y altura de la cámara |
| Capas | Sectores (postes y nombres), segmentos de 500 m, curvas (tipo, sentido, radio y ángulo) y salidas |
| Minimapa | Recorrido coloreado por sector, túneles en gris, puentes en blanco, segmentos montados resaltados y posición de la cámara |
| Perfil | Altitud con la pendiente por colores (verde < 4 %, amarillo, naranja, rojo > 10 %) y la posición actual |
| Iluminación | Momentos del día de `WeatherState` y lluvia |
| Rendimiento | fps, llamadas de dibujo, primitivas, segmentos montados y en cola, tiempos de montaje y preparación; «Medir 5 s» da media, p99 y máximo |

Los controles de paso los define F6 (#45): hasta entonces se ven los cortes de sector. Las colisiones las añade F4B (#43): el panel lo indica.

Prueba: `tests/integration/rally_track_studio_smoke.gd` (unos 30 s). Teletransporta a cinco puntos y comprueba que su segmento está cargado. También comprueba la información del sector (Cumbre), el clic en el minimapa, la vista cenital, las capas, la iluminación, la medición y que no queden nodos huérfanos.

Pendiente: editar el trazado desde la escena (mover curvas o puntos de elevación y guardar el JSON).

### F8 — Assets (#47) — hecha

Catálogo de 26 recursos provisionales en 11 familias (`presentation/environment/rally/rally_asset_catalog.gd`), colocados por segmento con `RallyScatter3D` (`rally_scatter.gd`) y dibujados con `MultiMeshInstance3D`. No se ha usado ningún servicio externo: las mallas se construyen en código con primitivas y color por vértice.

| Familia | Recursos |
| --- | --- |
| colonial | `casa_colonial`, `iglesia_colonial`, `kiosko_plaza` |
| finca | `casa_finca`, `secadero_cafe` |
| vegetacion | `cafeto`, `platanera`, `eucalipto`, `palma_cera`, `arbol_niebla`, `helecho_arboreo`, `frailejon`, `arbusto`, `pajonal` |
| rocas | `roca`, `roca_grande` |
| guardarrail, muros | `guardarrail`, `muro_piedra` (tramos de 4 m) |
| senales, postes | `senal_curva`, `hito_km`, `poste_electrico` |
| publico, porticos, mobiliario | `grupo_publico`, `portico`, `farol`, `banca`, `carpa_servicio` |

Puentes y túneles no están en el catálogo: su forma depende del trazado y la genera `RallyRoadBuilder3D` (F4A).

**Medidas y anclaje.** Cada entrada declara tamaño (ancho X, alto Y, fondo Z), distancia de dibujo y si proyecta sombra. El origen es el centro de la base, sobre el suelo. El frente mira a -Z: hacia la calzada o, en los pórticos, hacia el coche que llega. En las piezas lineales el largo va en X. Los edificios llevan hasta 1 m de cimiento bajo el anclaje. `tools/dev/rally_asset_sheet.gd` dibuja la lámina con todos los recursos y sus medidas.

**Sustituir un recurso por su modelo de Blender.** Se exporta como `assets/rally/<id>.glb`, con las mismas medidas (25 % de tolerancia), el mismo anclaje y una sola malla. El catálogo lo usa en lugar del provisional sin tocar el código. Hay que anotar su origen en [ART_DIRECTION.md](ART_DIRECTION.md).

**Colocación.** Es determinista: la semilla depende de la ruta y del segmento. Se calcula en el hilo de preparación del streaming y se monta en el principal.

| Qué | Dónde |
| --- | --- |
| Guardarraíl y muro de piedra | En los tramos con `guard_*` o `wall_*`, cada 4 m, salvo puentes y túneles |
| Señales de curva | Fuera de las curvas lentas (3) y de las horquillas (5) |
| Hitos y postes | Un hito cada kilómetro. Un poste eléctrico cada 50 m a la izquierda, salvo pueblo, muro, guardarraíl o precipicio |
| Pueblo | Casas coloniales cada 15 m y faroles cada 25 m donde hay `urban` |
| Público | Donde hay `spectators` |
| Pórticos | En el inicio de cada sector y en la meta |
| Plataformas del terreno | Iglesia, plaza (quiosco, bancas, faroles, casas), casas, fincas (casa, secadero, cafetal en hileras), miradores y parques (carpas) |
| Vegetación y rocas | Por bioma, hasta 130 m de la calzada. Por encima de 2150 m, páramo. Nunca sobre calzada, plataforma, río, talud de corte ni boca de túnel |

En toda la ruta: 27 277 instancias, de 461 a 1218 por segmento. La preparación tarda como máximo unos 150 ms por segmento, en un hilo aparte. El montaje de un segmento pasa de 0,47 a 1,11 ms con los recursos, según `rally_streaming_smoke`. Se agrupan por recurso en celdas de 128 m (256 m los de más de 600 m de dibujo), porque la distancia de dibujo se mide desde el centro de cada celda.

Solo es visual: los guardarraíles y muros no frenan el coche hasta F4B (#43).

Prueba: `tests/presentation/rally_assets_smoke.gd` (unos 8 s). Comprueba:
- Familias, medidas, anclaje y una malla por recurso.
- Colocación determinista y dentro del presupuesto.
- Que los recursos de suelo no caigan sobre la calzada ni floten.
- Iglesia, fincas, pórticos, hitos, guardarraíles y muros.
- Que cada recurso aparezca en algún sitio, un MultiMesh por celda y ningún nodo huérfano.

Pendiente:
- Medir el rendimiento en ventana a 1080p. La conducción con ventana se cortó varias veces antes de terminar.
- Modelos definitivos.
- Variedad de fachadas.
- Vegetación más allá de 130 m (hoy el terreno lejano no tiene vegetación).

### F9 — Copiloto (#48)

Notas generadas desde `curves` y `events`: grado de 1 (más cerrada) a 6 según el radio, «horquilla» para `hairpin`, «rasante», «puente», «túnel», «estrecha» donde el ancho baja, «no cortar» donde hay muro o precipicio al interior, y enlaces cuando dos curvas están a menos de 30 m. Se anuncian a una distancia proporcional a la velocidad (~3 s antes). Las notas editadas a mano se guardan junto al diseño. La presentación (texto, iconos y voz con audios provisionales) es de arte.

### F10 — Vehículos, pruebas y optimización (#49)

Integrar los cuatro GT de PR #51 conservando pivotes, materiales y LOD. Ajustes gráficos bajo/medio/alto/ultra y presupuesto por segmento. Medir FPS, tiempo de fotograma, RAM, VRAM y carga en la RTX 3060 de referencia, con cifras reales en este documento.

## Pruebas

- `tests/integration/rally_route_smoke.gd`: longitud 3D y de cada sector (±1 m), Curve3D como medida independiente, altitudes, curvas, horquillas, anchos, eventos, 50 segmentos contiguos, determinismo, consultas de `RallyRoute` cada 25 m (distancia, en pista, altura de calzada), ruta abierta sin vuelta, y dos conducciones con la física actual: horquillas del km 8,6 en subida y descenso del km 17,1.
- `tests/integration/rally_streaming_smoke.gd`: recorrido en tiempo real a 252 km/h por la escalera de horquillas sin segmentos sin montar ni bloqueos del hilo principal; colisiones de prueba que siguen a un rival; sin nodos huérfanos al terminar. Tarda unos 45 s.
- `tests/presentation/rally_world_smoke.gd`: la calzada dibujada coincide con la física (< 3 cm), sin costuras entre segmentos ni entre teselas, adoquín en el pueblo, puente y túnel con sus estructuras, terreno por debajo de la calzada, presupuesto por segmento, LOD medido desde cada pieza y liberación de segmentos. Tarda unos 15 s.
- `tests/integration/rally_terrain_smoke.gd`: todas las comprobaciones de `RallyTerrainChecks`, relieve de más de 500 m, determinismo del terreno, misma altura para la física y para el terreno lejos de la calzada, y escalón menor de 5 cm al salir de ella. Tarda unos 45 s.
- `tools/dev/rally_full_drive.gd`: los 25 km completos. No está en CI porque dura ~12 s con `--fixed-fps` y depende del ajuste del piloto automático; ejecutarla al cambiar el diseño.
- El circuito cerrado no cambia: no se ha modificado ningún archivo existente salvo la documentación. Godot exporta el diseño `.json` sin configuración adicional.
