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
| `gastos` | comprobantes de egreso; desde la chequera cada uno nace de un cheque (`chequeId`), de su anulación (`reversaDe`, monto negativo) o de una nota de débito del banco (`notaDebito`) | `numero`, `fecha`, `beneficiario`, `concepto`, `monto`, `rubro`, `cheque`, `soporte`, `cai` |
| `chequeras` | talonarios de cheques del banco | `banco`, `cuenta`, `desde`, `hasta`, `siguiente`, `estado` (activa, espera, agotada, cerrada) |
| `cheques` | cheques emitidos, únicos por talonario y número | `chequeraId`, `numero`, `fecha`, `beneficiario`, `monto`, `concepto`, `estado`, `gastoId`, `firmas`, `entrega`, `cobro`, `anulacion`, `historial` |
| `ofertas` | propuestas al equipo que el equipo decide: conmutas y cobros fuera del cobro semanal | `tipo` (conmuta / opcional), `clase`, `equipoId`, `sancionId`, `jugadorId`, `concepto`, `monto`, `vence`, `estado` (pendiente, aceptada, rechazada, anulada), `decision`, `aplicada` |
| `actas` | actas y acuerdos | `fecha`, `tipo`, `texto` |
| `bitacora` | registro de acciones por día | `entries[]` (ts, uid, accion, detalle) |
| `contadores` | correlativos de recibos y comprobantes | `n` |
| `jornadas` | jornada en curso (`id = activa`): número, fecha, hora de corte de pagos, estado activa/cerrada | `numero`, `fecha`, `corte`, `estado` |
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

**Un solo usuario por equipo**: un equipo queda vinculado a una sola cuenta activa (cualquier rol salvo
`pendiente`); el rol `delegado` siempre lleva equipo. Lo vigila la app en Configuración → Usuarios y la
base con el trigger `un_usuario_por_equipo` en `perfiles`.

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

## Cargos programados (por vencer) y exigibles
Con el calendario cargado, Tesorería → *Cargos periódicos → Jornadas y ambulancia según el calendario*
carga por adelantado, a los dos equipos de cada partido programado, la jornada (según su tipo) y la
ambulancia. Esos cargos llevan `programado: true`, `partidoId`, `venceJornada` (número de jornada)
y `vence` (fecha del partido). Un cargo **no cuenta para la mora** (`esExigible` en la app y
`solvencia_equipos` en la base) hasta que: se activa o cierra esa jornada, se juega el partido, o
llega su fecha. Las mensualidades generadas por adelantado vencen el día 1 del mes. En los estados
de cuenta aparecen con la etiqueta *por vencer* y en Tesorería hay una columna aparte. Si un partido
se reprograma (editar partido) el cargo se mueve con él (fecha, jornada, concepto); si se borran los
partidos no jugados, se borran sus cargos programados. Al registrar el acta no se vuelve a cobrar.

## Jornada en curso y hora de corte
La Secretaría activa la jornada del sábado (Competencia → *Jornada en curso*: número, fecha y hora
de corte, 11:59 por defecto). Hasta esa hora, un pago cargado o reportado cuenta normal. Después del
corte, un equipo que solo queda al día gracias a un pago cargado (por Tesorería) o reportado (por el
delegado) después de la hora pasa a **posible mora** (naranja) en el semáforo: la Junta decide si lo
habilita. Al cerrar la jornada (o activar la siguiente) el semáforo vuelve a lo normal. Se compara la
hora en que el pago se **cargó** en la app (no la fecha de la boleta).

## Solvencia visible para los delegados
El delegado no ve movimientos ajenos, pero sí la **solvencia de todos los equipos** (semáforo y
saldo) para saber si su rival está al día antes de la jornada: la base se la entrega agregada con la
función `solvencia_equipos(corte)` (RPC, solo totales por equipo). También ve los **jugadores
suspendidos** (nombre, equipo y partidos pendientes), los suyos y los del rival primero.

