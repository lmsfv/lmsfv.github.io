-- =====================================================================
-- LMSFV Gestión — esquema de base de datos (Supabase / PostgreSQL)
-- Ejecutar completo en el SQL Editor del proyecto de Supabase (una sola vez).
-- Modelo: la aplicación guarda cada registro como un documento JSON en la
-- tabla `documentos` (colección + id + data). Los roles viven en `perfiles`.
-- Colecciones: config, equipos, jugadores, partidos, movimientos, sanciones, gastos, bitacora, actas, contadores, pagos (reportes de los delegados), jornadas (jornada en curso y corte de pagos), chequeras y cheques (chequera: único medio de egreso).
-- =====================================================================

-- ---------- Perfiles y roles ----------
create table if not exists public.perfiles (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  email      text,
  nombre     text,
  rol        text not null default 'pendiente' check (rol in ('admin','secretaria','tesoreria','disciplina','operador','consulta','delegado','pendiente')),
  equipo_id  text,                      -- equipo que representa (cualquier rol): id en documentos(col='equipos'); habilita "Mi equipo"
  created_at timestamptz not null default now()
);

-- El primer usuario que se registra queda como admin (arranque); los demás entran como 'pendiente'
-- (sin acceso a ningún dato) hasta que un admin les asigne rol en Configuración → Usuarios.
create or replace function public.crear_perfil()
returns trigger language plpgsql security definer set search_path = public as $$
declare hay_admin boolean;
begin
  select exists(select 1 from public.perfiles where rol = 'admin') into hay_admin;
  insert into public.perfiles (user_id, email, nombre, rol)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'nombre',''), case when hay_admin then 'pendiente' else 'admin' end)
  on conflict (user_id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.crear_perfil();

-- Rol del usuario autenticado (para las políticas)
create or replace function public.mi_rol()
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select rol from public.perfiles where user_id = auth.uid()), 'anon');
$$;

create or replace function public.mi_equipo()
returns text language sql stable security definer set search_path = public as $$
  select (select equipo_id from public.perfiles where user_id = auth.uid());
$$;

-- ---------- Documentos (todas las colecciones de la aplicación) ----------
create table if not exists public.documentos (
  col        text not null,             -- config, equipos, jugadores, partidos, movimientos, sanciones, gastos, bitacora, actas, contadores
  id         text not null,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id),
  primary key (col, id)
);
create index if not exists documentos_col_idx on public.documentos (col);
create index if not exists documentos_equipo_idx on public.documentos ((data->>'equipoId'));

-- Historial de cambios (nunca se borra): cada escritura deja una copia
create table if not exists public.documentos_historial (
  hid        bigserial primary key,
  col        text not null,
  id         text not null,
  data       jsonb,
  accion     text not null,              -- INSERT | UPDATE | DELETE
  realizado  timestamptz not null default now(),
  realizado_por uuid
);
create or replace function public.guardar_historial()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (tg_op = 'DELETE') then
    insert into public.documentos_historial (col, id, data, accion, realizado_por) values (old.col, old.id, old.data, 'DELETE', auth.uid());
    return old;
  else
    insert into public.documentos_historial (col, id, data, accion, realizado_por) values (new.col, new.id, new.data, tg_op, auth.uid());
    return new;
  end if;
end $$;
drop trigger if exists documentos_historial_trg on public.documentos;
create trigger documentos_historial_trg
  after insert or update or delete on public.documentos
  for each row execute function public.guardar_historial();

-- ---------- Seguridad por filas (RLS) ----------
alter table public.perfiles enable row level security;
alter table public.documentos enable row level security;
alter table public.documentos_historial enable row level security;

-- perfiles: cada quien ve el suyo; admin y Secretaría ven todos; solo el admin edita (y no se baja a sí mismo)
drop policy if exists perfiles_leer_propio on public.perfiles;
create policy perfiles_leer_propio on public.perfiles for select using (user_id = auth.uid() or public.mi_rol() in ('admin','secretaria'));
drop policy if exists perfiles_admin_editar on public.perfiles;
create policy perfiles_admin_editar on public.perfiles for update using (public.mi_rol() = 'admin' and user_id <> auth.uid()) with check (public.mi_rol() = 'admin');

