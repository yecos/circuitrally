# Modelos de las rutas de rally

Un archivo `<id>.glb` en esta carpeta sustituye al recurso provisional del mismo `id` del catálogo (`presentation/environment/rally/rally_asset_catalog.gd`), sin tocar el código.

- Origen en el centro de la base, sobre el suelo. Los edificios pueden llevar hasta 1 m de cimiento por debajo.
- Frente hacia -Z (hacia la calzada). En las piezas lineales, como el guardarraíl o el muro, el largo va en X.
- Medidas del catálogo, con un 25 % de tolerancia. La lista está en `docs/VALLE_ANDINO_RALLY.md` y en la lámina de `tools/dev/rally_asset_sheet.gd`.
- Una sola malla, porque se dibuja con MultiMesh.
- Anota el origen y la licencia en `docs/ART_DIRECTION.md`.
