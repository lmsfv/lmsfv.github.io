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

Regla de saldos: `saldo(equipo) = Σ abonos − Σ cargos` sobre `movimientos`; negativo = en mora.
Las vistas SQL `v_movimientos` y `v_saldos_equipos` exponen lo mismo para consultas directas.

## Roles (`perfiles.rol`)
`admin` (Junta Directiva) · `operador` (registra) · `consulta` (lee todo) · `delegado` (lee
equipos, calendario, sanciones y solo los movimientos de su equipo).
