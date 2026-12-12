# studio/ — contexto compartido del estudio

Información para los dos desarrolladores y sus asistentes de IA, versionada con el juego. Circuit Rally Studio Hub la muestra y la edita; todo se puede leer y modificar también a mano.

| Archivo | Quién lo edita | Para qué |
| --- | --- | --- |
| `estado.md` | Cualquiera, al cambiar algo importante | Estado actual del proyecto en una página |
| `coordinacion.md` | Quien toque algo compartido o del otro | Avisos sobre archivos compartidos y contratos |
| `sesiones/yecos.md` | Solo Mateo (lo escribe FINALIZAR) | Resumen de cada sesión, lo más reciente arriba |
| `sesiones/niyes112.md` | Solo Niyes112 (lo escribe FINALIZAR) | Ídem |
| `project.json` | Cualquiera | Ficha del proyecto: nombre, estado, portada |
| `gdd/NN-seccion.md` | Cualquiera | Game Design Bible: una sección por archivo (ver `gdd/README.md`) |
| `galeria/<id>.json` | Cualquiera | Ficha de una imagen. La imagen puede estar en cualquier carpeta del proyecto |
| `galeria/media/AAAA/` | El Hub, al importar | Imágenes importadas que no estaban ya en el proyecto |
| `assets/<id>.json` | Cualquiera | Datos de un modelo que no se leen del archivo: estado, licencia, notas |

## Reglas de los datos
- Los archivos son la fuente de verdad. Nada depende de una base de datos; el índice de assets es una caché en `.git/circuitrally-hub/cache/` que se regenera sola.
- Rutas siempre relativas al proyecto y con `/`. Identificadores estables (`img-AAAAMMDD-xxxxxx`, nombre del modelo).
- Cada JSON lleva `"schema": 1`. Si cambia el formato, se sube el número y el Hub lo indica en *Validación de datos*.
- No se inventa nada: lo que no está decidido se escribe «Pendiente de definir». La geometría de los modelos se lee de los GLB, no se copia.
- Solo el tipo `captura` representa el juego en ejecución. Una imagen generada con IA no se puede registrar como captura.
- Lo descartado no se borra: cambia al estado *Descartado*.
- Antes de importar referencias externas, anota su procedencia y licencia (`docs/ART_DIRECTION.md`). Las imágenes se rechazan por encima de 25 MB y avisan por encima de 8 MB.

Cada desarrollador escribe en su propio registro para que nunca haya conflictos entre ambos. No guardes aquí conversaciones privadas, secretos ni tokens.
