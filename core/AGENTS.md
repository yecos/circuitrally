# Núcleo compartido — responsables: yecos y niyes112

Datos del circuito, estado compartido, contratos e integración de ambos departamentos.

- Todo cambio aquí afecta a los dos: anótalo en `studio/coordinacion.md` y ejecuta todas las pruebas antes de publicar.
- Solo `core/integration/` puede conocer a la vez `gameplay/` y `presentation/`. El resto de `core/` no depende de ninguno.
- `docs/CONTRACTS.md` describe los contratos; actualízalo en el mismo commit.
- Mantén los contratos pequeños: añade un campo solo cuando alguien lo necesita, con tipo y unidad.
- Retirar o renombrar un campo exige actualizar a todos sus consumidores en el mismo commit.

Pruebas: todas, con `scripts/dev/test.sh`.
