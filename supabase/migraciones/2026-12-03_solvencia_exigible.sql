-- Solvencia agregada con cargos programados: un cargo con venceJornada/vence no cuenta para la mora
-- hasta que se activa o cierra esa jornada, se juega el partido o llega su fecha. Idempotente.
create or replace function public.solvencia_equipos(p_corte timestamptz default null)
returns table(equipo_id text, nombre text, saldo numeric, pendiente numeric, abonos_tarde numeric, pendiente_tarde numeric)
language sql stable security definer set search_path = public as $$
  with j as (
    select (data->>'numero')::int as numero from public.documentos
    where col = 'jornadas' and id = 'activa' and data->>'estado' in ('activa','cerrada') limit 1
  ), hoy as (select (now() at time zone 'America/Tegucigalpa')::date as d),
  mov as (
    select m.data->>'equipoId' as eq, m.data->>'tipo' as tipo, coalesce((m.data->>'monto')::numeric,0) as monto,
           m.data->>'ts' as ts, m.data->>'pagoId' as pago_id,
           case when m.data->>'tipo' <> 'cargo' then true
                when nullif(m.data->>'venceJornada','') is not null then (
                     exists (select 1 from j where j.numero >= (m.data->>'venceJornada')::int)
                  or exists (select 1 from public.documentos p where p.col = 'partidos' and p.id = m.data->>'partidoId' and p.data->>'estado' = 'jugado')
                  or (nullif(m.data->>'vence','') is not null and (m.data->>'vence')::date <= (select d from hoy)))
                when nullif(m.data->>'vence','') is not null then (m.data->>'vence')::date <= (select d from hoy)
                else true end as exigible
    from public.documentos m where m.col = 'movimientos'
  ), pag as (
    select id, data->>'equipoId' as eq, coalesce((data->>'monto')::numeric,0) as monto, data->>'estado' as estado, data->>'creadoEn' as creado
    from public.documentos where col = 'pagos'
  )
  select e.id, e.data->>'nombre',
    coalesce((select sum(case when tipo = 'cargo' then (case when exigible then -monto else 0 end) else monto end) from mov where mov.eq = e.id), 0),
    coalesce((select sum(monto) from pag where pag.eq = e.id and estado = 'pendiente'), 0),
    coalesce((select sum(m.monto) from mov m left join pag p on p.id = m.pago_id
              where m.eq = e.id and m.tipo not in ('cargo','nc') and p_corte is not null
                and coalesce(nullif(p.creado,''), m.ts) is not null and coalesce(nullif(p.creado,''), m.ts)::timestamptz > p_corte), 0),
    coalesce((select sum(monto) from pag where pag.eq = e.id and estado = 'pendiente' and p_corte is not null
                and nullif(creado,'') is not null and creado::timestamptz > p_corte), 0)
  from public.documentos e
  where e.col = 'equipos' and coalesce(e.data->>'estado','activo') in ('activo','suspendido')
  order by 2;
$$;
revoke all on function public.solvencia_equipos(timestamptz) from public;
grant execute on function public.solvencia_equipos(timestamptz) to authenticated;
select nombre, saldo from public.solvencia_equipos(null) limit 5;
