-- Roles por área (Secretaría, Tesorería, Comisión de Disciplina), usuario con equipo asignado,
-- y edición de la directiva y los delegados del equipo. Idempotente. Aplicado el 2026-12-03.

-- 1) Roles: admin (todo) · secretaria · tesoreria · disciplina · operador (todas las áreas, sin
--    configuración) · consulta (solo lectura) · delegado (solo el portal de su equipo) · pendiente.
--    Cualquier rol puede tener además un equipo asignado (perfiles.equipo_id) para ver su portal.
alter table public.perfiles drop constraint if exists perfiles_rol_check;
alter table public.perfiles add constraint perfiles_rol_check
  check (rol in ('admin','secretaria','tesoreria','disciplina','operador','consulta','delegado','pendiente'));

-- 2) Matriz de escritura por colección (la aplicación muestra lo mismo; aquí se hace cumplir).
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
    when 'jugadores'   then r in ('secretaria','disciplina')
    when 'sanciones'   then r = 'disciplina' or (r = 'secretaria' and p_data->>'origen' = 'acta')
    when 'movimientos' then r = 'tesoreria' or (r in ('secretaria','disciplina') and p_data->>'origen' = 'auto')
    when 'gastos'      then r = 'tesoreria'
    when 'contadores'  then r = 'tesoreria'
    when 'pagos'       then r = 'tesoreria' or (eq is not null and eq <> '' and p_data->>'equipoId' = eq)
    else false end;
end $$;

drop policy if exists documentos_escribir on public.documentos;
create policy documentos_escribir on public.documentos for insert with check (public.puede_escribir(col, data));
drop policy if exists documentos_actualizar on public.documentos;
create policy documentos_actualizar on public.documentos for update
  using (public.puede_escribir(col, data)) with check (public.puede_escribir(col, data));
-- (documentos_borrar sigue siendo solo admin; pagos_delegado_* siguen vigentes para el delegado)

-- Lectura: los roles de área leen todo (como consulta); el delegado solo lo de su equipo.
drop policy if exists documentos_leer on public.documentos;
create policy documentos_leer on public.documentos for select using (
  public.mi_rol() in ('admin','operador','secretaria','tesoreria','disciplina','consulta')
  or (public.mi_rol() = 'delegado' and (
        col in ('config','equipos','jugadores','partidos','sanciones','contadores')
        or (col in ('movimientos','pagos') and data->>'equipoId' = public.mi_equipo())
  ))
);
-- Pagos: cualquier usuario con equipo asignado puede reportar y anular los pagos de su equipo.
drop policy if exists pagos_delegado_insertar on public.documentos;
create policy pagos_delegado_insertar on public.documentos for insert with check (
  col = 'pagos' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente'
);
drop policy if exists pagos_delegado_actualizar on public.documentos;
create policy pagos_delegado_actualizar on public.documentos for update
  using (col = 'pagos' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' = 'pendiente')
  with check (col = 'pagos' and public.mi_equipo() is not null and data->>'equipoId' = public.mi_equipo() and data->>'estado' in ('pendiente','anulado'));

-- 3) El usuario de un equipo puede actualizar SU equipo (solo directiva y delegados: lo vigila el trigger).
drop policy if exists equipos_mi_equipo_actualizar on public.documentos;
create policy equipos_mi_equipo_actualizar on public.documentos for update
  using (col = 'equipos' and public.mi_equipo() is not null and id = public.mi_equipo())
  with check (col = 'equipos' and public.mi_equipo() is not null and id = public.mi_equipo());

create or replace function public.validar_cambio_equipo()
returns trigger language plpgsql security definer set search_path = public as $$
declare r text := public.mi_rol(); d jsonb; n jsonb; activos int;
begin
  if tg_op <> 'UPDATE' or new.col <> 'equipos' then return new; end if;
  -- Máximo dos delegados autorizados activos por equipo (para todos los roles).
  select count(*) into activos from jsonb_array_elements(coalesce(new.data->'delegados','[]'::jsonb)) x
    where coalesce(x->>'estado','activo') = 'activo';
  if activos > 2 then raise exception 'Máximo dos delegados autorizados activos por equipo'; end if;
  -- Secretaría, admin y operador pueden cambiar todo (incluida la baja de delegados).
  if r in ('admin','secretaria','operador') or auth.uid() is null then return new; end if;
  -- Los demás (usuario del equipo) solo pueden tocar directiva y delegados...
  if (new.data - 'directiva' - 'delegados') <> (old.data - 'directiva' - 'delegados') then
    raise exception 'Solo podés editar la directiva y los delegados de tu equipo';
  end if;
  -- ...y no pueden quitar ni dar de baja a un delegado (eso es de la Secretaría).
  for d in select * from jsonb_array_elements(coalesce(old.data->'delegados','[]'::jsonb)) loop
    select x into n from jsonb_array_elements(coalesce(new.data->'delegados','[]'::jsonb)) x where x->>'id' = d->>'id';
    if n is null or coalesce(n->>'estado','activo') <> coalesce(d->>'estado','activo') then
      raise exception 'Solo la Secretaría puede dar de baja a un delegado';
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists validar_cambio_equipo_trg on public.documentos;
create trigger validar_cambio_equipo_trg before update on public.documentos
  for each row execute function public.validar_cambio_equipo();

-- 4) Los perfiles también los puede leer la Secretaría (para ver quién es quién); solo admin edita.
drop policy if exists perfiles_leer_propio on public.perfiles;
create policy perfiles_leer_propio on public.perfiles for select using (user_id = auth.uid() or public.mi_rol() in ('admin','secretaria'));

select 'rol' as tipo, conname as nombre from pg_constraint where conname = 'perfiles_rol_check'
union all select 'funcion', proname from pg_proc where proname in ('puede_escribir','validar_cambio_equipo')
union all select 'trigger', tgname from pg_trigger where tgname = 'validar_cambio_equipo_trg'
union all select 'politica', policyname from pg_policies where schemaname = 'public' and tablename = 'documentos'
order by 1,2;
