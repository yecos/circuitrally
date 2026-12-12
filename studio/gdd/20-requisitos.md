---
id: requisitos
titulo: Requisitos técnicos
categoria: Técnica
orden: 20
estado: borrador
etiquetas: []
fuentes: [docs/ARCHITECTURE.md, docs/CONTRACTS.md]
---

- Godot 4.7.2, GDScript tipado, render Forward+.
- Windows y Linux: la CI compila y arranca ambos ejecutables en cada publicación.
- Escala 1 unidad = 1 metro; vehículos orientados a -Z.
- `presentation/` y `gameplay/` se comunican solo mediante los contratos de `core/contracts/`.
