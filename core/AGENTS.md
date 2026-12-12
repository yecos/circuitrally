# Núcleo compartido — responsables: yecos y niyes112

Datos del circuito, estado compartido, contratos e integración de ambos departamentos.

- Todo cambio aquí afecta a los dos: usa una rama `integration/…`, un issue de integración y la revisión del otro desarrollador.
- Solo `core/integration/` puede conocer a la vez `gameplay/` y `presentation/`. El resto de `core/` no depende de ninguno.
- `docs/CONTRACTS.md` describe los contratos; actualízalo en el mismo PR.
- Mantén los contratos pequeños: añade un campo solo cuando alguien lo necesita, con tipo y unidad.
- Retirar o renombrar un campo exige actualizar a todos sus consumidores en el mismo PR.

Pruebas: todas, con `scripts/dev/test.sh`.
