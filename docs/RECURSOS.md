# Recursos grandes

Medido el 2026-12-12 sobre `develop`.

| Dato | Valor |
| --- | --- |
| Historial completo de Git (`.git`) | 148 MB |
| Modelos GLB versionados | 22 archivos, 108 MB |
| Texturas PNG / JPG | 208 / 414 archivos, 58 / 30 MB |
| Archivo más grande | `assets/vehicles/gt_r1/gt_r1_lod0.glb`, 10,7 MB |
| Blender, audio | ninguno en el repositorio |

## Decisión: Git normal, sin Git LFS
- El tamaño actual cabe con holgura en GitHub (avisa a partir de 50 MB por archivo y rechaza más de 100 MB).
- Git LFS tiene una cuota gratuita limitada de almacenamiento y de descarga, y cada clon y cada ejecución de la CI la consumen. Superarla exige pagar, y migrar lo ya publicado reescribiría el historial. No compensa ahora.
- Se revisará si `.git` supera ~1 GB o si hacen falta archivos de más de 50 MB.

## Reglas
| Tipo | Dónde | Regla |
| --- | --- | --- |
| GLB del juego | `assets/` | Solo las versiones que usa el juego. Optimiza antes de publicar |
| Fuentes de Blender (`.blend`) | Fuera del repositorio (`~/Projects/circuitrally-art-source` en el equipo de Mateo) | No se versionan. Las copias `.blend1` se ignoran |
| Texturas | `assets/` | Las que usa el juego; preferir JPG o WebP para color y PNG solo con transparencia |
| Audio | `assets/audio/` | OGG para el juego; WAV originales fuera del repositorio |
| Referencias, conceptos, capturas | Fuera de `assets/` | Pendiente de Studio Hub: catálogo con miniaturas locales sin duplicar originales pesados |
| Compilaciones | `builds/`, `exports/` | Nunca se versionan; las publica la CI como artefactos |

Circuit Rally Hub avisa al publicar archivos de más de 20 MB y bloquea los de más de 50 MB.

## Oportunidad detectada
Cada nivel de detalle de los coches GT incluye sus propias texturas: en `gt_r1`, 8 de los 10,7 MB del LOD0 son 54 imágenes, y el LOD2 lleva las mismas 8 MB. Compartir las texturas entre los tres LOD (texturas externas o un material común) reduciría los 108 MB de GLB a menos de la mitad. Es trabajo de arte (#49): no se ha cambiado nada.

## Procedencia y licencias
Los recursos externos se anotan en `docs/ART_DIRECTION.md` con su origen y licencia antes de publicarlos. El repositorio es público: no subas recursos cuya licencia no permita redistribuirlos.
