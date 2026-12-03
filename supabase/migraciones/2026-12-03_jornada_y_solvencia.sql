-- Jornada en curso (col 'jornadas') y solvencia agregada para delegados. Idempotente. Aplicado el 2026-12-03.

-- Lectura: el delegado también ve la jornada en curso.
drop policy if exists documentos_leer on public.documentos;
create policy documentos_leer on public.documentos for select using (
  public.mi_rol() in ('admin','operador','secretaria','tesoreria','disciplina','consulta')
  or (public.mi_rol() = 'delegado' and (
        col in ('config','equipos','jugadores','partidos','sanciones','contadores','jornadas')
        or (col in ('movimientos','pagos') and data->>'equipoId' = public.mi_equipo())
  ))
);
-- Escritura: la jornada la activa/cierra la Secretaría.
create or replace function public.puede_escribir(p_col text, p_data jsonb)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare r text := public.mi_rol(); eq text := public.mi_equipo();
begin
  if r = 'admin' then return true; end if;
  if r = 'operador' then return p_col <> 'config'; end if;
  return case p_col
    when 'bitacora'    then r in ('secretaria','tesoreria','disciplina','delegado')
    when 'equipos'     then r = 'secretaria'
    when 'actas'       then r = 'secretaria'
    when 'partidos'    then r = 'secretaria'
    when 'jornadas'    then r = 'secretaria'
    when 'jugadores'   then r in ('secretaria','disciplina')
    when 'sanciones'   then r = 'disciplina' or (r = 'secretaria' and p_data->>'origen' = 'acta')
    when 'movimientos' then r = 'tesoreria' or (r in ('secretaria','disciplina') and p_data->>'origen' = 'auto')
    when 'gastos'      then r = 'tesoreria'
    when 'contadores'  then r = 'tesoreria'
    when 'pagos'       then r = 'tesoreria' or (eq is not null and eq <> '' and p_data->>'equipoId' = eq)
    else false end;
end $$;

-- Solvencia de todos los equipos, solo agregados (saldo, pendiente por validar, pagos después del corte):
-- lo que un delegado necesita para saber si su rival está al día, sin ver los movimientos ajenos.
create or replace function public.solvencia_equipos(p_corte timestamptz default null)
returns table(equipo_id text, nombre text, saldo numeric, pendiente numeric, abonos_tarde numeric, pendiente_tarde numeric)
language sql stable security definer set search_path = public as $$
  with mov as (
    select data->>'equipoId' as eq, data->>'tipo' as tipo, coalesce((data->>'monto')::numeric,0) as monto,
           data->>'ts' as ts, data->>'pagoId' as pago_id
    from public.documentos where col = 'movimientos'
  ), pag as (
    select id, data->>'equipoId' as eq, coalesce((data->>'monto')::numeric,0) as monto, data->>'estado' as estado, data->>'creadoEn' as creado
    from public.documentos where col = 'pagos'
  )
  select e.id, e.data->>'nombre',
    coalesce((select sum(case when tipo = 'cargo' then -monto else monto end) from mov where mov.eq = e.id), 0),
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

select 'funcion' as tipo, proname as nombre from pg_proc where proname in ('solvencia_equipos','puede_escribir')
union all select 'politica', policyname from pg_policies where policyname = 'documentos_leer' order by 1,2;