-- documentos: lectura para los roles de área y consulta; el delegado ve solo lo general y lo de su equipo
drop policy if exists documentos_leer on public.documentos;
create policy documentos_leer on public.documentos for select using (
  public.mi_rol() in ('admin','operador','secretaria','tesoreria','disciplina','consulta')
  or (public.mi_rol() = 'delegado' and (
        col in ('config','equipos','jugadores','partidos','sanciones','contadores','jornadas')
        or (col in ('movimientos','pagos','ofertas') and data->>'equipoId' = public.mi_equipo())
  ))
);
-- escritura: matriz por colección y rol (Secretaría, Tesorería, Comisión de Disciplina; admin todo; operador todo menos config)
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
drop policy if exists documentos_escribir on public.documentos;
create policy documentos_escribir on public.documentos for insert with check (public.puede_escribir(col, data));
drop policy if exists documentos_actualizar on public.documentos;
create policy documentos_actualizar on public.documentos for update using (public.puede_escribir(col, data)) with check (public.puede_escribir(col, data));
-- borrado: solo admin (los equipos dados de baja no se borran: se marcan; esto cubre correcciones)
drop policy if exists documentos_borrar on public.documentos;
create policy documentos_borrar on public.documentos for delete using (public.mi_rol() = 'admin');
-- pagos: cualquier usuario con equipo asignado reporta (estado pendiente) y anula los pagos de su equipo
drop policy if exists pagos_delegado_insertar on public.documentos;
create policy pagos_delegado_insertar on public.documentos for insert with check (
  col = 'pagos' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente'
);
drop policy if exists pagos_delegado_actualizar on public.documentos;
create policy pagos_delegado_actualizar on public.documentos for update
  using (col = 'pagos' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente')
  with check (col = 'pagos' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' in ('pendiente','anulado'));
-- equipos: el usuario de un equipo actualiza SU equipo, pero solo directiva y delegados (lo vigila el trigger)
drop policy if exists equipos_mi_equipo_actualizar on public.documentos;
create policy equipos_mi_equipo_actualizar on public.documentos for update
  using (col = 'equipos' and public.mi_equipo() is not null and id = public.mi_equipo())
  with check (col = 'equipos' and public.mi_equipo() is not null and id = public.mi_equipo());
create or replace function public.validar_cambio_equipo()
returns trigger language plpgsql security definer set search_path = public as $$
declare r text := public.mi_rol(); d jsonb; n jsonb; activos int;
begin
  if tg_op <> 'UPDATE' or new.col <> 'equipos' then return new; end if;
  select count(*) into activos from jsonb_array_elements(coalesce(new.data->'delegados','[]'::jsonb)) x where coalesce(x->>'estado','activo') = 'activo';
  if activos > 2 then raise exception 'Máximo dos delegados autorizados activos por equipo'; end if;
  if r in ('admin','secretaria','operador') or auth.uid() is null then return new; end if;
  if (new.data - 'directiva' - 'delegados') <> (old.data - 'directiva' - 'delegados') then
    raise exception 'Solo podés editar la directiva y los delegados de tu equipo';
  end if;
  for d in select * from jsonb_array_elements(coalesce(old.data->'delegados','[]'::jsonb)) loop
    select x into n from jsonb_array_elements(coalesce(new.data->'delegados','[]'::jsonb)) x where x->>'id' = d->>'id';
    if n is null or coalesce(n->>'estado','activo') <> coalesce(d->>'estado','activo') then
      raise exception 'Solo la Secretaría puede dar de baja a un delegado';
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists validar_cambio_equipo_trg on public.documentos;
create trigger validar_cambio_equipo_trg before update on public.documentos for each row execute function public.validar_cambio_equipo();

-- ---------- Chequera (único medio de egreso) ----------
-- 2) Reglas de la chequera en la base (valen para todos los usuarios de la app; el SQL Editor queda libre para mantenimiento).
create or replace function public.validar_chequera()
returns trigger language plpgsql security definer set search_path = public as $$
declare r text := public.mi_rol(); o text; n text;
begin
  if auth.uid() is null then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    if old.col in ('cheques','chequeras','gastos') then raise exception 'Los cheques, talonarios y egresos no se borran: se anulan'; end if;
    return old;
  end if;
  if new.col = 'gastos' and tg_op = 'INSERT' then
    if coalesce(new.data->>'chequeId','') = '' and coalesce(new.data->>'reversaDe','') = ''
       and not (coalesce(new.data->>'notaDebito','') = 'true' and r = 'admin') then
      raise exception 'El dinero solo sale de la cuenta por cheque: emití el cheque en Tesorería → Chequera';
    end if;
  end if;
  if new.col = 'gastos' and tg_op = 'UPDATE' then
    if (new.data->'monto') is distinct from (old.data->'monto') or (new.data->>'fecha') is distinct from (old.data->>'fecha')
       or (new.data->>'chequeId') is distinct from (old.data->>'chequeId') then
      raise exception 'Un egreso registrado no se modifica: se anula y se emite otro cheque';
    end if;
  end if;
  if new.col = 'cheques' then
    if tg_op = 'INSERT' then
      if not (new.data->>'estado' = 'por_firmar' or (new.data->>'estado' = 'anulado' and coalesce((new.data->>'monto')::numeric,0) = 0)) then
        raise exception 'Un cheque nuevo queda por firmar';
      end if;
      return new;
    end if;
    if (new.data->>'numero') is distinct from (old.data->>'numero') or (new.data->>'chequeraId') is distinct from (old.data->>'chequeraId')
       or (new.data->'monto') is distinct from (old.data->'monto') or (new.data->>'beneficiario') is distinct from (old.data->>'beneficiario')
       or (new.data->>'fecha') is distinct from (old.data->>'fecha') or (new.data->>'concepto') is distinct from (old.data->>'concepto') then
      raise exception 'Los datos de un cheque emitido no se cambian: se anula y se emite otro';
    end if;
    o := old.data->>'estado'; n := new.data->>'estado';
    if o <> n then
      if not ((o = 'por_firmar' and n in ('firmado','anulado')) or (o = 'firmado' and n in ('entregado','anulado'))
              or (o = 'entregado' and n in ('cobrado','anulado'))) then
        raise exception 'Cambio de estado del cheque no permitido (% → %)', o, n;
      end if;
      if n = 'firmado' and r <> 'admin' then raise exception 'Las firmas del cheque las registra el administrador (Junta Directiva)'; end if;
    elsif o in ('anulado','cobrado') and new.data is distinct from old.data then
      raise exception 'Un cheque % ya no se modifica', o;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists validar_chequera_trg on public.documentos;
create trigger validar_chequera_trg before insert or update or delete on public.documentos
  for each row execute function public.validar_chequera();

-- 3) Un número de cheque no se repite dentro del mismo talonario.
create unique index if not exists cheques_numero_unico on public.documentos ((data->>'chequeraId'), (data->>'numero')) where col = 'cheques';

