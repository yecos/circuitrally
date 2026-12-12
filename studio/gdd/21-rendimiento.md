---
id: rendimiento
titulo: Rendimiento
categoria: Técnica
orden: 21
estado: borrador
etiquetas: []
fuentes: [docs/RECURSOS.md]
---

- Todo elemento repetido lleva distancia de visibilidad (`AssetLibrary3D.apply_lod`).
- Los coches GT cambian entre tres LOD según la distancia. El LOD0 ronda los 100.000 triángulos (Asset Manager).
- Cada LOD de los GT incluye sus propias texturas (~8 MB por archivo): oportunidad de reducción documentada en `docs/RECURSOS.md`.

Objetivos de fotogramas y presupuesto: Pendiente de definir. Optimización gráfica: ART-09 (#15).
