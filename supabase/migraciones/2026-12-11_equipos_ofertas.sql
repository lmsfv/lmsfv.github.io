-- Propuestas al equipo ('ofertas'): la conmuta y los cobros fuera del cobro semanal los decide cada equipo.
-- La Liga (Tesorería o Comisión de Disciplina) propone; el delegado acepta o no desde su portal.
-- Solo al aceptar, la base carga el monto a la cuenta del equipo y, si es conmuta, deja la sanción conmutada.
-- Ejecutar en el SQL Editor del proyecto, después de 2026-12-11_chequera.sql. Idempotente. (Ya incluido en schema.sql.)

-- 1) Quién escribe: Tesorería y la Comisión de Disciplina proponen ('ofertas').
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
    when 'chequeras'   then r = 'tesoreria'
    when 'cheques'     then r = 'tesoreria'
    when 'ofertas'     then r in ('tesoreria','disciplina')
    when 'contadores'  then r = 'tesoreria'
    when 'pagos'       then r = 'tesoreria' or (eq is not null and eq <> '' and p_data->>'equipoId' = eq)
    else false end;
end $$;

-- 2) El delegado ve las propuestas de su equipo.
drop policy if exists documentos_leer on public.documentos;
create policy documentos_leer on public.documentos for select using (
  public.mi_rol() in ('admin','operador','secretaria','tesoreria','disciplina','consulta')
  or (public.mi_rol() = 'delegado' and (
        col in ('config','equipos','jugadores','partidos','sanciones','contadores','jornadas')
        or (col in ('movimientos','pagos','ofertas') and data->>'equipoId' = public.mi_equipo())
  ))
);

-- 3) Propuestas y un usuario por equipo
drop policy if exists ofertas_equipo_decidir on public.documentos;
create policy ofertas_equipo_decidir on public.documentos for update
  using (col = 'ofertas' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente')
  with check (col = 'ofertas' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' in ('aceptada','rechazada'));

create or replace function public.aplicar_oferta()
returns trigger language plpgsql security definer set search_path = public as $$
declare s jsonb; mid text; otras int;
        hoy text := to_char((now() at time zone 'America/Tegucigalpa')::date, 'YYYY-MM-DD');
begin
  if new.col <> 'ofertas' then return new; end if;
  if tg_op = 'INSERT' then
    if coalesce(new.data->>'estado','') <> 'pendiente' then raise exception 'Una propuesta nueva queda por decidir'; end if;
    if coalesce(new.data->>'equipoId','') = '' then raise exception 'Falta el equipo de la propuesta'; end if;
    if coalesce((new.data->>'monto')::numeric, 0) <= 0 then raise exception 'El monto de la propuesta debe ser mayor que cero'; end if;
    return new;
  end if;
  if (new.data - 'estado' - 'decision' - 'aplicada') is distinct from (old.data - 'estado' - 'decision' - 'aplicada') then
    raise exception 'Una propuesta no se modifica: se retira y se propone otra';
  end if;
  if (new.data->>'estado') is distinct from (old.data->>'estado') then
    if old.data->>'estado' <> 'pendiente' then raise exception 'Esta propuesta ya fue decidida'; end if;
    if new.data->>'estado' not in ('aceptada','rechazada','anulada') then raise exception 'Estado de propuesta no válido'; end if;
    if new.data->>'estado' = 'anulada' and auth.uid() is not null
       and public.mi_rol() not in ('admin','operador','tesoreria','disciplina') then
      raise exception 'Solo la Liga retira una propuesta';
    end if;
  elsif (new.data->'aplicada') is distinct from (old.data->'aplicada') and auth.uid() is not null then
    raise exception 'La aplicación de la propuesta la registra la base';
  end if;
  if new.data->>'estado' = 'aceptada' and old.data->>'estado' = 'pendiente' then
    if new.data->>'tipo' = 'conmuta' then
      select data into s from public.documentos where col = 'sanciones' and id = new.data->>'sancionId' for update;
      if s is null or s->>'estado' <> 'vigente' then raise exception 'La sanción ya no está vigente: la conmuta no se puede aplicar'; end if;
    end if;
    mid := 'of_' || new.id;
    insert into public.documentos (col, id, data, updated_by, updated_at)
    values ('movimientos', mid, jsonb_strip_nulls(jsonb_build_object(
        'equipoId', new.data->>'equipoId', 'tipo', 'cargo', 'concepto', new.data->>'concepto',
        'monto', (new.data->>'monto')::numeric, 'fecha', hoy, 'origen', 'auto',
        'clase', case when new.data->>'tipo' = 'conmuta' then 'conmuta' else 'opcional' end,
        'ofertaId', new.id, 'sancionId', nullif(new.data->>'sancionId',''), 'uid', coalesce(auth.uid()::text,''),
        'ts', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))), auth.uid(), now())
    on conflict (col, id) do nothing;
    if new.data->>'tipo' = 'conmuta' then
      update public.documentos
         set data = data || jsonb_build_object('estado','conmutada','conmutadaFecha',hoy,'conmutadaPor',coalesce(auth.uid()::text,''),
                                               'conmutaMonto',(new.data->>'monto')::numeric,'ofertaId',new.id),
             updated_at = now(), updated_by = auth.uid()
       where col = 'sanciones' and id = new.data->>'sancionId';
      if coalesce(new.data->>'jugadorId','') <> '' then
        select count(*) into otras from public.documentos
         where col = 'sanciones' and data->>'jugadorId' = new.data->>'jugadorId' and id <> new.data->>'sancionId'
           and data->>'estado' in ('vigente','suspendido')
           and not (data->>'unidad' = 'dias' and coalesce(data->>'fechaFin','9999-12-31') < hoy);
        update public.documentos set data = data || jsonb_build_object('suspendido', otras > 0), updated_at = now(), updated_by = auth.uid()
         where col = 'jugadores' and id = new.data->>'jugadorId';
      end if;
    end if;
    new.data := new.data || jsonb_build_object('aplicada', jsonb_build_object('movId', mid, 'fecha', hoy));
  end if;
  return new;
end $$;
drop trigger if exists aplicar_oferta_trg on public.documentos;
create trigger aplicar_oferta_trg before insert or update on public.documentos
  for each row execute function public.aplicar_oferta();

-- Un solo usuario por equipo: un equipo queda vinculado a una sola cuenta activa (cualquier rol salvo 'pendiente').
create or replace function public.un_usuario_por_equipo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.rol = 'delegado' and coalesce(new.equipo_id,'') = '' then
    raise exception 'El delegado necesita el equipo que representa';
  end if;
  if coalesce(new.equipo_id,'') <> '' and new.rol <> 'pendiente' and exists (
       select 1 from public.perfiles p
        where p.equipo_id = new.equipo_id and p.user_id <> new.user_id and p.rol <> 'pendiente') then
    raise exception 'Ese equipo ya tiene su usuario: solo se permite un usuario por equipo';
  end if;
  return new;
end $$;
drop trigger if exists un_usuario_por_equipo_trg on public.perfiles;
create trigger un_usuario_por_equipo_trg before insert or update of rol, equipo_id on public.perfiles
  for each row execute function public.un_usuario_por_equipo();

-- 4) Revisión: equipos que hoy tienen más de un usuario activo (el trigger no toca lo que ya existe;
--    corregilos en Configuración → Usuarios dejando una sola cuenta por equipo).
select equipo_id, count(*) as usuarios, string_agg(coalesce(email, user_id::text), ', ') as cuentas
  from public.perfiles where coalesce(equipo_id,'') <> '' and rol <> 'pendiente'
 group by equipo_id having count(*) > 1;
