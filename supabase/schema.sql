-- =====================================================================
-- LMSFV Gestión — esquema de base de datos (Supabase / PostgreSQL)
-- Ejecutar completo en el SQL Editor del proyecto de Supabase (una sola vez).
-- Modelo: la aplicación guarda cada registro como un documento JSON en la
-- tabla `documentos` (colección + id + data). Los roles viven en `perfiles`.
-- Colecciones: config, equipos, jugadores, partidos, movimientos, sanciones, gastos, bitacora, actas, contadores, pagos (reportes de los delegados).
-- =====================================================================

-- ---------- Perfiles y roles ----------
create table if not exists public.perfiles (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  email      text,
  nombre     text,
  rol        text not null default 'pendiente' check (rol in ('admin','operador','consulta','delegado','pendiente')),
  equipo_id  text,                      -- solo para rol delegado: id del equipo en documentos(col='equipos')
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

-- perfiles: cada quien ve el suyo; el admin ve y edita todos (pero no se baja a sí mismo de admin)
drop policy if exists perfiles_leer_propio on public.perfiles;
create policy perfiles_leer_propio on public.perfiles for select using (user_id = auth.uid() or public.mi_rol() = 'admin');
drop policy if exists perfiles_admin_editar on public.perfiles;
create policy perfiles_admin_editar on public.perfiles for update using (public.mi_rol() = 'admin' and user_id <> auth.uid()) with check (public.mi_rol() = 'admin');

-- documentos: lectura para todo usuario autenticado con rol; el delegado ve solo los movimientos de su equipo
drop policy if exists documentos_leer on public.documentos;
create policy documentos_leer on public.documentos for select using (
  public.mi_rol() in ('admin','operador','consulta')
  or (public.mi_rol() = 'delegado' and (
        col in ('config','equipos','jugadores','partidos','sanciones','contadores')
        or (col in ('movimientos','pagos') and data->>'equipoId' = public.mi_equipo())
  ))
);
-- delegado: crea reportes de pago ('pagos') de su equipo en estado pendiente y puede anular los suyos
drop policy if exists pagos_delegado_insertar on public.documentos;
create policy pagos_delegado_insertar on public.documentos for insert with check (
  public.mi_rol() = 'delegado' and col = 'pagos' and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente'
);
drop policy if exists pagos_delegado_actualizar on public.documentos;
create policy pagos_delegado_actualizar on public.documentos for update
  using (public.mi_rol() = 'delegado' and col = 'pagos' and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente')
  with check (public.mi_rol() = 'delegado' and col = 'pagos' and data->>'equipoId' = public.mi_equipo() and data->>'estado' in ('pendiente','anulado'));
-- escritura: admin y operador
drop policy if exists documentos_escribir on public.documentos;
create policy documentos_escribir on public.documentos for insert with check (public.mi_rol() in ('admin','operador'));
drop policy if exists documentos_actualizar on public.documentos;
create policy documentos_actualizar on public.documentos for update using (public.mi_rol() in ('admin','operador')) with check (public.mi_rol() in ('admin','operador'));
-- borrado: solo admin (los equipos dados de baja no se borran: se marcan; esto cubre correcciones)
drop policy if exists documentos_borrar on public.documentos;
create policy documentos_borrar on public.documentos for delete using (public.mi_rol() = 'admin');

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
