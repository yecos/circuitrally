---
id: direccion-artistica
titulo: Dirección artística
categoria: Arte y sonido
orden: 17
estado: en revisión
etiquetas: [referentes, luz, vegetacion, efectos]
fuentes: [docs/ART_DIRECTION.md, docs/history/V4_VISUALS.md, studio/galeria/img-20261212-46c4b0.json, studio/galeria/img-20261212-854eb5.json]
---

Base actual: coches GT con pintura brillante y un color por equipo; materiales procedurales de asfalto, pianos, escapatorias y hierba; tres momentos del día combinables con lluvia; Forward+ con niebla, reflejos y oclusión ambiental.

Estilo definitivo: pendiente de ART-01 (#7).

## Distancia entre los referentes y el juego — revisión del 12/12/2026

Comparación de los referentes prioritarios de cámara (`46c4b0` asfalto, `8c90bf` tierra; conceptos IA) con las capturas reales de la prueba de cámara B en Valle Andino (`4cb0e7`, `854eb5`). El encuadre ya se parece; la diferencia está en:

| Aspecto | Juego hoy | Para acercarse al referente |
| --- | --- | --- |
| Luz | Plana de mediodía, sombras cortas | Sol bajo (10–20°) y cálido a contraluz, sombras de 4 cortes, cielo con nubes, probar tonemap AgX |
| Profundidad | Fondo nítido y del mismo verde | Niebla volumétrica más densa en el valle, nubes bajas, picos nevados lejanos más claros y azules |
| Relieve | Colinas lisas, taludes facetados | Taludes de roca junto a la cuneta, piedras sueltas, texturas por pendiente |
| Vegetación | Árboles y cafetales sueltos sobre césped | Pinos altos en capas, helechos, matorral y flores en el borde (MultiMesh con LOD) |
| Bordes de carretera | Asfalto limpio y arcén uniforme | Guardarraíl hacia el barranco, muro rojo y blanco, chevrons amarillos, banderas, cinta y público |
| Superficie | Asfalto uniforme | Calcomanías de parches, grietas, frenadas y hojas; surcos y grava en tierra |
| Coche | Carrocería limpia | Barro acumulado según los metros en tierra, polvo, sombra de contacto, daño visible |
| Velocidad | Imagen estática | Desenfoque radial en los bordes, llamaradas de escape, polvo y salpicadura más densos |

Ya existen y se conservan: humo, polvo, grava, salpicadura, chispas, marcas de frenada (`vehicle_effects.gd`), lluvia y relámpagos, SSAO, SSR, glow y niebla volumétrica. `project.godot` no configura TAA ni FSR.

**Decisión pendiente:** todos los referentes muestran compactos de rally (hatchback, alerón de techo, barro); el juego usa el GT-R1 #07, un GT de circuito. Decidir si conviven (GT en circuito, compactos en tramo) antes de invertir en modelos, cámara y sonido (#4, #7).