-- ---------- Propuestas al equipo y un usuario por equipo ----------
-- Propuestas al equipo ('ofertas'): la conmuta y los cobros fuera del cobro semanal los decide cada equipo.
-- La Liga (Tesorería o Comisión de Disciplina) propone; el delegado acepta o no desde su portal.
-- Solo al aceptar, la base carga el monto a la cuenta del equipo y, si es conmuta, deja la sanción conmutada.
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

-- historial: solo lectura para admin y consulta
drop policy if exists historial_leer on public.documentos_historial;
create policy historial_leer on public.documentos_historial for select using (public.mi_rol() in ('admin','consulta'));

-- ---------- Comprobantes de pago (Storage, bucket privado; carpeta = id del equipo) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('comprobantes', 'comprobantes', false, 6291456, array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do nothing;
drop policy if exists comprobantes_subir on storage.objects;
create policy comprobantes_subir on storage.objects for insert to authenticated with check (
  bucket_id = 'comprobantes' and (public.mi_rol() in ('admin','operador') or (public.mi_rol() = 'delegado' and (storage.foldername(name))[1] = public.mi_equipo()))
);
drop policy if exists comprobantes_actualizar on storage.objects;
create policy comprobantes_actualizar on storage.objects for update to authenticated using (
  bucket_id = 'comprobantes' and (public.mi_rol() in ('admin','operador') or (public.mi_rol() = 'delegado' and (storage.foldername(name))[1] = public.mi_equipo()))
);
drop policy if exists comprobantes_ver on storage.objects;
create policy comprobantes_ver on storage.objects for select to authenticated using (
  bucket_id = 'comprobantes' and (public.mi_rol() in ('admin','operador','consulta') or (public.mi_rol() = 'delegado' and (storage.foldername(name))[1] = public.mi_equipo()))
);
drop policy if exists comprobantes_borrar on storage.objects;
create policy comprobantes_borrar on storage.objects for delete to authenticated using (bucket_id = 'comprobantes' and public.mi_rol() = 'admin');

-- ---------- Solvencia agregada (RPC para delegados) ----------
-- Solvencia de todos los equipos, solo agregados (saldo, pendiente por validar, pagos después del corte):
-- lo que un delegado necesita para saber si su rival está al día, sin ver los movimientos ajenos.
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

-- ---------- Tiempo real ----------
-- Permite que la aplicación reciba los cambios de otros usuarios al instante
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'documentos') then
    alter publication supabase_realtime add table public.documentos;
  end if;
end $$;

-- ---------- Vistas de apoyo (consultas SQL directas, reportes) ----------
-- security_invoker: las vistas respetan las mismas políticas RLS que las tablas (no exponen datos por la API).
create or replace view public.v_movimientos with (security_invoker = true) as
  select id, data->>'equipoId' as equipo_id, data->>'tipo' as tipo, data->>'concepto' as concepto,
         (data->>'monto')::numeric as monto, data->>'fecha' as fecha, data->>'recibo' as recibo, data->>'origen' as origen, updated_at
  from public.documentos where col = 'movimientos';
create or replace view public.v_saldos_equipos with (security_invoker = true) as
  select e.id as equipo_id, e.data->>'nombre' as equipo,
         coalesce(sum(case when m.tipo = 'cargo' then -m.monto else m.monto end), 0) as saldo
  from public.documentos e left join public.v_movimientos m on m.equipo_id = e.id
  where e.col = 'equipos' group by e.id, e.data->>'nombre' order by 2;
