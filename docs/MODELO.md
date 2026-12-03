# Modelo de datos

La aplicación trabaja con **colecciones de documentos**; en Supabase cada documento es una fila de
`documentos (col, id, data jsonb)`. Las colecciones:

| col | qué guarda | campos principales |
|---|---|---|
| `config` | liga (nombre, temporada, torneo), tarifas, catálogo de penas | `liga`, `tarifas`, `catalogo` |
| `equipos` | los equipos (nunca se borran: `estado` activo / suspendido / baja / desafiliado) | `nombre`, `delegado`, `telefono`, `correo`, `estado`, `presidente` |
| `jugadores` | jugadores por equipo | `nombre`, `equipoId`, `carnet`, `amarillas`, `suspendido`, `rojasTotal` |
| `partidos` | calendario y resultados | `jornada`, `fecha`, `hora`, `cancha`, `localId`, `visitaId`, `gl`, `gv`, `estado` |
| `movimientos` | cuenta corriente de cada equipo: cargos y abonos (recibos, notas de crédito) | `equipoId`, `tipo` (cargo / pago / nc), `concepto`, `monto`, `fecha`, `recibo`, `origen`, `clase` |
| `sanciones` | expedientes de Disciplina | `catId`, `art`, `jugadorId`, `equipoId`, `partidos`, `cumplidos`, `dias`, `fechaFin`, `estado`, `multa` |
| `gastos` | egresos de la Liga (cheques, transferencias) | `numero`, `fecha`, `beneficiario`, `concepto`, `monto`, `rubro`, `cheque`, `soporte`, `cai` |
| `actas` | actas y acuerdos | `fecha`, `tipo`, `texto` |
| `bitacora` | registro de acciones por día | `entries[]` (ts, uid, accion, detalle) |
| `contadores` | correlativos de recibos y comprobantes | `n` |
| `pagos` | reportes de pago de los delegados (depósito/transferencia con foto), pendientes de validar | `equipoId`, `fecha`, `monto`, `tipo` (deposito / transferencia), `banco`, `ref`, `nota`, `imagen` (ruta en Storage), `estado` (pendiente / validado / rechazado / anulado), `cubreMora`, `creadoPor`, `validadoPor`, `movimientoId`, `recibo`, `motivoRechazo` |

Regla de saldos: `saldo(equipo) = Σ abonos − Σ cargos` sobre `movimientos`; negativo = en mora.
Las vistas SQL `v_movimientos` y `v_saldos_equipos` exponen lo mismo para consultas directas.

## Roles (`perfiles.rol`) y equipo (`perfiles.equipo_id`)
| rol | registra (escribe) | lee |
|---|---|---|
| `admin` | todo, incluida Configuración y usuarios | todo |
| `secretaria` | Secretaría (equipos, jugadores, actas), Competencia (calendario, actas arbitrales y sus efectos automáticos), directiva y delegados de cualquier equipo (incluida la baja) | todo |
| `tesoreria` | Tesorería (pagos, cargos, egresos, validación de pagos reportados) | todo |
| `disciplina` | Comisión de Disciplina (sanciones, habilitaciones, conmutas y sus multas automáticas) | todo |
| `operador` | todas las áreas (sin Configuración) | todo |
| `consulta` | nada | todo |
| `delegado` | reportes de pago, directiva y delegados de su equipo | solo lo general y lo de su equipo |
| `pendiente` | nada | nada |

Cualquier rol puede tener un **equipo asignado**: entonces le aparece el menú **Mi equipo** (saldo y
mora, estado de cuenta, reportar pago, mis reportes, directiva y delegados). Así un directivo de la
Liga que además representa a su equipo usa una sola cuenta. El menú es dinámico: cada usuario ve sus
áreas; las que solo puede consultar llevan un candado.

La matriz se hace cumplir en la base (`puede_escribir(col, data)` en las políticas RLS) y en la app
(`Store.canArea`). Las escrituras *automáticas* (cargos de jornada y multas al registrar un acta o una
sanción) llevan `origen: 'auto'` / `'acta'` y por eso Secretaría y Disciplina pueden generarlas.

## Directiva y delegados del equipo (`equipos.directiva`, `equipos.delegados`)
- `directiva`: `[{cargo, nombre, telefono, correo}]` con cargos Presidente, Vicepresidente, Secretario,
  Tesorero, Fiscal, Vocal 1 y Vocal 2.
- `delegados`: `[{id, nombre, telefono, correo, desde, estado: activo|baja, bajaFecha, bajaPor, bajaMotivo}]`.
  Máximo **dos delegados activos** por equipo (trigger `validar_cambio_equipo`). El usuario del equipo
  puede agregarlos y corregir sus datos; **dar de baja** solo puede hacerlo la Secretaría o el admin
  (el trigger lo impide para los demás).

## Flujo de pagos reportados (portal del delegado)
1. El delegado deposita o transfiere a la cuenta de la Liga y lo reporta desde su portal: tipo,
   banco, fecha, monto, número de boleta/referencia y **foto del comprobante** (se comprime en el
   teléfono y se guarda en el bucket privado `comprobantes/<equipoId>/<pagoId>.jpg`).
2. **Primer filtro (automático):** monto válido, fecha no futura ni mayor a 120 días, referencia
   no repetida para el equipo, comprobante obligatorio; la app le muestra si con ese pago el
   equipo queda al día o sigue en mora. Mientras el reporte está pendiente, el equipo aparece en
   **ámbar** ("pago reportado, por validar") en el semáforo de solvencia.
3. **Segundo filtro (Tesorero):** en Tesorería → Pagos reportados, con el comprobante a la vista,
   valida (se registra el abono en `movimientos`, con la fecha del pago, y se emite el recibo
   correlativo) o rechaza con motivo (el delegado lo ve y puede reportar de nuevo).
4. Nada cambia el saldo oficial hasta que el Tesorero valida.