## Sanciones a jugadores, directivos y delegados
*Aplicar sanción* distingue **jugador**, **directivo o dirigente del equipo**, **delegado** y
**equipo** (`sanciones.personaTipo`). Directivos y delegados usan el articulado del Art. 22 y,
además, las **resoluciones de Asamblea / Junta Directiva**: expulsión vitalicia (definitiva, no
conmutable) o suspensión por tiempo definido; para jugadores, vitalicia o por partidos. El detalle
guarda la sesión o acta. Aparecen en el Tablero, en Disciplina y en el portal del delegado
("Sancionados", con la etiqueta de quién es).

## Lectura automática del comprobante (OCR)
Al elegir la foto, la app la lee en el propio teléfono con Tesseract.js (modelo español compacto en
`web/ocr/`): detecta banco, monto, número de referencia y fecha, los rellena en el formulario y
**rechaza** fotos que no parezcan un comprobante bancario (sin palabras de banco/depósito ni monto
ni referencia). Si el monto escrito no coincide con el leído, avisa antes de enviar. Lo leído se
guarda en `pagos.ocr` y `pagos.verificacion` (`ocr` / `fallo` / `pdf` / `sin-lector`) y el Tesorero
lo ve junto al pago. Los PDF del banco se aceptan sin lectura. Si el lector no se pudo cargar (sin
conexión la primera vez), el reporte pasa marcado "sin lectura automática".

## Estados financieros (Reportes, solo administrador)
- **Estado de resultados** por período, base devengada: ingresos = cargos a los equipos por
  concepto, menos notas de crédito; egresos por rubro; excedente/déficit. Memorando de caja con lo
  cobrado y las cuentas por cobrar al cierre.
- **Balance general** a una fecha: Banco/efectivo = saldo inicial (Configuración → Contabilidad) +
  cobros validados − egresos; cuentas por cobrar = saldos en mora; anticipos = saldos a favor;
  patrimonio = fondo social inicial + resultado acumulado.

## Chequera: único medio de egreso
- El dinero solo sale de la cuenta por cheque. Tesorería emite el cheque desde **Tesorería → Chequera**: la app toma el siguiente número del talonario activo y genera su comprobante de egreso.
- Estados: por firmar → firmado (dos firmas: Tesorero(a) y Presidente; las registra solo el administrador) → entregado → cobrado. Se puede anular mientras no esté cobrado.
- Anular no borra: el cheque queda anulado con fecha y motivo y se registra la reversión de su egreso con la fecha de la anulación (los cortes ya cerrados no cambian). Un cheque físico dañado o en blanco se anula con monto cero para que la numeración no tenga saltos.
- Única salida sin cheque: la nota de débito que el banco carga por su cuenta (comisiones), registrada solo por el administrador.
- La base lo hace cumplir (trigger `validar_chequera`): no se borran cheques, talonarios ni egresos; un egreso nuevo necesita cheque, reversión o nota de débito; monto, beneficiario y número del cheque no se pueden cambiar; las firmas solo las registra el administrador.
- Auditoría muestra la numeración (saltos), los cheques sin firmar y los anulados con su motivo. La pestaña Chequera muestra el saldo según libros, los cheques en circulación y una conciliación con el saldo del banco.

## Propuestas al equipo: conmuta y cobros fuera del cobro semanal
- La conmuta ya no se carga directo: la Comisión de Disciplina la **ofrece** (Disciplina → Ofrecer
  conmuta) y el equipo decide. Tesorería → Por decidir propone otros cobros opcionales (eventos,
  uniformes), a un equipo o a todos los activos.
- El delegado ve "Por decidir" en el inicio de su portal y responde Aceptar y cargar / No, gracias. Si
  el equipo responde en persona, Tesorería o Disciplina registran la respuesta.
- Solo al aceptar se crea el cargo `of_<id>` (`origen: 'auto'`, `clase` conmuta u opcional) y, si es
  conmuta, la sanción pasa a `conmutada` y el jugador se habilita. En Supabase lo hace el trigger
  `aplicar_oferta` (security definer), porque el delegado no escribe movimientos; la política
  `ofertas_equipo_decidir` solo le deja pasar su propuesta de pendiente a aceptada o rechazada.
- Una propuesta no se edita: se retira (`anulada`) y se propone otra. Las multas obligatorias del
  Código de Penas siguen cargándose solas.
