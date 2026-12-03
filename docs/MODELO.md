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

## Roles (`perfiles.rol`)
`admin` (Junta Directiva) · `operador` (registra) · `consulta` (lee todo) · `delegado` (lee
equipos, calendario, sanciones y solo los movimientos y pagos de su equipo; reporta pagos) ·
`pendiente` (cuenta nueva, sin acceso hasta que un admin le asigne rol).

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
