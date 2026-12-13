# Dirección artística

Responsable: yecos. El estilo definitivo está pendiente de ART-01 (#7) y del acuerdo de #4.

## Base actual
- Coches GT de bajo detalle, con pintura brillante y un color por equipo.
- Materiales procedurales de asfalto, pianos, escapatorias y hierba, sin texturas externas.
- Valle Andino: adoquín, grava, terreno por altitud y pendiente, agua, hormigón y marcas viales (`presentation/tracks/rally/rally_materials.gd`), también procedurales. Para sustituirlos basta con cambiar el material: la calzada lleva UV de 0 a 1 a lo ancho y 1 cada 5 m a lo largo.
- Valle Andino: 26 recursos provisionales de bajo detalle (arquitectura colonial, fincas, vegetación andina, rocas, seguridad vial, público y mobiliario), con color por vértice y un solo material (`presentation/environment/rally/rally_asset_catalog.gd`). Lámina: `tools/dev/rally_asset_sheet.gd`.
- Tres momentos del día (día, hora dorada y noche) combinables con lluvia.
- Render Forward+ con niebla, reflejos y oclusión ambiental.

## Normas técnicas
- Escala: 1 unidad es 1 metro. Los vehículos miran hacia -Z.
- El coche necesita los pivotes `Wheel_FL`, `Wheel_FR`, `Wheel_RL` y `Wheel_RR`, y los materiales `BodyPaint`, `BodyDark` y `Accent`.
- El aspecto no define la colisión: la caja física del coche mide 1,55 × 0,72 × 3,0 m y pertenece a jugabilidad.
- Todo elemento repetido lleva distancia de visibilidad (`AssetLibrary3D.apply_lod`).
- Los elementos junto a la pista se colocan fuera de `TrackSpline.get_barrier_offset()`.
- Recursos de rally: `assets/rally/<id>.glb` sustituye al provisional del mismo `id`. Origen en el centro de la base, frente hacia -Z, medidas del catálogo con un 25 % de tolerancia y una sola malla (se dibuja con MultiMesh).

## Recursos externos
Anota aquí cada recurso antes de subirlo. Sin licencia compatible, no se incorpora.

| Archivo | Autor u origen | Licencia |
| --- | --- | --- |
| `assets/generated/*.glb` | Propios, `tools/generate_assets_blender.py` | Del proyecto |

### Valle Andino · Amanecer (13 de diciembre de 2026)

Ilustración original generada con ChatGPT para Circuit Rally en `assets/ui/valle_andino_amanecer.png`. Uso del resultado según https://openai.com/policies/terms-of-use/ y sujeto a derechos de terceros. El GT azul 07 y el paisaje son interpretaciones artísticas. Godot compone los textos y el avance por etapas en `presentation/ui/valle_loading.gd`. Las vistas de la Galería muestran el paso del 68 % en un montaje de interfaz. La alternativa B usa los puntos de elevación de la ruta.
